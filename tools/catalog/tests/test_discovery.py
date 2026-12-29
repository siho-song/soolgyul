import json

import pytest

from tools.catalog.discovery import Catalog, discover, load_catalog, observations_with_history, read, run


BASE = dict(category="wine", name_en="Domaine A Rouge", name_ko="도멘 에이 루즈",
            country="FR", producer_en="Domaine A", style_key="red_wine")
PARENT = dict(BASE, id="p", next_fields=["region"], aliases=["Rouge A"])
CHILD = dict(BASE, id="v", parent_id="p", name_en="Domaine A Rouge 2019",
             vintage_year=2019, next_fields=["abv_percent"])


def route(observation, catalog=(PARENT, CHILD)):
    [task] = discover(Catalog(catalog), [dict(BASE, ref="01") | observation])
    return task


@pytest.mark.parametrize("title", ["[19빈,20빈] 루즈 2017", "루즈 17빈티지", "루즈 18 빈티지"])
def test_short_vintage_listing_requires_review_for_new_and_existing_wine(title):
    for catalog in ((), (PARENT, CHILD)):
        result = route(dict(listed_name=title, vintage_year=2017), catalog)
        assert result["route"] == "review"
        assert "vintage_scope" in result["issues"]
    assert route(dict(vintage_year=2017, name_ko=title))["route"] == "review"


def test_no_short_year_inference_for_unscoped_or_full_year_listings():
    assert route(dict(listed_name="루즈 18빈"))["route"] == "existing"
    assert route(dict(vintage_year=2017, listed_name="도멘 에이 루즈 2017빈티지"))["route"] == "new_vintage"


def test_reviewed_filing_blocks_alias_duplicates_but_preserves_real_new_vintages(tmp_path):
    path = tmp_path / "inputs.jsonl"
    history = tmp_path / "reviewed_links.jsonl"
    link = json.dumps(dict(ref="F-1", id="v", entry="checked:3"))
    history.write_text(link)
    data = dict(BASE, ref="F-1", name_en="Alternate estate", name_ko="다른 표기")
    path.write_text(json.dumps(data))
    [row] = observations_with_history(path, tmp_path)
    assert route(row)["route"] == "review" and route(row)["catalog_ids"] == ["p"]
    path.write_text(json.dumps(dict(BASE, ref="F-1", vintage_year=2022)))
    [dated] = observations_with_history(path, tmp_path)
    assert route(dated)["route"] == "new_vintage" and route(dated)["parent_id"] == "p"
    history.write_text(link + "\n" + link)
    with pytest.raises(ValueError, match="Invalid filing review"):
        list(observations_with_history(path, tmp_path))


def test_next_discovery_includes_staging_and_its_vintages(tmp_path):
    parent = ["p", "wine", "staging", None, None, "도멘 에이 루즈", "Domaine A Rouge",
              "FR", None, [], True, "Domaine A", None]
    child = ["v", "wine", "vintage", "p", 2019, "도멘 에이 루즈 2019",
             "Domaine A Rouge 2019", "FR", None, [], True, "Domaine A", None]
    (tmp_path / "snapshot_added.jsonl").write_text("\n".join(map(json.dumps, [parent, child])))
    work = [dict(id=r[0], category=r[1], scope=r[2], parent_id=r[3], vintage_year=r[4],
                 next_fields=["abv_percent"]) for r in (parent, child)]
    path = tmp_path / "work_queue.jsonl"
    path.write_text("\n".join(map(json.dumps, work)))
    catalog = list(load_catalog(tmp_path, {"p": "red_wine", "v": "red_wine"}))
    assert route({}, catalog)["target_id"] == "p"
    assert route(dict(vintage_year=2019), catalog)["target_id"] == "v"
    work[0]["scope"] = "published"
    path.write_text("\n".join(map(json.dumps, work)))
    with pytest.raises(ValueError, match="Stale checkpoint"):
        list(load_catalog(tmp_path))


