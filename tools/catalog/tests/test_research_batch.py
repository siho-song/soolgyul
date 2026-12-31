import json

import pytest

from tools.catalog.discovery import read
from tools.catalog.inventory import save
from tools.catalog.research_batch import answers, plan, route, schedule, stage


def write_checkpoint(root):
    q = []
    snapshots = []
    groups = []
    for kind, ids in (("whisky", "abc"), ("wine", "xy")):
        group = {"category": kind, "country": "GB", "producer": "P", "items": []}
        for id_ in ids:
            row = {
                "id": id_,
                "scope": "published",
                "parent_id": None,
                "vintage_year": None,
                "next_fields": ["aroma_tags", "finish_tags"],
            }
            snapshots.append(
                [
                    id_,
                    kind,
                    "published",
                    None,
                    None,
                    id_,
                    id_,
                    "GB",
                    10,
                    [],
                    False,
                    "P",
                    None,
                ]
            )
            q.append(dict(row, category=kind))
            group["items"].append(dict(row, name=id_, source_lead=id_ == "c"))
        groups.append(group)
    save(root / "work_queue.jsonl", q)
    save(root / "snapshot_00.jsonl", snapshots)
    save(root / "producer_pending_index.jsonl", groups)


def test_producer_batches_rotate_and_resume_per_field(tmp_path):
    write_checkpoint(tmp_path)
    job = tmp_path / "pilot"
    stats = plan(tmp_path, [], job, 2, 2)
    assert (stats["selected_ids"], stats["remaining_fields"]) == (4, 10)
    tasks = list(read([job / "inputs.jsonl"]))
    assert [t["id"] for t in tasks] == list("caxy")
    assert stats == plan(tmp_path, [], job, 2, 2)
    with pytest.raises(ValueError, match="differs"):
        plan(tmp_path, [], job, 3, 2)
    row = {
        "id": "c",
        "case": 1,
        "scope": "published",
        "vintage_year": None,
        "field": "finish_tags",
        "result": "deferred",
        "reason": "열람 실패",
        "reason_key": "source_unavailable",
        "next_evidence": "기술표",
    }
    save(job / "out_1.jsonl", [row])
    batches, done = schedule(tmp_path, [job], 2)
    assert done == {"deferred": 1}
    assert batches[0][0]["fields"] == ["aroma_tags"]
    with pytest.raises(ValueError, match="Overlapping"):
        schedule(tmp_path, [job, job], 2)
    save(job / "out_1.jsonl", [dict(row, parent_id="wrong")])
    with pytest.raises(ValueError, match="stale"):
        schedule(tmp_path, [job], 2)
    save(job / "out_1.jsonl", [row])
    tasks[0]["abv"] = 11
    save(job / "inputs.jsonl", tasks)
    assert not schedule(tmp_path, [job], 2)[1]


def test_incomplete_or_repeated_source_index(tmp_path):
    write_checkpoint(tmp_path)
    path = tmp_path / "producer_pending_index.jsonl"
    records = list(read([path]))
    for broken in (records[:1], records + records):
        save(path, broken)
        with pytest.raises(ValueError, match="producer index"):
            schedule(tmp_path, [], 1)


def claim(value="레몬", **changes):
    return dict({"value": value, "reason": "공식 구간 확인", "risks": []}, **changes)


def hold(**changes):
    return dict(
        {"reason": "시음 자료 없음", "need": "해당 출시분 시음표", "risks": []},
        **changes,
    )


def test_regression_ambiguous_releases_sections_and_sales_are_not_accepted():
    for f, reason in [
        ("price_check", "12%는 표시 범위에 포함"),
        ("price_check", "도수 11~12%"),
        ("korea_sale_seen", "국내 업소 발주 상품"),
        ("no_process_keys", "수확일 확인"),
        ("finish_tags", "쓴맛"),
        ("korea_sale_seen", "등급 동일성 불명"),
    ]:
        a = claim(reason=reason)
        assert route(f, a, a) == "sol"
    assert route("aroma_tags", claim(), claim(), prior=["source_conflict"]) == "sol"
    assert route("finish_tags", claim(), hold()) == "sol"
    assert route("aroma_tags", claim(), claim("사과")) == "sol"
    assert route("aroma_tags", claim(), claim()) == "accept"
    assert route("aroma_tags", hold()) == "hold"
    assert route("aroma_tags", hold(risks=["release"])) == "sol"


@pytest.mark.parametrize(
    "issue",
    [
        "none",
        "wrong_id",
        "extra",
        "duplicate",
        "invalid_value",
        "embedded_need",
        "url",
        "amount",
        "empty_need",
        "no_source",
        "unassigned",
    ],
)
def test_reject_bad_agent_output(issue):
    task = {"id": "a", "fields": ["aroma_tags"]}
    row = {
        "id": "a",
        "case": 1,
        "answers": {"aroma_tags": claim()},
        "evidence": [{"url": "https://example.test", "note": "코 향"}],
    }
    rows = [row]
    if issue == "none":
        rows = []
    if issue == "wrong_id":
        row["id"] = "b"
    if issue == "extra":
        row["answers"]["other"] = claim()
    if issue == "duplicate":
        rows.append(row)
    if issue == "invalid_value":
        row["answers"]["aroma_tags"] = claim(None)
    if issue == "embedded_need":
        row["answers"]["aroma_tags"] = claim("need:필요 자료")
    if issue == "url":
        row["answers"]["aroma_tags"] = claim(reason="https://example.test")
    if issue == "amount":
        row["answers"]["aroma_tags"] = claim(reason="10,000원")
    if issue == "empty_need":
        row["answers"]["aroma_tags"] = hold(need="")
    if issue == "no_source":
        row["evidence"] = []
    if issue == "unassigned":
        row["answers"] = {}
    with pytest.raises(ValueError):
        answers({1: task}, rows, research=True)


