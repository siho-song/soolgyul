import pytest

from tools.catalog.wine_identity import WineLabel, label_links, missing_grade_wait

WINE = {
    "id": "a",
    "producer": "Casa Alta",
    "country": "IT",
    "category": "wine",
    "name": "Casa Alta Costa Rosso Riserva",
}


def check(heading, *, tasks=(WINE,), maker_aliases=(), **kwargs):
    (row,) = label_links(
        tasks, [WineLabel("page", heading, **kwargs)], maker_aliases=maker_aliases
    )
    return row


def test_sections_can_share_words_without_losing_the_line():
    assert check(
        "Rosso Costa DOCG",
        line="Rosso Riserva",
        appellation="Costa D.O.C.G.",
        title="Rosso Riserva",
    ) == {"ref": "page", "ids": ["a"], "route": "review"}
    assert check("Alta Costa Riserva Rosso")["ids"] == []
    assert check("Alta Costa Riserva Rosso", maker_aliases=("Alta",))["ids"] == ["a"]


@pytest.mark.parametrize(
    "heading",
    [
        "Rosso Costa",
        "Rosso Costa Riserva Superiore",
        "Rosso Riserva Costa Costa",
        "Bianco Costa Riserva",
        "Rosso Costa Riserva Gift Box",
    ],
)
def test_does_not_strip_unexplained_qualifiers(heading):
    assert check(heading)["route"] == "unmatched"


def test_short_title_cannot_overrule_the_actual_product():
    assert (
        check("Costa Rosso Riserva Platinum", title="Costa Rosso Riserva")["route"]
        == "detail_review"
    )
    assert (
        check("Costa Rosso Riserva", title="Costa Rosso Riserva Platinum")["route"]
        == "detail_review"
    )
    assert check("Costa Rosso Riserva", title="Costa Rosso Riserva Set")["ids"] == []


def test_registered_alias_cannot_mask_a_grade_conflict():
    t = dict(WINE, aliases=["Costa Rouge DOC"])
    assert check("Costa Rouge DOCG", tasks=[t])["route"] == "grade_review"
    assert check("Rouge Costa D.O.C.", tasks=[t])["route"] == "detail_review"
    assert (
        check(
            "Rosso Riserva Costa DOC", tasks=[dict(WINE, name=WINE["name"] + " DOCG")]
        )["route"]
        == "grade_review"
    )


def test_registered_alias_can_expand_but_not_erase_a_line():
    t = dict(WINE, aliases=["Costa Rosso", "Costa Rosso Riserva Toscana"])
    assert check("Costa Rosso", tasks=[t])["route"] == "detail_review"
    assert check("Rosso Toscana Riserva Costa", tasks=[t])["route"] == "review"


def test_non_gap_sibling_including_its_alias_can_compete():
    sibling = dict(
        WINE, id="b", name="Rosso Alte", aliases=["Rosso Riserva Costa"], fields=[]
    )
    assert check("Costa Rosso Riserva", tasks=[WINE, sibling]) == {
        "ref": "page",
        "ids": ["a", "b"],
        "route": "ambiguous",
    }
    sibling["aliases"] = []
    assert (
        check("Costa Rosso Riserva", title="Rosso Alte", tasks=[WINE, sibling])["route"]
        == "ambiguous"
    )


def test_release_references_and_prior_disputes_remain_separate():
    for extra in [{"years": (2020, 2021)}, {"title": "Rosso Riserva Costa 2020"}]:
        assert check("Costa Rosso Riserva", **extra)["route"] == "release"
    assert check("Costa 2019 Rosso Riserva")["route"] == "release"
    assert (
        check("Costa Rosso Riserva", tasks=[dict(WINE, prior_conflicts=["strength"])])[
            "route"
        ]
        == "prior_conflict"
    )
    for name in ["Costa Rosso Riserva 2020", "Costa Rosso Riserva Gift Box"]:
        assert (
            check(
                "Rosso Riserva Costa",
                tasks=[dict(WINE, name=name, aliases=[WINE["name"]])],
            )["ids"]
            == []
        )