def test_registered_listing_blocks_duplicates_without_overriding_a_changed_name(tmp_path):
    job = tmp_path / "next"
    job.mkdir()
    snap = ["p", "wine", "staging", None, None, "도멘 에이 루즈", "Domaine A Rouge",
            "FR", 13, [], True, "Domaine A", None]
    (tmp_path / "snapshot_added.jsonl").write_text(json.dumps(snap))
    history = tmp_path / "registered.jsonl"
    link = json.dumps(dict(ref="a", id="p"))
    history.write_text(link)
    source = job / "inputs.jsonl"
    changed = json.dumps(dict(BASE, ref="a", name_en="Château Bleu", name_ko="샤토 블루"))
    source.write_text(changed)
    run(job, tmp_path)
    [task] = read([job / "discovery.jsonl"])
    assert task["route"] == "review" and task["catalog_ids"] == ["p"]
    assert "prior_link" in task["issues"] and not task["addition_review"]
    assert source.read_text() == changed
    history.write_text(link + "\n" + link)
    with pytest.raises(ValueError, match="Invalid registration link"):
        run(job, tmp_path)


def test_all_products_including_complete_ones_and_vintages_are_checked():
    parent = route(dict(name_en="Rouge A", name_ko=None, fields=["region", "abv_percent"]))
    assert parent["target_id"] == "p" and parent["pending_fields"] == ["region"]
    assert route({}, [dict(PARENT, next_fields=[])])["route"] == "existing"
    child = route(dict(vintage_year=2019, fields=["region", "abv_percent"]))
    assert child["target_id"] == "v" and child["pending_fields"] == ["abv_percent"]
    new = route(dict(vintage_year=2021))
    assert new["route"] == "new_vintage" and new["parent_id"] == "p" and not new["target_id"]
    assert route(dict(name_en="Domaine A Rouge 2021", vintage_year=2019))["route"] == "review"
    assert route(dict(name_en="Domaine A Rouge 2019", vintage_year=None))["route"] == "review"


@pytest.mark.parametrize("issue, change", [
    ("producer", dict(producer_en=None)),
    ("country", dict(country="IT")),
    ("style", dict(style_key="white_wine")),
    ("release_scope", dict(release="cask-7")),
    ("product_name", dict(name_en="Domaine A Rouge Grand Cru")),
    ("packaging", dict(name_en="Domaine A Rouge gift set")),
    ("retired_id", dict(prior_ids=["removed"])),
    ("category", dict(category="unclassified")),
    ("detail_identity", dict(issues=["detail_identity"])),
])
def test_conflicts_do_not_attach_or_create(issue, change):
    t = route(change)
    assert t["route"] == "review" and issue in t["issues"]
    assert not t["target_id"] and not t["pending_fields"]


def test_no_category_inference_from_broad_filing():
    t = route(dict(name_en="Pear cider", name_ko="사과 시드르", category_needs_confirmation=True))
    assert t["route"] == "review" and "category" in t["issues"]


def test_weak_names_only_suggest_duplicates():
    for incoming, original in (("Suntory Whisky Kakubin", "Suntory Kakubin"),
                               ("Tamnabvulin Sherry Cask", "Tamnavulin Sherry Cask")):
        product = dict(id="w", category="whisky", name_en=original, country="GB", producer_en="Maker")
        t = route(dict(product, name_en=incoming, name_ko=None), [product])
        assert t["route"] == "review" and "possible_duplicate" in t["issues"]
        assert t["catalog_ids"] == ["w"]


def test_multiple_parents_and_abv_conflicts():
    assert "multiple_products" in route({}, [PARENT, dict(PARENT, id="b")])["issues"]
    assert "abv" in route(dict(abv=13), [dict(PARENT, abv=14)])["issues"]
    [t] = discover(Catalog([PARENT]), [dict(BASE, ref="a", abv=13), dict(BASE, ref="b", abv=14)])
    assert t["route"] == "review" and "abv" in t["issues"] and not t["target_id"]


def test_native_only_listings_at_the_same_strength_keep_release_and_spelling():
    item = {"category": "whisky", "country": "JP", "producer_en": "A", "abv": 50,
            "issues": ["native_name"], "name_en": None, "name_ko": ""}
    titles = ["カスク バッチ1", "カスク バッチ2", "カスク バッチ1", "カスク ハッチ1", "", ""]
    rows = [dict(item, ref=str(i), listed_name=t, aliases=[t]) for i, t in enumerate(titles)]
    tasks = list(discover(Catalog([]), rows))
    assert sorted(t["refs"] for t in tasks) == [["0", "2"], ["1"], ["3"], ["4"], ["5"]]
    assert all(t["route"] == "review" for t in tasks)