@pytest.mark.parametrize(
    "bad", ["  NEED ： 원문 확인", "peated_malt", "피트, unpeated_malt"]
)
def test_invalid_sensory_answer_cannot_be_reviewed_or_reused(tmp_path, bad):
    from tools.catalog.research_batch import verified_readings

    write_checkpoint(tmp_path)
    job = tmp_path / "first"
    plan(tmp_path, [], job, 1, 1)
    (task,) = read([job / "inputs.jsonl"])
    fields = {"aroma_tags": claim(bad), "finish_tags": hold()}
    with pytest.raises(ValueError, match="Invalid answer"):
        answers({1: task}, [{"case": 1, "id": task["id"], "answers": fields}])
    field = {
        "id": task["id"],
        "case": 1,
        "field": "aroma_tags",
        "scope": "published",
        "parent_id": None,
        "vintage_year": None,
    }
    with pytest.raises(ValueError, match="Invalid independent"):
        verified_readings({1: task}, [dict(field, value=bad, basis="notes#1")])
    path = job / "out_1.jsonl"
    save(path, [dict(field, value=bad, result="confirmed", reason="재대조")])
    with pytest.raises(ValueError, match="Unsupported outcome"):
        schedule(tmp_path, [job], 1)
    save(path, [])
    save(
        job / "pending.jsonl",
        [
            dict(
                field,
                proposed=bad,
                result="pending",
                review_only=True,
                next_evidence="동일 병입 자료",
            )
        ],
    )
    with pytest.raises(ValueError, match="stale proposal"):
        schedule(tmp_path, [job], 1)


def test_sensory_vocabulary_and_manufacturing_claims_remain_separate():
    from tools.catalog.research_batch import misplaced_process

    assert misplaced_process("finish_tags", ["peat", "peated_malt"])
    assert misplaced_process("palate_tags", " AMERICAN_OAK ")
    assert not misplaced_process("peat_details", "peated_malt")
    assert not misplaced_process("no_process_keys", ["american_oak"])
    assert not misplaced_process("aroma_tags", "peat, smoke")
    assert not misplaced_process("finish_tags", "peated malt, 길게 남는 연기")


def test_review_pipeline_is_scoped_replayable_and_no_evidence_leaks(tmp_path):
    job = tmp_path / "job"
    temp = tmp_path / "work"
    for p in [job, temp / "sol", temp / "terra"]:
        p.mkdir(parents=True)
    ident = {"case": 1, "id": "a"}
    item = dict(
        ident,
        fields=["aroma_tags", "finish_tags", "peat_details", "cask_details"],
        scope="published",
        parent=None,
        year=None,
    )
    save(job / "inputs.jsonl", [item])
    raw = dict(
        ident,
        answers={
            "aroma_tags": claim(),
            "finish_tags": hold(),
            "peat_details": hold(risks=["release"]),
            "cask_details": claim("오크"),
        },
        evidence=[{"url": "https://example.test", "note": "원문 발췌"}],
    )
    src = temp / "raw"
    save(src, [raw])
    assert stage(job, temp, [src], "terra")["fields"] == 2
    save(
        temp / "terra/output",
        [
            dict(
                ident,
                answers={"aroma_tags": claim(), "cask_details": claim("셰리 오크")},
            )
        ],
    )
    assert stage(job, temp, [src], "sol")["fields"] == 2
    assert set(next(read([temp / "sol/input"]))["fields"]) == {
        "cask_details",
        "peat_details",
    }
    save(
        temp / "sol/output",
        [
            dict(
                ident,
                answers={
                    "peat_details": hold(risks=["release"]),
                    "cask_details": claim("오크"),
                },
            )
        ],
    )
    for _ in range(2):
        stats = stage(job, temp, [src], "finish")
        assert stats["outcomes"] == {
            "confirmed": 2,
            "deferred": 2,
        }
        assert stats["review_changes"] == {
            "terra": {"same_value": 1},
            "sol": {"still_held": 1, "different_value": 1},
        }
    output = job / "out_1.jsonl"
    assert "https:" not in output.read_text() and "원문 발췌" not in output.read_text()
    rows = list(read([output]))
    assert rows[0]["observations"][0]["section"] == "aroma"
    assert all(row["review_only"] for row in rows)
    raw["evidence"][0]["note"] = "바뀐 자료"
    save(src, [raw])
    with pytest.raises(ValueError, match="Stale"):
        stage(job, temp, [src], "finish")


def test_all_holds_do_not_require_reviewers(tmp_path):
    job = tmp_path / "job"
    job.mkdir()
    item = {
        "case": 1,
        "id": "b",
        "fields": ["cask_details"],
        "scope": "published",
        "parent": None,
        "year": None,
    }
    save(job / "inputs.jsonl", [item])
    src = tmp_path / "raw"
    save(
        src,
        [{"id": "b", "case": 1, "answers": {"cask_details": hold()}, "evidence": []}],
    )
    assert stage(job, tmp_path, [src], "finish")["outcomes"] == {"deferred": 1}
    assert json.loads((job / "out_1.jsonl").read_text())["next_evidence"]


