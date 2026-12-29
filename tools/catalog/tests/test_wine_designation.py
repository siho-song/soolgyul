import pytest

from tools.catalog.wine_designation import (
    RULES,
    label_basis,
    label_signals,
    prior_label_screen,
    process_lead,
)

PRODUCT = {
    "category": "wine",
    "scope": "published",
    "name": "Casa Nuova Barolo",
    "producer": "Casa Nuova",
    "year": None,
    "parent": None,
    "country": "IT",
    "region": "it_barolo",
    "style": "red_wine",
    "grapes": ["nebbiolo"],
    "process": [],
    "abv": 14,
}


@pytest.mark.parametrize("designation", RULES)
def test_only_designations_matching_dictionary_and_jurisdiction(designation):
    region, _, process = RULES[designation]
    style = (
        "sparkling_wine"
        if process == "bottle_secondary_fermentation"
        else "port_wine"
        if designation == "Porto"
        else "red_wine"
    )
    row = dict(
        PRODUCT,
        name="Casa Nuova " + designation,
        country=region[:2].upper(),
        region=region,
        style=style,
    )
    assert process_lead(row, designation) == process
    assert process_lead(dict(row, region="fr_bordeaux"), designation) is None
    assert process_lead(dict(row, style="white_wine"), designation) is None


@pytest.mark.parametrize(
    "change",
    [
        {"category": "whisky"},
        {"scope": "staging"},
        {"year": 2019},
        {"name": "Casa Nuova Barolo 2019"},
        {"parent": "other"},
        {"process": ["oak"]},
        {"abv": None},
        {"producer": ""},
        {"country": "FR"},
        {"country": None},
        {"grapes": ["dolcetto"]},
        {"name": "Marchesi di Barolo Dolcetto d’Alba"},
        {"name": "Casa Nuova Barolo Chinato"},
    ],
)
def test_never_propagate_to_other_scopes_or_products(change):
    assert process_lead({**PRODUCT, **change}, "Barolo") is None


def test_still_subzone_and_region_only():
    p = dict(
        PRODUCT,
        style="sparkling_wine",
        country="FR",
        region="fr_coteaux_champenois",
        name="Brut",
    )
    assert process_lead(p, "Champagne") is None
    assert (
        process_lead(dict(p, region="fr_cote_des_blancs"), "Champagne")
        == "bottle_secondary_fermentation"
    )
    assert process_lead(p, "Brut") is None
    assert label_signals(p, "Champagne", ["Casa Nuova", "Brut"]) == {"designation"}


def test_maker_is_not_an_appellation():
    p = dict(PRODUCT, producer="Marchesi di Barolo")
    assert label_signals(
        p, "Barolo", [], visual="Marchesi di Barolo Dolcetto d’Alba"
    ) == {"designation"}
    assert not label_signals(PRODUCT, "Barolo", ["CASA NUOVA", "BAROLO"])
    assert "producer" in label_signals(PRODUCT, "Barolo", ["Casa", "Barolo"])
    assert "title" in label_signals(
        dict(PRODUCT, name="Casa Nuova Barolo Riserva"),
        "Barolo",
        ["Casa Nuova", "Barolo"],
    )


def test_label_sections_and_conflicts():
    p = dict(PRODUCT, name="Casa Nuova Amarone della Valpolicella")
    d = "Amarone della Valpolicella"
    assert not label_signals(p, d, ["Casa Nuova", "AMARONE", "della Valpolicella"])
    assert label_signals(p, d, ["Amarone", "Casa Nuova", "della Valpolicella"]) == {
        "designation"
    }
    assert label_signals(
        PRODUCT, "Barolo", ["Casa Nuova", "Barolo", "Riserva", "14.5% vol"]
    ) == {"variant", "strength_note"}
    p = dict(PRODUCT, name="Casa Nuova Blanc de Noirs", grapes=["pinot_blanc"])
    assert label_signals(
        p, "Champagne", ["Champagne", "Casa Nuova", "Blanc de Noirs"]
    ) == {"grape_colour"}


@pytest.mark.parametrize(
    "ocr", ["ale:15,55 vil", "145% mol", "ALC: 14,55 m", "14,51 vol"]
)
def test_ocr_strength_candidates_require_inspection_not_number_correction(ocr):
    assert label_signals(PRODUCT, "Barolo", ["Casa Nuova", "BAROLO", ocr]) == {
        "strength_note"
    }


def test_collection_number_can_identify_a_different_release():
    p = dict(PRODUCT, name="Casa Nuova Collection")
    lines = ["Casa Nuova", "Champagne", "Collection", "243"]
    assert label_signals(p, "Champagne", lines) == {"variant"}
    assert not label_signals(
        dict(p, name="Casa Nuova Collection 243"), "Champagne", lines
    )


def test_reuse_depends_on_exact_image_product_and_reader():
    p = dict(PRODUCT, id="one", ko="바롤로")
    row = {
        "id": "one",
        "basis": label_basis(p, b"image", reader="vision-1"),
        "status": "title",
    }
    assert prior_label_screen(row, p, b"image", reader="vision-1") == row
    for change in (
        {"abv": 14.5},
        {"id": "two"},
        {"style": "white_wine"},
        {"producer": "Other"},
        {"process": ["wooden_cask"]},
    ):
        assert (
            prior_label_screen(row, {**p, **change}, b"image", reader="vision-1")
            is None
        )
    assert prior_label_screen(row, p, b"new", reader="vision-1") is None
    assert prior_label_screen(row, p, b"image", reader="vision-2") is None
    assert prior_label_screen(row, p, b"", reader="vision-1") is None
    with pytest.raises(ValueError):
        label_basis(p, b"", reader="vision-1")