def test_new_items_are_grouped_without_merging_batches_or_pack_sizes_as_products():
    items = [dict(category="whisky", name_en="Example Cask " + name, country="GB",
                  producer_en="Example", ref=str(i)) for i, name in enumerate(("21 750ml", "21 1L", "35"))]
    tasks = list(discover(Catalog([PARENT]), items))
    assert sorted(t["refs"] for t in tasks) == [["0", "1"], ["2"]]
    assert {t["route"] for t in tasks} == {"new_product"}
    assert tasks == list(discover(Catalog([PARENT]), [*reversed(items), items[0]]))
    with pytest.raises(ValueError, match="Conflicting observation"):
        list(discover(Catalog([PARENT]), [*items, dict(items[0], country="IE")]))
    for kind in ("korean_traditional", "sake"):
        t = route(dict(category=kind, name_ko="새이름", name_en="New product", style_key=None))
        assert t["route"] == "new_product"


def test_replay_deltas_and_review_basis(tmp_path):
    first, second = tmp_path / "first", tmp_path / "second"
    first.mkdir()
    second.mkdir()
    snap = ["p", "wine", "published", None, None, "도멘 에이 루즈", "Domaine A Rouge",
            "FR", 13, [], True, "Domaine A", None]
    (tmp_path / "snapshot_0.jsonl").write_text(json.dumps(snap))
    rows = [dict(BASE, ref="a"), dict(BASE, ref="b", name_ko="라벨", name_en="Wine B")]
    (first / "inputs.jsonl").write_text("\n".join(map(json.dumps, rows)))
    run(first, tmp_path)
    previous = {r["refs"][0]: r for r in read([first / "discovery.jsonl"])}
    decision = dict(candidate_id=previous["a"]["candidate_id"], basis=previous["a"]["basis"],
                    field="catalog_identity", result="deferred", reason="missing release",
                    reason_key="scope", next_evidence="label")
    (first / "out_1.jsonl").write_text(json.dumps(decision))
    fresh = [rows[0], dict(rows[1], country="ES"), dict(BASE, ref="c", name_ko="새 상품", name_en="New C")]
    (second / "inputs.jsonl").write_text("\n".join(map(json.dumps, fresh)))
    run(second, tmp_path, [first])
    output = second / "discovery.jsonl"
    now = {r["refs"][0]: r for r in read([output])}
    assert [(now[k]["change"], now[k]["previous_result"]) for k in "abc"] == [
        ("unchanged", "deferred"), ("changed", None), ("new", None)]
    copy = output.read_bytes()
    run(second, tmp_path, [first])
    assert copy == output.read_bytes()
    snap[8] = 14
    (tmp_path / "snapshot_0.jsonl").write_text(json.dumps(snap))
    run(second, tmp_path, [first])
    a = next(r for r in read([output]) if r["refs"] == ["a"])
    assert a["change"] == "changed" and not a["previous_result"]


def test_addition_review_needs_identity_domestic_evidence_and_current_parent(tmp_path):
    snap = ["p", "wine", "published", None, None, "도멘 에이 루즈", "Domaine A Rouge",
            "FR", 13, [], True, "Domaine A", None]
    (tmp_path / "snapshot_0.jsonl").write_text(json.dumps(snap))
    (tmp_path / "inputs.jsonl").write_text(json.dumps(dict(BASE, ref="a", vintage_year=2020)))
    output = tmp_path / "discovery.jsonl"
    run(tmp_path, tmp_path)
    [task] = read([output])
    assert not task["addition_review"]
    record = dict(field="catalog_identity", result="confirmed", reason="label checked",
                  action="new_vintage", parent_id="p", vintage_year=2020,
                  basis=task["basis"], candidate_id=task["candidate_id"],
                  identity_evidence="label:1", domestic_evidence="trade:2")
    decisions = tmp_path / "out_1.jsonl"
    for change in (dict(parent_id="other"), dict(vintage_year=2021), dict(domestic_evidence=" "),
                   dict(identity_evidence=None), dict(basis="stale"), dict(action="new_product"), {}):
        decisions.write_text(json.dumps({**record, **change}))
        run(tmp_path, tmp_path)
        [new] = read([output])
        assert new["addition_review"] is (not change)
    (tmp_path / "out_2.jsonl").write_text(json.dumps(dict(record, result="not_applicable")))
    with pytest.raises(ValueError, match="Conflicting reviews"):
        run(tmp_path, tmp_path)