def test_release_year_only_in_address_escalates_for_source_review():
    tasks = {
        1: {
            "id": "item",
            "name": "Winter Edition 2025",
            "year": None,
            "fields": ["palate_tags"],
        }
    }
    refs = [
        {
            "url": "https://example.test/winter-2025",
            "note": "시음 표기",
            "title": "Madeira Finish",
        }
    ]
    row = {
        "id": "item",
        "case": 1,
        "answers": {"palate_tags": claim()},
        "evidence": refs,
    }
    result = answers(tasks, [row], research=True)[1]["answers"]["palate_tags"]
    assert result["risks"] == ["release"]
    assert route("palate_tags", result, claim()) == "sol"


def test_reopen_only_changed_field_and_keep_new_decision(tmp_path):
    write_checkpoint(tmp_path)
    old = tmp_path / "old"
    plan(tmp_path, [], old, 2, 1)
    item = {
        "id": "c",
        "case": 1,
        "scope": "published",
        "vintage_year": None,
        "field": "finish_tags",
    }
    held = dict(
        item,
        result="deferred",
        reason="미확인",
        reason_key="missing_release_key",
        next_evidence="같은 판본의 시음표",
    )
    known = dict(
        item, field="aroma_tags", result="confirmed", value="자두", reason="공식 시음표"
    )
    save(old / "out_1.jsonl", [known, held])
    lead = dict(item, new_evidence="같은 병입의 시음표 추가 공개")
    for invalid in [
        dict(lead, field="aroma_tags"),
        dict(lead, vintage_year=2020),
        dict(lead, new_evidence=" "),
    ]:
        with pytest.raises(ValueError, match="new evidence"):
            schedule(tmp_path, [old], 2, [invalid])
    new = tmp_path / "new"
    plan(tmp_path, [old], new, 2, 1, [lead])
    assert next(read([new / "inputs.jsonl"]))["fields"] == ["finish_tags"]
    save(
        new / "out_1.jsonl",
        [dict(item, result="confirmed", value="커피", reason="병입별 시음표")],
    )
    batches, counts = schedule(tmp_path, [old, new], 2)
    assert counts == {"confirmed": 2}
    assert all(r["id"] != "c" for b in batches for r in b)


@pytest.mark.parametrize(
    "left,right",
    [
        ("레몬, 감초", "감초,레몬"),
        ("레몬, 감초, 레몬", "레몬、레몬、감초"),
        ("  달콤한   몰트, 바닐라", "달콤한 몰트, 바닐라"),
    ],
)
def test_plain_list_formatting_does_not_escalate_or_override_real_risks(left, right):
    a, b = claim(left), claim(right)
    assert route("aroma_tags", a, b) == "accept"
    assert route("aroma_tags", a, b, prior=["identity_mismatch"]) == "sol"
    assert route("aroma_tags", a, claim(right, risks=["release"])) == "sol"
    assert route("aroma_tags", a, claim(right, reason="도수 범위만 확인")) == "sol"


@pytest.mark.parametrize(
    "field,left,right",
    [
        ("finish_tags", "가수 후 후추, 오렌지", "오렌지, 가수 후 후추"),
        ("palate_tags", "처음 레몬, 이후 꿀", "이후 꿀, 처음 레몬"),
        ("aroma_tags", "스파이스, 오렌지", "스파이스, 오렌지 껍질"),
        ("aroma_tags", "사과, 레몬, 사과", "레몬, 사과"),
        ("aroma_tags", "구운 사과, 배", "구운 사과와 배"),
        ("cask_details", "숙성, 후숙", "후숙, 숙성"),
        ("no_process_keys", "오크 12개월", "오크 1 2개월"),
        ("no_process_keys", "최대 12개월", "12개월"),
        ("aroma_tags", "레몬, 바닐라", "레몬, 레몬, 바닐라"),
    ],
)
def test_meaning_sensitive_differences_are_rechecked(field, left, right):
    assert route(field, claim(left), claim(right)) == "sol"


@pytest.mark.parametrize(
    "country,abv,note,expected",
    [
        ("US", 71.1, "142.24 proof", True),
        ("US", 57.7, "115.34 PROOF", True),
        ("US", 55.1, "110.3 proof", True),
        ("US", 55.15, "110.3 proof", False),
        ("US", None, "100 proof", False),
        ("GB", 50, "110 proof", False),
        ("US", 50, "100 proof, barrel proof", False),
    ],
)
def test_us_proof_marks_release_for_review_without_rounding(
    country, abv, note, expected
):
    tasks = {1: {"id": "x", "fields": ["palate_tags"], "country": country, "abv": abv}}
    row = {
        "id": "x",
        "case": 1,
        "answers": {"palate_tags": claim()},
        "evidence": [{"url": "https://example.test", "note": note}],
    }
    a = answers(tasks, [row], research=True)[1]["answers"]["palate_tags"]
    assert ("strength" in a["risks"]) is expected
    assert tasks[1]["abv"] == abv


