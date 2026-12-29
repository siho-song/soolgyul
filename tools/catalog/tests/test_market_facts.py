import pytest

from tools.catalog.discovery import read, run
from tools.catalog.field_rules.review_queue import combine
from tools.catalog.inventory import save
from tools.catalog.normalization.market import normalize, strength_reviews


SOURCE = dict(ref="M-17", category="wine", name_ko="예제", name_en="Example Red", country="FR",
              prior_ids=["b"], fields=["korea_sale_seen"])
OFFER = dict(top=17, item=123, name_ko="예제", name_en="Example Red", category="와인",
             country="프랑스", region="보르도", size="750ml", abv_text="12,5~14%",
             grapes=["메를로(60%)", "카베르네 소비뇽 40%"], tastes={"당도": 3, "타닌": 4},
             price=12345, photo="https://example.invalid/bottle")


def test_originals_and_dictionary_candidates_are_separate_from_catalog_facts():
    observation = normalize(OFFER, SOURCE)
    assert not observation["issues"]
    assert observation["raw"]["size"] == "750ml"
    assert observation["raw"]["grapes"] == OFFER["grapes"]
    assert "price" not in observation["raw"] and "photo" not in observation["raw"]
    fields = observation["proposed"]
    assert fields["region_key"] == "fr_bordeaux"
    assert fields["strength"] == dict(abv_percent=None, abv_min_percent=12.5, abv_max_percent=14)
    assert [g["key"] for g in fields["grapes"]] == ["merlot", "cabernet_sauvignon"]
    assert fields["reported_levels"] == {"sweetness": 3, "tannin": 4}
    assert "level_sources" not in fields
    assert "region_identity" in normalize(OFFER, dict(SOURCE, country="US"))["issues"]


@pytest.mark.parametrize("patch,issue", [
    ({"grapes": ["메를로(70%)", "사전에없는품종(50%)"]}, "over_total"),
    ({"grapes": ["메를로(30%)", "메를롯(40%)"]}, "duplicate_grape"),
    ({"grapes": ["메를로(100%)", "샤르도네"]}, "no_room"),
    ({"grapes": ["메를로(40%)", "샤르도네(50%)"]}, "incomplete_total"),
    ({"grapes": ["미등록품종"]}, "grape_identity"),
    ({"grapes": ["메를로(25~30%)"]}, "grape_share_format"),
    ({"abv": 13.25}, "abv_derived_value"),
    ({"abv_text": "표기 없음"}, "abv_format"),
    ({"abv_text": "85%"}, "abv_format"),
    ({"tastes": {"바디": 0, "산미": 6}}, "taste_scale"),
])
def test_bad_fields_keep_raw_values_and_do_not_erase_the_rest(patch, issue):
    observation = normalize(dict(OFFER, **patch), SOURCE)
    assert issue in observation["issues"]
    assert observation["proposed"]["region_key"] == "fr_bordeaux"
    assert all(observation["raw"][k] == v for k, v in patch.items())
    if issue == "taste_scale":
        assert "reported_levels" not in observation["proposed"]


def test_market_review_is_tied_to_current_identity_and_does_not_grant_authority(tmp_path):
    job = tmp_path / "new"
    job.mkdir()
    snap = ["b", "wine", "published", None, None, "예제", "Example Red", "FR", 15, [], True, "Maker", None]
    save(tmp_path / "snapshot_0.jsonl", [snap])
    save(job / "inputs.jsonl", [SOURCE])
    run(job, tmp_path)
    original = (job / "discovery.jsonl").read_bytes()
    archive = tmp_path / "market.jsonl"
    save(archive, [OFFER])
    run(job, tmp_path, market_records=archive)
    assert (job / "discovery.jsonl").read_bytes() == original
    [obs] = read([job / "market_facts.jsonl"])
    assert obs["issues"] == ["abv_conflict", "identity_review"]
    assert obs["review_only"] and obs["compared_id"] == "b"
    item = dict(SOURCE, id="b", publish_status="published", abv_percent=15, country_code="FR",
                style_key="red_wine", producer_key="maker")
    market = list(strength_reviews(job, {"b": item}))
    [task] = combine({"b": item}, [], [], [], [], {}, market=market)
    assert task["fields"]["abv_percent"]["market_differences"][0]["ref"] == "M-17"
    for change in ({"name_ko": "다른 상품"}, {"country_code": "US"}, {"abv_percent": 13}):
        assert not list(strength_reviews(job, {"b": dict(item, **change)}))
    save(job / "market_facts.jsonl", [dict(obs, compared_id="other")])
    with pytest.raises(ValueError, match="Stale"):
        list(strength_reviews(job, {"b": item}))
    for lines in ([], [OFFER, OFFER], [dict(OFFER, name_ko="다른 이름")]):
        save(archive, lines)
        with pytest.raises(ValueError):
            run(job, tmp_path, market_records=archive)
        assert (job / "discovery.jsonl").read_bytes() == original