def test_undated_product_identity_needs_its_own_review_without_duplicate_candidates(tmp_path):
    snap = ["p", "wine", "published", None, None, "도멘 에이 루즈", "Domaine A Rouge",
            "FR", 13, [], True, "Domaine A", None]
    (tmp_path / "snapshot_0.jsonl").write_text(json.dumps(snap))
    wine = dict(BASE, ref="I-1", name_en="Estate Blue Lake", name_ko="블루 레이크",
                producer_en="Blue Estate", vintage_year=2020)
    (tmp_path / "inputs.jsonl").write_text(json.dumps(wine))
    run(tmp_path, tmp_path)
    [task] = read([tmp_path / "discovery.jsonl"])
    product = dict(result="confirmed", reason="named product", identity_evidence="inputs.jsonl#I-1")
    review = dict(field="catalog_identity", result="deferred", reason="missing year",
                  reason_key="scope", next_evidence="dated label", vintage_year=2020,
                  basis=task["basis"], candidate_id=task["candidate_id"], product_review=product)
    decisions = tmp_path / "out_1.jsonl"
    decisions.write_text(json.dumps(review))
    run(tmp_path, tmp_path)
    [checked] = read([tmp_path / "discovery.jsonl"])
    assert checked["product_identity"] == product["identity_evidence"]
    assert "identity_evidence" not in checked and not checked["addition_review"]
    for change in [dict(possible_ids=["p"]), dict(vintage_year=2019),
                   dict(product_review=dict(product, vintage_year=2020)),
                   dict(product_review=dict(product, identity_evidence="inputs.jsonl#I-2"))]:
        decisions.write_text(json.dumps(review | change))
        with pytest.raises(ValueError, match="Invalid product identity"):
            run(tmp_path, tmp_path)


def test_full_name_can_point_to_company_while_short_name_points_to_brand():
    def product(iid, maker, name):
        return dict(id=iid, name_en=name, producer_en=maker, category="wine", country="NZ")

    catalog = Catalog([product("company", "Group", "Estate Pinot Grigio Hawkes Bay"),
                       product("brand", "Estate", "Estate Pinot Grigio Pinot Gris"),
                       product("other", "Other", "Other Pinot Grigio")])
    item = dict(category="wine", country="NZ", ref="a", producer_en="Estate",
                name_en="Estate Pinot Grigio", listed_name="Estate Hawke’s Bay Pinot Grigio",
                check_short_name=True, vintage_year=2025)
    [task] = discover(catalog, [item])
    assert task["catalog_ids"] == ["brand", "company"] and task["route"] == "review"
    exact = Catalog([product("company", "Group", "Estate Pinot Grigio Hawkes Bay"),
                     product("brand", "Estate", "Estate Pinot Grigio")])
    [task] = discover(exact, [item])
    assert task["route"] == "review" and not task["parent_id"]


def test_legacy_replay_requires_original_scope_and_identical_source_and_product(tmp_path):
    old, new, research = (tmp_path / name for name in ("old", "new", "current"))
    for folder in old, new, research:
        folder.mkdir()
    values = ["p", "wine", "published", None, None, "도멘 에이 루즈", "Domaine A Rouge",
              "FR", 13, [], True, "Domaine A", None]
    for folder in old, research:
        (folder / "snapshot_0.jsonl").write_text(json.dumps(values))
    source = dict(BASE, ref="x", vintage_year=2021)
    [product] = load_catalog(old)
    product.pop("scope")
    [legacy] = discover(Catalog([product]), [source])
    (old / "discovery.jsonl").write_text(json.dumps(legacy))
    decision = dict(candidate_id=legacy["candidate_id"], basis=legacy["basis"], field="catalog_identity",
                    result="confirmed", reason="dated listing", action="new_vintage", parent_id="p",
                    identity_evidence="dated-label", vintage_year=2021)
    (old / "out_1.jsonl").write_text(json.dumps(decision))

    def replay(original=old, **changes):
        (new / "inputs.jsonl").write_text(json.dumps(dict(source, **changes)))
        run(new, research, [old], legacy_research=original)
        [task] = read([new / "discovery.jsonl"])
        return task

    assert not replay(None)["previous_result"]
    assert replay()["identity_evidence"] == "dated-label"
    assert not replay(fields=["country"])["previous_result"]
    for k, value in ((2, "staging"), (8, 14), (9, ["another"])):
        altered = values.copy()
        altered[k] = value
        (research / "snapshot_0.jsonl").write_text(json.dumps(altered))
        assert not replay()["previous_result"]