def test_sample_pipeline_sends_only_conflicts_and_preserves_unchecked_proposals(
    tmp_path,
):
    job, temp = tmp_path / "job", tmp_path / "private"
    job.mkdir()
    tasks = []
    raw = []
    for n in range(1, 14):
        ident = {"case": n, "id": str(n)}
        tasks.append(
            dict(
                ident,
                category="whisky",
                fields=["aroma_tags"],
                scope="published",
                parent=None,
                year=None,
            )
        )
        a = claim(risks=["strength"]) if n == 12 else hold() if n == 13 else claim()
        raw.append(
            dict(
                ident,
                answers={"aroma_tags": a},
                evidence=[{"url": "https://example.test", "note": "코 향"}],
            )
        )
    save(job / "inputs.jsonl", tasks)
    src = temp.parent / "raw"
    save(src, raw)
    assert stage(job, temp, [src], "terra")["products"] == 2
    packets = list(read([temp / "terra/input"]))
    assert all("remarks" not in p and p["case"] < 12 for p in packets)
    assert all(p["evidence"] == [{"note": "코 향"}] for p in packets)
    save(
        temp / "terra/output",
        [
            {
                "case": p["case"],
                "id": p["id"],
                "answers": {"aroma_tags": claim("사과" if i == 0 else "레몬")},
            }
            for i, p in enumerate(packets)
        ],
    )
    assert stage(job, temp, [src], "sol")["products"] == 2
    conflicts = list(read([temp / "sol/input"]))
    assert {c["case"] for c in conflicts} == {packets[0]["case"], 12}
    assert conflicts[0]["sample_disagreements"]["aroma_tags"]["value"] == "사과"
    save(
        temp / "sol/output",
        [
            {
                "case": c["case"],
                "id": c["id"],
                "answers": {"aroma_tags": hold(risks=["conflict"])},
            }
            for c in conflicts
        ],
    )
    assert stage(job, temp, [src], "finish")["outcomes"] == {
        "pending": 9,
        "deferred": 3,
        "confirmed": 1,
    }
    pending = list(read([job / "pending.jsonl"]))
    completed = list(read([job / "out_1.jsonl"]))
    assert len(pending) == 9 and len(completed) == 4
    assert all(
        r["proposed"] == "레몬" and "value" not in r and r["review_only"]
        for r in pending
    )
    assert {r["case"] for r in pending + completed} == set(range(1, 14))
    assert all("example.test" not in p.read_text() for p in job.glob("*.jsonl"))
    raw[pending[0]["case"] - 1]["evidence"][0]["note"] = "바뀐 자료"
    save(src, raw)
    with pytest.raises(ValueError, match="Stale"):
        stage(job, temp, [src], "finish")


def test_code_checks_bypass_sample_only_when_independently_supported(tmp_path):
    job, temp = tmp_path / "job", tmp_path / "temp"
    job.mkdir()
    ident = {"case": 1, "id": "a"}
    save(
        job / "inputs.jsonl",
        [
            dict(
                ident,
                fields=["aroma_tags", "finish_tags"],
                scope="published",
                parent=None,
                year=None,
            )
        ],
    )
    src = tmp_path / "raw"
    save(
        src,
        [
            dict(
                ident,
                answers={"aroma_tags": claim(), "finish_tags": claim()},
                evidence=[{"url": "https://example.test", "note": "근거"}],
            )
        ],
    )
    check = dict(
        ident,
        scope="published",
        parent_id=None,
        vintage_year=None,
        field="aroma_tags",
        value="레몬",
        basis="readings#1",
    )
    checks = [check, dict(check, field="finish_tags", value="자두")]
    for invalid in (
        [check, check],
        [dict(check, id="b")],
        [dict(check, vintage_year=2024)],
        [dict(check, basis="")],
        [dict(check, basis="https://example.test")],
    ):
        with pytest.raises(ValueError, match="independent"):
            stage(job, temp, [src], "terra", checks=invalid)
    for step, count in (("terra", 0), ("sol", 1)):
        assert (
            stage(job, temp, [src], step, sample_percent=0, checks=checks)["products"]
            == count
        )
    (row,) = read([temp / "sol/input"])
    assert row["fields"] == ["finish_tags"] and row["independent_values"] == {
        "finish_tags": "자두"
    }
    save(temp / "sol/output", [dict(ident, answers={"finish_tags": hold()})])
    assert stage(job, temp, [src], "finish", sample_percent=0, checks=checks)[
        "stage"
    ] == {"code": 1, "sol": 1}
    result, held = read([job / "out_1.jsonl"])
    assert result["value"] == "레몬" and held["result"] == "deferred"


def test_pending_values_survive_resume_without_counting_as_completed(tmp_path):
    write_checkpoint(tmp_path)
    job = tmp_path / "first_job"
    plan(tmp_path, [], job, 1, 1)
    (item,) = read([job / "inputs.jsonl"])
    ident = {"case": 1, "id": item["id"]}
    src = tmp_path / "raw"
    save(
        src,
        [
            dict(
                ident,
                answers={"aroma_tags": claim(), "finish_tags": hold()},
                evidence=[{"url": "https://example.test", "note": "코 향"}],
            )
        ],
    )
    temp = tmp_path / "temp"
    result = stage(job, temp, [src], "finish", sample_percent=0)
    assert result["outcomes"] == {"pending": 1, "deferred": 1}
    batches, done = schedule(tmp_path, [job], 1)
    assert done == {"deferred": 1}
    resumed = batches[0][0]
    assert resumed["fields"] == ["aroma_tags"]
    assert resumed["previous_proposals"]["aroma_tags"]["proposed"] == "레몬"
    assert sum(len(t["fields"]) for batch in batches for t in batch) == 9
    (pending,) = read([job / "pending.jsonl"])
    save(job / "pending.jsonl", [pending, pending])
    with pytest.raises(ValueError, match="stale proposal"):
        schedule(tmp_path, [job], 1)
    save(job / "inputs.jsonl", [dict(item, abv=11)])
    batches, done = schedule(tmp_path, [job], 1)
    assert not done and "previous_proposals" not in batches[0][0]