@pytest.mark.parametrize(
    "other",
    [
        {"country": "FR"},
        {"producer": "Alta"},
        {"category": "beer"},
        {"year": 2022},
        {"parent": "a"},
        {"id": "a"},
    ],
)
def test_bad_parent_pool_rejected(other):
    with pytest.raises(ValueError):
        check("Costa Rosso Riserva", tasks=[WINE, dict(WINE, **({"id": "b"} | other))])


def test_invalid_or_duplicated_label():
    with pytest.raises(ValueError):
        check("   ", line="Rosso")
    with pytest.raises(ValueError):
        check("Rosso", years=(21,))
    with pytest.raises(ValueError):
        list(label_links([WINE], [WineLabel("page", "Rosso")] * 2))


def grade_wait(*, source=None, item=None, **kwargs):
    target = dict(WINE, scope="published", parent=None, year=None)
    detail = {
        "ref": "p1",
        "prior_ids": ["a"],
        "years": [],
        "category": "wine",
        "country": "IT",
        "producer_en": "Casa Alta",
        "listed_name": "Costa Rosso",
        "name_en": "Casa Alta Costa Rosso",
    }
    checks = {
        "product_refs": {"p1"},
        "detail_checked": True,
        "other_checks": [],
        "new_evidence": False,
    }
    return missing_grade_wait(
        target | (item or {}), detail | (source or {}), **(checks | kwargs)
    )


def test_missing_grade_is_a_request_for_evidence_only():
    result = grade_wait()
    assert result["id"] == "a" and result["ref"] == "p1"
    assert "Riserva" in result["reason"] and "라벨" in result["next_evidence"]
    assert "value" not in result
    assert grade_wait(item={"name": "Casa Alta Costa Reserva Rosso"})
    assert grade_wait(source={"listed_name": "Casa Alta Costa Rosso"})


@pytest.mark.parametrize(
    "options",
    [
        {"item": {"name": "Casa Alta Costa Rosso"}},
        {"item": {"ref": "p2"}},
        {"item": {"name": "Casa Alta Riserva Costa Rosso"}},
        {"source": {"status": "incomplete"}},
        {"source": {"status": "listed"}},
        {"source": {"status": "unknown"}},
        {"source": {"related": ["p2"]}},
        {"source": {"new_evidence": "라벨"}},
        {"source": {"unavailable_refs": ["p1"]}},
        {"item": {"name": "Casa Alta Costa Rosso Gran Reserva"}},
        {"item": {"name": "Casa Alta Costa Rosso Riserva 2019"}},
        {"item": {"name": "Casa Alta Costa Rosso Riserva 1.5 L"}},
        {"item": {"name": "Casa Alta Costa Rosso Riserva Gift"}},
        {"item": {"scope": "vintage", "year": 2020, "parent": "b"}},
        {"item": {"prior_conflicts": ["abv"]}},
        {"source": {"listed_name": "Costa Rosso Riserva"}},
        {"source": {"name_en": "Casa Alta Rosso Costa"}},
        {"source": {"name_en": "Casa Alta Costa Rosso Superiore"}},
        {"source": {"name_en": "Casa Alta Costa Rosso 2020"}},
        {"source": {"name_en": "Casa Alta Costa-Rosso 750ml"}},
        {"source": {"producer_en": "Santa Alta"}},
        {"source": {"country": "ES"}},
        {"source": {"prior_ids": ["a", "b"]}},
        {"source": {"years": [2022]}},
        {"source": {"abv": 14}, "item": {"abv": 13}},
        {"source": {"market": "US"}},
        {"source": {"flags": ["region"]}},
        {"product_refs": {"p1", "p2"}},
        {"other_checks": ["identity"]},
        {"detail_checked": False},
        {"new_evidence": True},
    ],
)
def test_unresolved_editions_keep_their_review_route(options):
    assert grade_wait(**options) is None