def test_directed_merge_history_keeps_input_and_does_not_prove_identity(tmp_path):
    from tools.catalog.merge_history import read_merges

    csv = tmp_path / "merged.csv"
    csv.write_text("dropped_id,kept_id\nold,second\nanother,p\n")
    mapping = tmp_path / "merged.json"
    mapping.write_text('{"second":"p","old":"another"}')
    row = dict(BASE, ref="x", prior_ids=["old"])
    catalog = Catalog([PARENT, CHILD], read_merges([csv, mapping]))
    [task] = discover(catalog, [row])
    assert task["merged_ids"] == {"old": "p"} and task["route"] == "existing"
    assert row["prior_ids"] == ["old"]
    [renamed] = discover(catalog, [dict(row, name_en="Different", name_ko="다른 상품")])
    assert renamed["route"] == "review" and "prior_link" in renamed["issues"]
    csv.write_text("kept,other\np,x\n")
    with pytest.raises(ValueError, match="directed"):
        read_merges([csv])


@pytest.mark.parametrize("links", [
    {"old": {"old"}}, {"old": {"a"}, "a": {"old", "p"}}, {"old": {"missing", "p"}},
    {"old": {"p", "v"}}, {"old": {"v"}}, {"old": {"other"}},
])
def test_stale_wrong_scope_and_ambiguous_merges_remain_held(links):
    other = dict(PARENT, category="sake", country="JP", name_ko="사케", name_en="Japanese", aliases=[], id="other")
    [task] = discover(Catalog([PARENT, CHILD, other], links), [dict(BASE, ref="r", prior_ids=["old"], vintage_year=2022)])
    assert "retired_id" in task["issues"] and "merged_ids" not in task and not task["target_id"]


@pytest.mark.parametrize("patch,issue", [
    ({"name_ko": "발렌타인 18년"}, "product_name"),
    ({"name_ko": "발렌타인 12년 배치 3"}, "product_name"),
    ({"listed_name": "발렌타인 12년 2병 묶음"}, "packaging"),
    ({"producer_ko": "다른 생산자"}, "producer"),
    ({"abv": "42~45%"}, "abv"),
    ({"abv_min_percent": 38}, "abv"),
    ({"abv": 40, "abv_text": "39~41%"}, "abv"),
])
def test_identity_conflicts_are_not_hidden_by_the_english_title(patch, issue):
    from tools.catalog.domestic import assess

    p = dict(id="w", category="whisky", country="GB", name_ko="발렌타인 12년", name_en="Ballantine's 12",
             producer_ko="발렌타인", producer_en="Ballantine's", abv=40)
    source = dict(p, ref="x", **patch)
    [t] = discover(Catalog([p]), [source])
    assert issue in t["issues"] and t["route"] == "review"
    _, issues = assess(p, source, t, {"w": p})
    assert ("name_conflict" if issue == "product_name" else issue) in issues


def test_strength_ranges_and_release_grouping():
    from tools.catalog.domestic import detail_identity

    source = dict(BASE, ref="a", abv_min_percent=11, abv_max_percent=14)
    assert route(source, [dict(PARENT, abv=13)])["route"] == "existing"
    assert detail_identity(source) != detail_identity(dict(source, abv_max_percent=15))
    different = dict(source, ref="b", abv_min_percent=15, abv_max_percent=16)
    [task] = discover(Catalog([PARENT]), [source, different])
    assert task["issues"] == ["abv"]
    assert len(list(discover(Catalog([]), [source, different]))) == 2


@pytest.mark.parametrize("point, conflict", [(14, True), (15, False), (15.99, False), (16, True), (17, True)])
def test_sake_strength_has_the_same_boundary_throughout_review(point, conflict):
    from tools.catalog.domestic import assess
    from tools.catalog.product_spec import sake_strength
    from tools.catalog.review_batch import identity_holds

    bottle = dict(category="sake", country="JP", name_en="Example Sake", name_ko="시음 사케", producer_en="Brewery")
    target = dict(bottle, id="t", abv=point)
    source = dict(bottle, ref="x", **sake_strength("15度以上16度未満"))
    [task] = discover(Catalog([target]), [source])
    assert ("abv" in task["issues"]) == conflict
    _, issues = assess(target, source, task, {"t": target})
    assert ("abv" in issues) == conflict
    assert ("catalog_strength" in identity_holds(source, target)) == conflict