@pytest.mark.parametrize(
    "metadata,extra,expected",
    [
        ({"title": "Château 2018"}, {}, ["release"]),
        ({"title": "Château 2008", "vintage_year": 2018}, {}, ["release"]),
        ({"title": "Château 2008", "abv_percent": "13,50 %"}, {}, ["strength"]),
        ({"title": "Château 2008"}, {"abv": 13.05}, ["strength"]),
        ({"abv_percent": "13.0"}, {"abv": "12.99"}, ["strength"]),
        ({"abv_percent": 13}, {"abv": "13,0 %"}, []),
        ({"abv_percent": 13, "label_abv_percent": "13,0 %"}, {}, []),
        ({"abv_percent": 13, "label_abv_percent": 13.5}, {}, ["strength"]),
        ({"label_abv_percent": 13.5}, {}, ["strength"]),
        ({"title": "2008–2024", "vintage_year": 2008}, {}, []),
        ({"title": "Archive", "vintage_year": 2008}, {"blend": "75%"}, []),
    ],
)
def test_opaque_vintage_sheet_uses_heading_and_bottling_strength(
    metadata, extra, expected
):
    task = {"id": "x", "fields": ["palate_tags"], "year": 2008, "abv": 13}
    row = {
        "id": "x",
        "case": 1,
        "extra": extra,
        "answers": {"palate_tags": claim()},
        "evidence": [
            {"url": "https://example.test/AbCd", "note": "75% Merlot", **metadata}
        ],
    }
    result = answers({1: task}, [row], research=True)
    assert result[1]["answers"]["palate_tags"]["risks"] == expected


def test_label_and_analysis_reach_review_even_without_a_catalog_strength():
    from tools.catalog.research_batch import review_inputs, strength_mismatch

    task = {"case": 1, "id": "x", "category": "wine", "fields": ["palate_tags"]}
    ref = {
        "url": "https://example.test/sheet",
        "title": "Estate",
        "section": "palate",
        "field": "palate_tags",
        "note": "Label and technical analysis",
        "abv_percent": 14.4,
        "label_abv_percent": 14,
    }
    row = {
        "case": 1,
        "id": "x",
        "answers": {"palate_tags": claim()},
        "evidence": [ref],
        "conflicts": {},
    }
    tasks = {1: task}
    checked = answers(tasks, [row], research=True)
    assert checked[1]["answers"]["palate_tags"]["risks"] == ["strength"]
    packet = review_inputs(tasks, checked, sample_percent=0)[1]
    assert packet["evidence"] == [{k: v for k, v in ref.items() if k != "url"}]
    ref["strength_role"] = "tasting"
    assert not strength_mismatch({"abv": 14}, row)
    assert strength_mismatch({"abv": 14.4}, row)


@pytest.mark.parametrize(
    "title,flag",
    [
        ("2014 Batch 3", True),
        ("2014 Batch #02", False),
        ("2014 batch no. 2", False),
        ("2014 배치 3", True),
        ("2014 Cask #3", False),
        ("2014 Batch 2 / Batch 3", True),
        ("2014 Small Batch", False),
    ],
)
def test_whisky_release_checks_explicit_batches_even_with_same_strength(title, flag):
    from tools.catalog.research_batch import release_mismatch

    task = {"category": "whisky", "name": "Malt 2014 Batch 2"}
    refs = [{"url": "https://example.test/item", "title": title}]
    assert release_mismatch(task, refs) is flag


def test_bottling_strength_has_its_own_scope_even_without_catalog_strength():
    from tools.catalog.research_batch import review_inputs

    task = {
        "case": 1,
        "id": "w",
        "country": "US",
        "abv": 57,
        "fields": ["aroma_tags"],
        "category": "whisky",
    }
    refs = [
        {
            "url": "https://example.test/item",
            "note": note,
            "strength_role": role,
            "abv_percent": value,
        }
        for role, note, value in [
            ("bottling", "114 proof", 57),
            ("tasting", "133.6 proof", 66.8),
            ("range", "100 proof to 120 proof", None),
        ]
    ]
    row = {"id": "w", "case": 1, "answers": {"aroma_tags": claim()}, "evidence": refs}
    checked = answers({1: task}, [row], research=True)
    assert not checked[1]["answers"]["aroma_tags"]["risks"]
    sample = review_inputs({1: task}, checked, sample_percent=100)
    assert [e["strength_role"] for e in sample[1]["evidence"]] == [
        "bottling",
        "tasting",
        "range",
    ]
    task["abv"] = None
    refs.append(
        {
            "url": "https://example.test/item",
            "note": "Final strength",
            "abv_percent": 57.1,
        }
    )
    checked = answers({1: task}, [row], research=True)
    assert checked[1]["answers"]["aroma_tags"]["risks"] == ["strength"]
    refs[0]["strength_role"] = "unknown"
    with pytest.raises(ValueError, match="Invalid evidence"):
        answers({1: task}, [row], research=True)


def scoped_reading(case, *, risks=(), pair=False):
    ident = {"case": case, "id": f"product-{case}"}
    task = dict(
        ident,
        fields=["finish_tags"],
        scope="published",
        parent=None,
        year=None,
        category="whisky",
        abv=43,
        previous_proposals={"finish_tags": "비공개"},
    )
    ref = {
        "title": "Bottle",
        "field": "finish_tags",
        "section": "finish",
        "note": "long lemon finish",
        "abv_percent": 43,
        "url": "https://example.test",
    }
    row = dict(
        ident,
        answers={"finish_tags": claim(risks=list(risks))},
        evidence=[ref],
        conflicts={},
    )
    if pair:
        row["conflicts"]["finish_tags"] = [1, 2]
        row["evidence"].append(dict(ref, note="short dry finish"))
    return task, row


def test_passage_review_blinds_both_stages_and_samples_beside_required_cases(tmp_path):
    job, temp, src = tmp_path / "job", tmp_path / "temp", tmp_path / "raw"
    job.mkdir()
    tasks, rows = zip(
        *(
            scoped_reading(n, risks=["scope"] if n <= 2 else (), pair=n == 3)
            for n in range(1, 14)
        )
    )
    rows[0]["answers"]["finish_tags"]["reason"] = "적용 범위 대조 필요"
    save(job / "inputs.jsonl", tasks)
    save(src, rows)
    assert stage(job, temp, [src], "terra")["products"] == 4
    packets = list(read([temp / "terra/input"]))
    assert {1, 2, 3} <= {p["case"] for p in packets}
    save(
        temp / "terra/output",
        [
            {
                "case": p["case"],
                "id": p["id"],
                "answers": {
                    "finish_tags": hold(risks=["scope"]) if p["case"] == 2 else claim()
                },
            }
            for p in packets
        ],
    )
    assert stage(job, temp, [src], "sol")["products"] == 1
    (p,) = read([temp / "sol/input"])
    assert p["case"] == 3
    for packet in packets + [p]:
        assert (
            not {"remarks", "sample_disagreements", "previous_proposals"}
            & packet.keys()
        )
        assert all(
            "url" not in e and e["section"] == "finish" for e in packet["evidence"]
        )
    save(
        temp / "sol/output",
        [
            {
                "case": 3,
                "id": p["id"],
                "answers": {"finish_tags": hold(risks=["conflict"])},
            }
        ],
    )
    assert stage(job, temp, [src], "finish")["outcomes"] == {
        "confirmed": 2,
        "deferred": 2,
        "pending": 9,
    }
    records = {r["case"]: r for r in read([job / "out_1.jsonl"])}
    assert records[1]["stage"] == "terra" and records[1]["value"] == "레몬"
    assert records[2]["reason_key"] == "scope_unclear" and records[2]["next_evidence"]
    assert (
        records[3]["stage"] == "sol" and records[3]["reason_key"] == "source_conflict"
    )
    assert all(
        "long lemon" not in p.read_text() and "example.test" not in p.read_text()
        for p in job.glob("*.jsonl")
    )


@pytest.mark.parametrize("pair", [[1, 1], [0, 1], [1, 3], [2, True], [1], "1,2", None])
def test_passage_indices_cannot_manufacture_a_conflict(pair):
    task, row = scoped_reading(1, pair=True)
    row["conflicts"]["finish_tags"] = pair
    with pytest.raises(ValueError):
        answers({1: task}, [row], research=True)


def test_passages_reject_duplicate_text_wrong_fields_and_unsupported_sensory_sections():
    task, row = scoped_reading(1, pair=True)
    a, b = row["evidence"]
    for wrong in [
        dict(b, note=" long   lemon finish "),
        dict(b, field="aroma_tags"),
        dict(b, title=" "),
        dict(b, note="https://example.test/bottle"),
    ]:
        with pytest.raises(ValueError):
            answers({1: task}, [dict(row, evidence=[a, wrong])], research=True)
    for ref in [
        dict(a, section="malt"),
        dict(a, section="palate"),
        dict(a, record="catalog"),
        dict(a, record="invalid"),
    ]:
        with pytest.raises(ValueError):
            answers({1: task}, [dict(row, conflicts={}, evidence=[ref])], research=True)
    row["answers"]["finish_tags"] = hold()
    row.update(conflicts={}, evidence=[dict(a, section="malt")])
    assert answers({1: task}, [row], research=True)[1] == row


def test_only_cited_conflicts_escalate_and_single_passage_risks_stay_open():
    from tools.catalog.research_batch import sampled_route

    field = "finish_tags"
    for risk in ("release", "strength", "conflict"):
        a = claim(risks=[risk])
        assert sampled_route(field, a, conflicts={}) == "terra"
        assert sampled_route(field, a, claim(), conflicts={}) == "hold"
    assert (
        sampled_route(field, claim(), claim(), prior=["release"], conflicts={})
        == "hold"
    )
    assert sampled_route(field, claim(), claim(), check="귤", conflicts={}) == "hold"
    assert sampled_route(field, claim(), claim("귤"), conflicts={}) == "hold"
    assert sampled_route(field, claim(), hold(), conflicts={}) == "hold"
    assert (
        sampled_route(field, claim(), claim(reason="일반 설명"), conflicts={}) == "hold"
    )
    assert sampled_route(field, claim(), conflicts={}) == "pending"
    assert sampled_route(field, claim(), conflicts={}, check="레몬") == "accept"
    assert sampled_route(field, claim(), claim(), conflicts={field: [1, 2]}) == "sol"
    assert sampled_route(field, hold(), conflicts={}, evidence=[]) == "hold"


def test_scoped_strength_conflict_and_legacy_records_cannot_slip_through(tmp_path):
    job, temp, src = tmp_path / "job", tmp_path / "temp", tmp_path / "raw"
    job.mkdir()
    t, r = scoped_reading(1)
    t2, r2 = scoped_reading(2)
    r["evidence"][0]["abv_percent"] = 46
    del r2["conflicts"]
    save(job / "inputs.jsonl", [t, t2])
    save(src, [r, r2])
    with pytest.raises(ValueError, match="Mixed review"):
        stage(job, temp, [src], "terra")
    save(job / "inputs.jsonl", [t])
    save(src, [r])
    assert stage(job, temp, [src], "terra", sample_percent=0)["products"] == 1
    save(
        temp / "terra/output",
        [{"case": 1, "id": t["id"], "answers": {"finish_tags": claim()}}],
    )
    assert stage(job, temp, [src], "sol", sample_percent=0)["products"] == 0
    assert stage(job, temp, [src], "finish", sample_percent=0)["outcomes"] == {
        "deferred": 1
    }