def test_open_and_closed_strengths_do_not_share_reviews():
    from tools.catalog.domestic import detail_identity
    from tools.catalog.normalization.abv import strength_conflict

    closed = dict(BASE, ref="x", abv_min_percent=15, abv_max_percent=16)
    opened = dict(closed, ref="y", upper_exclusive=True)
    assert detail_identity(closed) == detail_identity(dict(closed, upper_exclusive=False))
    assert detail_identity(closed) != detail_identity(opened)
    assert len(list(discover(Catalog([]), [closed, opened]))) == 2
    assert not strength_conflict(closed, {"abv": 16})
    assert strength_conflict(closed, opened, {"abv_text": "16-17%"})
    assert strength_conflict(dict(closed, upper_exclusive="false"))
    assert strength_conflict({"abv": 16, "upper_exclusive": True})
    assert strength_conflict({"upper_exclusive": True})


def test_abbreviated_vineyard_is_a_duplicate_lead_only():
    p = dict(PARENT, name_en="Estate Premier Cru Saint Paul", name_ko=None)
    result = route(dict(name_en="Estate 1er Cru St Paul", name_ko=None), [p])
    assert result["route"] == "review" and result["catalog_ids"] == ["p"]
    assert "possible_duplicate" in result["issues"]
    assert route(dict(name_ko="도멘 에이 1er 크뤼"), [dict(PARENT, name_ko="도멘 에이 프리미에 크뤼")])["route"] == "existing"


def test_translated_maker_needs_an_exact_individual_vintage_review(tmp_path):
    from tools.catalog.discovery import canonical_json, stable_database_uuid

    old, job = tmp_path / "old", tmp_path / "current"
    old.mkdir()
    job.mkdir()
    snap = ["p", "wine", "published", None, None, "도멘 에이 루즈", "Domaine A Rouge",
            "FR", 13, [], True, "Domaine A", "도멘 에이"]
    (tmp_path / "snapshot_0.jsonl").write_text(json.dumps(snap))
    wine = dict(BASE, ref="x", producer_ko="도멘 A", vintage_year=2023)
    [p] = load_catalog(tmp_path)
    [old_task] = discover(Catalog([p]), [dict(wine, producer_ko=p["producer_ko"])])
    old_task.pop("basis")
    p.pop("next_fields")
    header = {k: v for k, v in old_task.items() if k != "pending_fields"}
    basis = stable_database_uuid("discovery_review", canonical_json([header, [wine], [p]]))
    (old / "discovery.jsonl").write_text(json.dumps(dict(old_task, basis=basis)))
    decision = dict(field="catalog_identity", candidate_id=old_task["candidate_id"], basis=basis,
                    action="new_vintage", result="confirmed", parent_id="p", vintage_year=2023,
                    identity_evidence="inputs.jsonl#x", reason="confirmed alternative rendering")

    def replay(rows, **updates):
        (old / "out_1.jsonl").write_text(json.dumps(dict(decision, **updates)))
        (job / "inputs.jsonl").write_text("\n".join(map(json.dumps, rows)))
        run(job, tmp_path, [old])
        [task] = read([job / "discovery.jsonl"])
        return task

    assert replay([wine])["identity_evidence"] == "inputs.jsonl#x"
    for changed in (replay([dict(wine, producer_ko="다른 곳")]), replay([wine], identity_evidence="inputs.jsonl#z"),
                    replay([wine], parent_id="other"), replay([wine, dict(wine, ref="y")])):
        assert changed["route"] == "review" and "producer" in changed["issues"]
        assert not changed.get("identity_evidence") and not changed["addition_review"]


def test_transliterated_cuvee_suffix_is_not_a_package():
    from tools.catalog.domestic import assess

    wine = dict(PARENT, name_ko="샤르도네 라 마르세트")
    task = route(wine, [wine])
    assert task["route"] == "existing"
    assert assess(wine, wine, task, {"p": wine}) == ("same_scope", [])
    for title in ("시음 세트", "선물세트", "전용잔세트", "2병세트", "2종세트"):
        assert "packaging" in route(dict(listed_name=title))["issues"]