def test_field_selection_is_scoped_and_keeps_the_rest_pending(tmp_path):
    write_checkpoint(tmp_path)
    lead = {
        "id": "x",
        "scope": "published",
        "parent_id": None,
        "vintage_year": None,
        "abv": 10,
        "producer": "P",
        "country": "GB",
        "category": "wine",
        "name": "x",
        "ko": "x",
        "fields": {"finish_tags": "I-2"},
    }
    job = tmp_path / "selected"
    result = plan(tmp_path, [], job, 3, 1, field_leads=[lead])
    assert result["eligible_fields"] == result["selected_fields"] == 1
    [task] = read([job / "inputs.jsonl"])
    assert task["fields"] == ["finish_tags"] and task["field_leads"] == lead["fields"]
    lookup = dict(lead, route="producer_lookup", directory_record=42)
    assert (
        schedule(tmp_path, [], 3, field_leads=[lookup])[0][0][0]["directory_record"]
        == 42
    )
    assert schedule(tmp_path, [], 3, field_leads=[])[0] == []
    held = {
        "id": "x",
        "case": 1,
        "scope": "published",
        "parent_id": None,
        "vintage_year": None,
        "field": "finish_tags",
        "result": "deferred",
        "reason": "연도별 설명",
        "reason_key": "vintage_scope",
        "next_evidence": "공통 설명",
    }
    save(job / "out_1.jsonl", [held])
    assert not schedule(tmp_path, [job], 3, field_leads=[lead])[0]
    matched = tmp_path / "matched"
    stats = plan(tmp_path, [job], matched, 3, 1, field_leads=[lead])
    assert stats["prior_matches"] == {"deferred": 1}
    [prior] = read([matched / "prior_matches.jsonl"])
    assert prior == {
        "id": "x",
        "scope": "published",
        "field": "finish_tags",
        "vintage_year": None,
        "parent_id": None,
        "review_only": True,
        "result": "deferred",
        "previous_job": job.name,
    }
    assert not plan(tmp_path, [job], tmp_path / "other", 3, 1, field_leads=[])[
        "prior_matches"
    ]
    save(job / "out_1.jsonl", [dict(held, field="aroma_tags")])
    with pytest.raises(ValueError, match="stale"):
        schedule(tmp_path, [job], 3)
    save(job / "out_1.jsonl", [held])
    batches, _ = schedule(tmp_path, [job], 3)
    assert sum(len(t["fields"]) for b in batches for t in b) == 9
    assert [t["fields"] for b in batches for t in b if t["id"] == "x"] == [
        ["aroma_tags"]
    ]
    reopened = dict(held, new_evidence="새 생산자 제품 설명")
    again = tmp_path / "again"
    stats = plan(tmp_path, [job], again, 3, 1, [reopened], field_leads=[lead])
    assert not stats["prior_matches"] and stats["selected_fields"] == 1
    assert schedule(tmp_path, [job], 3, [reopened], field_leads=[lead])[0][0][0][
        "new_evidence"
    ] == {"finish_tags": reopened["new_evidence"]}
    with pytest.raises(ValueError, match="outside"):
        schedule(tmp_path, [job], 3, [reopened], field_leads=[])
    for change in (
        {"id": "missing"},
        {"abv": 9},
        {"parent_id": "p"},
        {"vintage_year": 2020},
        {"ko": "z"},
        {"fields": {}},
        {"fields": {"finish_tags": "https://example.test"}},
        {"fields": {"other": "I-1"}},
        {"route": "identity_review"},
        {"route": "source_needed"},
        {"route": "producer_lookup"},
        {"route": "producer_check", "producer_page": False},
        {"directory_record": True},
        {"flags": ["abv"]},
        {"action": "previous_review"},
    ):
        with pytest.raises(ValueError, match="field lead"):
            schedule(tmp_path, [], 3, field_leads=[dict(lead, **change)])
    with pytest.raises(ValueError, match="duplicate"):
        schedule(tmp_path, [], 3, field_leads=[lead, lead])


def test_vintage_and_korean_excerpt_are_separate_private_checks():
    task, raw = scoped_reading(1)
    ref = raw["evidence"][0]
    ref.update(title="Technical sheet 2018", note="원문에서 직접 대조")
    assert answers({1: task}, [raw], research=True)
    for field in ("title", "note", "section"):
        for private in ("12,000원", "https://example.test", "turn1view2"):
            invalid = dict(raw, evidence=[ref | {field: private}])
            with pytest.raises(ValueError, match="source section"):
                answers({1: task}, [invalid], research=True)


def rice_conflict():
    task, raw = scoped_reading(1)
    task.update(category="sake", fields=["rice_varieties"], abv=15)
    first = dict(title="Bottle A", section="rice", field="rice_varieties", note="A rice, ABV 15",
                 abv_percent=15, url="https://example.test/a")
    second = dict(first, title="Bottle B", note="B rice, ABV 16", abv_percent=16,
                  url="https://example.test/b")
    raw.update(answers={"rice_varieties": hold(risks=["conflict"])},
               evidence=[first, second], conflicts={"rice_varieties": [1, 2]})
    return task, raw


def test_selected_passage_survives_filtered_sol_packet_and_both_sources_are_kept(tmp_path):
    from tools.catalog import evidence_store
    from tools.catalog.manage import changes, work

    job, temp, src = tmp_path / "job", tmp_path / "temp", tmp_path / "raw"
    job.mkdir()
    task, raw = rice_conflict()
    key = "rice_varieties"
    task["fields"].insert(0, "region")
    raw["answers"]["region"] = hold()
    raw["evidence"].insert(0, dict(raw["evidence"][0], note="regional context", field="region"))
    raw["conflicts"][key] = [2, 3]
    save(job / "inputs.jsonl", [task])
    save(src, [raw])
    stage(job, temp, [src], "terra")
    first = next(read([temp / "terra/input"]))
    save(temp / "terra/output", [dict(case=1, id=task["id"], answers={f: hold() for f in first["fields"]})])
    stage(job, temp, [src], "sol")
    packet = next(read([temp / "sol/input"]))
    assert [e["abv_percent"] for e in packet["evidence"]] == [15, 16]
    save(temp / "sol/output", [dict(case=1, id=task["id"], answers={
        key: claim("A rice", selected_evidence=1, reason="same bottle and label")})])
    stage(job, temp, [src], "finish")
    result = next(r for r in read([job / "out_1.jsonl"]) if r["field"] == key)
    assert result["evidence_position"] == 2
    checked = work.scoped_result(task, raw, result)
    assert changes.verified_question(checked) == key
    with evidence_store.archive(tmp_path / "evidence.db") as db:
        evidence_store.research(db, "2026-12-31_rice", {1: task}, {1: raw}, [checked])
        rows = db.execute("select origin from record where kind='passage' and field=? order by id", (key,))
        assert [r[0] for r in rows] == ["case/1/2", "case/1/3"]
        decision = db.execute("select payload from record where kind='decision'").fetchone()[0]
        assert json.loads(decision)["evidence_position"] == 2


def test_selection_cannot_erase_other_risks_or_create_a_match():
    from tools.catalog.manage import changes, work

    task, raw = rice_conflict()
    result = dict(field="rice_varieties", result="confirmed", stage="sol", value="A rice")
    assert work.scoped_result(task, raw, result)["risks"] == ["strength"]
    selected = dict(result, evidence_position=1)
    for invalid in (True, 0, 2, 3, "1", None):
        with pytest.raises(ValueError):
            work.scoped_result(task, raw, dict(selected, evidence_position=invalid))
    with pytest.raises(ValueError):
        work.scoped_result(task, raw, dict(selected, stage="terra"))
    for source in (dict(raw, conflicts={}), dict(raw, evidence=raw["evidence"][::-1])):
        with pytest.raises(ValueError):
            work.scoped_result(task, source, selected)
    for abv in (None, 16, 14):
        with pytest.raises(ValueError):
            work.scoped_result(dict(task, abv=abv), raw, selected)
    a, b = raw["evidence"]
    for bad in (dict(a, strength_role="tasting"), dict(a, label_abv_percent=16),
                dict(a, url=None, record="catalog")):
        with pytest.raises(ValueError):
            work.scoped_result(task, dict(raw, evidence=[bad, b]), selected)
    for bad in (dict(b, abv_percent=15), dict(b, abv_percent=None), dict(b, abv_percent="bogus")):
        with pytest.raises(ValueError):
            work.scoped_result(task, dict(raw, evidence=[a, bad]), selected)
    for refs in ([a, b, dict(b, abv_percent=17)], [dict(a, vintage_year=2019), b],
                 [dict(a, market="other"), b]):
        entry = work.scoped_result(task, dict(raw, evidence=refs), selected)
        with pytest.raises(ValueError, match="unresolved evidence"):
            changes.verified_question(entry)


def test_only_final_reviewer_can_select_a_real_passage_for_that_field():
    task, raw = rice_conflict()
    key = "rice_varieties"
    task.update(evidence=raw["evidence"])
    def response(pos):
        return dict(id=task["id"], case=1, answers={key: claim("A rice", selected_evidence=pos)})
    assert answers({1: task}, [response(1)], adjudication=True)
    with pytest.raises(ValueError, match="selected evidence"):
        answers({1: task}, [response(1)])
    for pos in (True, 0, 3, 1.0, "1"):
        with pytest.raises(ValueError, match="selected evidence"):
            answers({1: task}, [response(pos)], adjudication=True)
    task["evidence"][0]["field"] = "region"
    with pytest.raises(ValueError, match="selected evidence"):
        answers({1: task}, [response(1)], adjudication=True)


def test_explicit_label_conflict_survives_matching_strength_and_selection():
    from tools.catalog import research_batch as batch
    from tools.catalog.manage import work, changes

    task, raw = rice_conflict()
    tasks = {1: task}
    raw["identity_review"] = True
    raw["answers"]["rice_varieties"] = claim("rice_yamada_nishiki", reason="label identifies a different edition")
    readings = answers(tasks, [raw], research=True)
    assert not batch.review_inputs(tasks, readings, sample_percent=100)
    assert not batch.review_inputs(tasks, readings, {}, sample_percent=100)
    [held] = batch.merge(tasks, readings, {}, {}, sampled=True)
    assert held["result"] == "deferred" and held["reason_key"] == "identity_scope_unclear"
    assert "value" not in held and work.scoped_result(task, raw, held)["identity_review"]
    forced = dict(field="rice_varieties", result="confirmed", stage="sol",
                  value="rice_yamada_nishiki", evidence_position=1)
    with pytest.raises(ValueError, match="identity"):
        work.scoped_result(task, raw, forced)
    with pytest.raises(ValueError, match="unresolved"):
        changes.verified_question(dict(forced, identity_review=True))
    with pytest.raises(ValueError, match="identity"):
        answers(tasks, [dict(raw, identity_review="false")], research=True)
