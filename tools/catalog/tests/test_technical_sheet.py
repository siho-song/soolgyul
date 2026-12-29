import json
import subprocess

import pytest

from tools.catalog.technical_sheet import extract

WINE = {
    "category": "wine",
    "name_en": "Estate Pinot Noir 2022",
    "vintage_year": 2022,
    "abv": 13.5,
}
SPIRIT = {
    "category": "whisky",
    "country": "US",
    "name_en": "Rye Single Barrel",
    "abv": 50,
}


def sheet(text, name=WINE["name_en"]):
    return extract(name + "\n" + text, "wine_pdf", WINE)


def wine_detail(content):
    return extract(
        '<title>Estate Pinot Noir 2022 – Agency</title><h1 class="product-name">Estate Pinot Noir 2022</h1>'
        + content,
        "wine_detail",
        WINE,
    )


def whisky(content, title="Rye Single Barrel"):
    return extract(
        f'<title>Maker | {title}</title><div class="brand-info"><h3 class="top-bar">Rye Single Barrel</h3>'
        + content
        + "</div>",
        "us_whisky_detail",
        SPIRIT,
    )


def test_definition_lists_and_sections():
    r = wine_detail("""<dt>Grapes</dt><dd><ul><li>90% Pinot Noir</li><li>10% Merlot</li></ul></dd>
    <dt>Alcohol by volume</dt><dd>13,5%</dd><dt>New oak</dt><dd>75%</dd>
    <p class="intro">Aromas of lemon and pear. On the palate, vanilla. A finish of dried cranberry.</p>
    <h2>Winemaking</h2><p>Fermented for 3-4 weeks and aged for 12–15 months in oak barrels.</p>
    <h2>Enjoy with:</h2><p>Aromas of cherry and chocolate.</p>""")
    assert not r["flags"] and r["review_only"]
    assert r["grape_shares"] == {"pinot_noir": 90, "merlot": 10}
    assert r["abv_percent"] == 13.5
    assert r["maturation"] == {
        "months_min": 12,
        "months_max": 15,
        "oak": True,
        "barrel": True,
    }
    assert [(v["section"], v["expression"], v["tag"]) for v in r["observations"]] == [
        ("aroma", "레몬", None),
        ("aroma", "배", None),
        ("palate", "바닐라", None),
        ("finish", "말린 크랜베리", None),
    ]
    assert "Agency" not in json.dumps(r)


def test_no_transfer_between_stages_or_sections():
    r = sheet(
        "Fermented in new French oak barrels. Ageing usually lasts 15 months on fine lees.\nTasting Notes\nAromas of oak. On the palate, mint. The finish is warm and long.\nHarvest\nAromas of plums."
    )
    assert r["maturation"] == {
        "months_min": 15,
        "months_max": 15,
        "usual": True,
        "lees": True,
    }
    assert [x["expression"] for x in r["observations"]] == ["오크", "민트"]


def test_branching_and_unknown_scopes():
    r = sheet("Alcohol: 13.8%\n2024 | 99 points", "Estate Pinot Noir 2021")
    assert set(r["flags"]) >= {"identity_review", "vintage_review", "abv_conflict"}
    for name in ("Estate Pinot Noir", "Award 2022", "2019 and 2022", "Harvest 2022"):
        r = sheet("Gold medal 2022\n© 2022", name)
        assert "vintage_review" in r["flags"] and "vintage_year" not in r
    r = sheet("Harvest\nOrigin\n: 2023\n: Estate")
    assert "harvest_review" in r["flags"]


@pytest.mark.parametrize(
    "body",
    [
        "Alcohol: 13%\fAnother 2022\nAlcohol: 14%",
        "Alcohol: 13%\nAlcohol: 14%",
        "2020 ESTATE RED\n2021 ESTATE WHITE\nAlcohol: 13%",
        "Vintage 2021\nVintage 2022\nAlcohol: 14%",
    ],
)
def test_ambiguous_document(body):
    r = sheet(body)
    assert set(r) == {"review_only", "evidence_id", "flags"} and r["flags"]


@pytest.mark.parametrize(
    "body",
    [
        "Grapes: Merlot",
        "Merlot",
        "The vineyard is 100% Merlot",
        "Blend: 95% Pinot Noir",
        "Blend: 50% Pinot Noir, 50% Pinot Noir",
        "Blend: 100% Merlot with traces of Syrah",
        "Blend: 100% Merlot\nBlend: 100% Pinot Noir",
        "Blend: 60% Merlot, 40% Unknown",
        "Barrel: 100% new French oak",
    ],
)
def test_grape_shares_must_be_complete(body):
    assert "grape_shares" not in sheet(body)


@pytest.mark.parametrize(
    "cell",
    [
        "Cabernet Sauvignon 85 % Merlot 15%",
        "85% Cabernet Sauvignon 15 % Merlot",
    ],
)
def test_flat_varietal_mix_in_either_order(cell):
    r = sheet("Varietal mix " + cell)
    assert r["grape_shares"] == {"cabernet_sauvignon": 85, "merlot": 15}


@pytest.mark.parametrize(
    "cell",
    [
        "70% Merlot 30% Merlot",
        "Merlot 75% Malbec 20%",
        "Merlot 70% 30% Malbec",
        "75% Merlot 25% unknown",
        "Merlot 80% Malbec 20% new oak 50%",
        "80% Merlot 20% Malbec oak",
    ],
)
def test_flat_varietal_mix_rejects_partial_and_mixed_cells(cell):
    assert "grape_shares" not in sheet("Varietal mix: " + cell)


def test_varietal_mix_requires_a_wine_composition_heading():
    assert "grape_shares" not in sheet("Vineyard varietal mix 100% Merlot")
    assert "grape_shares" not in sheet("Varietal mix 100% Merlot\nBlend: 100% Malbec")


def test_table_and_narrative_blend():
    r = sheet(
        "Wine Blend\n40% Cabernet Sauvignon\n40% Merlot\n20% Petit Verdot\nAlcohol: 13.5%"
    )
    assert r["grape_shares"] == {
        "cabernet_sauvignon": 40,
        "merlot": 40,
        "petit_verdot": 20,
    }
    r = sheet(
        "The wine was aged for 20 months in French oak barrels (45% new). The final blend is\n88% Cabernet Sauvignon, 10% Cabernet Franc, 1% Petit Verdot, and 1% Malbec.\nWine Analysis: 14.2% alcohol • 3.64 pH"
    )
    assert r["maturation"]["new_percent"] == 45 and r["abv_percent"] == 14.2
    assert sum(r["grape_shares"].values()) == 100 and len(r["grape_shares"]) == 4


@pytest.mark.parametrize(
    "body",
    [
        "ABV: 12–14%",
        "ABV: <13%",
        "Alcohol: 101%",
        "Alcohol: 13% or 14%",
        "Barrels: 15% new",
        "pH: 3.22",
        "Alcohol: 0.5 g/L",
        "100 proof",
        "ABV: 13%\nAlcohol: 14%",
    ],
)
def test_no_abv_guess(body):
    assert "abv_percent" not in sheet(body)


@pytest.mark.parametrize(
    "body",
    [
        "Ageing: 24 months, 12 of which spent in French oak barrels.",
        "Aged 12 months in oak and then a further 6 months in bottle.",
        "Aged for 18 months in oak. Aged for 17 months in oak.",
        "Aged for up to 6 months.",
        "Not aged for 9 months in oak.",
        "Barrel aging\n18\nmonths\n171/2\nmonths",
        "Maturation: aged 7 to\nVineyards\n9 months in oak.",
        "Fermented in oak for 4 months. Ageing potential: 20 years.",
        "Aged for at least 6 months.",
        "30% aged 6 months in oak.",
        (
            "The wine is aged 18 months in tanks. The aroma is vanilla."
            " It is aged 18 months in oak."
        ),
    ],
)
def test_do_not_force_duration_or_vessel(body):
    assert "maturation" not in sheet(body)


def test_aging_boundaries_and_missing_qualifiers():
    r = sheet(
        "Ageing: 12-14 months in large Slavonian oak barrels\nBottle ageing: 6 months"
    )
    assert r["maturation"] == {
        "months_min": 12,
        "months_max": 14,
        "oak": True,
        "barrel": True,
    }
    r = sheet("The parcels are moved into old barriques for 2 years.")
    assert r["maturation"] == {"months_min": 24, "months_max": 24, "barrel": True}


def test_whisky_excludes_comments_reviews_and_repeated_mobile_content():
    notes = "<h2>Tasting Notes</h2><ul><li>Color: Leather</li><li>Aroma: Vanilla</li><li>Taste: Cocoa</li><li>Finish: Warm, long, dry</li></ul>"
    r = whisky(
        "<p>Proof: 100 Proof<br><!-- Age: 8 Years Old --></p><p hidden>Proof: 120 Proof</p><script>Age: 18 Years Old</script>"
        + notes * 2
        + "<h2>Recipes</h2><li>Aroma: Lime</li>"
    )
    assert r["abv_percent"] == 50 and "age_years" not in r
    assert [x["section"] for x in r["observations"]] == ["aroma", "palate"]
    r = whisky(
        "<p>Proof: 100 Proof<br>Age: 4 Years Old</p>", "Rye Single Barrel Reserve"
    )
    assert r["age_years"] == 4 and "page_title" in r["flags"]
    assert "abv_percent" not in whisky("<p>Proof: 95-110 Proof</p>")
    with pytest.raises(ValueError):
        extract("<h3>Rye</h3>", "us_whisky_detail", dict(SPIRIT, country="GB"))


def test_missing_and_duplicate_fields():
    assert "observations" not in whisky(
        "<h2>Tasting Notes</h2><li>Aroma: Spice</li><li>Aroma: Cocoa</li>"
    )
    assert "abv_percent" not in wine_detail(
        '<h1 class="product-name">Other</h1><dt>ABV</dt><dd>14%</dd>'
    )
    assert "observations" not in sheet(
        "Tasting Notes\nNo aromas of vanilla. The finish is long, dry and warm."
    )
    assert "page_review" in extract("", "wine_pdf", WINE)["flags"]


def test_pdf_transport_and_document_id(monkeypatch):
    def run(args, **opts):
        assert args[0] == "pdftotext" and opts["input"] == b"%PDF-1.6"
        assert opts["timeout"] and opts["check"]
        return subprocess.CompletedProcess(
            args, 0, b"Estate Pinot Noir 2022\nAlcohol: 13.5%"
        )

    monkeypatch.setattr(subprocess, "run", run)
    r = extract(b"%PDF-1.6", "wine_pdf", WINE)
    assert r == sheet("Alcohol: 13.5%")
    assert r["evidence_id"] != sheet("Alcohol: 14%")["evidence_id"]
    with pytest.raises(ValueError):
        extract(b"<html>", "wine_pdf", WINE)
    with pytest.raises(ValueError):
        extract("wine", "other", WINE)


def test_slice_of_maturation_and_multiple_stages_stay_for_review():
    for text in (
        "Ageing: 20 months, of which 6 in oak barrels.",
        "Aged for 20 months including six months in barrel.",
        "The wine was aged 6 months in oak and 3 months in steel.",
    ):
        r = sheet(text)
        assert "aging_review" in r["flags"] and "maturation" not in r
    assert not sheet("Aged for 12 months\nTasting Notes\nNose of oak.")[
        "maturation"
    ].get("oak")


def test_scope_review_and_single_batch_guard():
    assert "vintage_year" not in sheet("Harvest: 2020\nAlcohol: 13.5%")
    r = sheet("Vintage 2018\nAlcohol: 13.5%")
    assert "multiple_sections" in r["flags"] and "abv_percent" not in r
    r = whisky(
        "<p>Proof: 100 Proof</p><h2>Recipes</h2><p>Proof: 110 Proof<br>Age: 9 Years Old</p>"
    )
    assert r["abv_percent"] == 50 and "age_years" not in r


def test_repeatable_candidate_shape_and_read_errors(monkeypatch):
    r = sheet(
        "Tasting Notes\nThe nose has vanilla. On the palate, cherry. The finish is bitter."
    )
    assert r["review_only"] and all(x["tag"] is None for x in r["observations"])

    def error(*args, **kwargs):
        raise subprocess.TimeoutExpired("pdftotext", 12)

    monkeypatch.setattr(subprocess, "run", error)
    with pytest.raises(ValueError, match="visual review"):
        extract(b"%PDF-1.6", "wine_pdf", WINE)


def test_batch_reuses_pdf_but_checks_each_vintage(monkeypatch):
    from tools.catalog.technical_sheet import extract_batch

    calls = []

    def convert(blob):
        calls.append(blob)
        return "Estate Pinot Noir 2022\nAlcohol: 13.5%"

    monkeypatch.setattr("tools.catalog.technical_sheet.pdf_text", convert)
    pairs = [
        {
            "case": 1,
            "target": dict(WINE, id="id-1"),
            "layout": "wine_pdf",
            "document": b"shared",
        },
        {
            "case": 2,
            "target": dict(WINE, candidate_id="id-2", vintage_year=2021),
            "layout": "wine_pdf",
            "document": b"shared",
        },
    ]
    a, b = extract_batch(pairs)
    assert calls == [b"shared"]
    assert a["extraction"]["evidence_id"] == b["extraction"]["evidence_id"]
    assert not a["extraction"]["flags"] and "vintage_review" in b["extraction"]["flags"]
    assert a["target_id"] != b["target_id"] and "document" not in a
    with pytest.raises(ValueError):
        list(extract_batch([pairs[0], pairs[0]]))
    with pytest.raises(ValueError):
        list(extract_batch([dict(pairs[0], target=WINE)]))


def test_pdf_explicit_sections_stop_at_next_field():
    r = sheet(
        "Colour: rose\nNose: red fruits and vanilla\nPalate: plum\nFinish: pepper\nMatching: Game meat and chocolate\nAging potential: 18 months"
    )
    assert [(v["section"], v["expression"]) for v in r["observations"]] == [
        ("aroma", "붉은 과일"),
        ("aroma", "바닐라"),
        ("palate", "자두"),
        ("finish", "후추"),
    ]
    assert "maturation" not in r and "note_review" in r["flags"]


@pytest.mark.parametrize(
    "claim",
    [
        "This blend of Merlot, Malbec and Cabernet Sauvignon has a fine nose.",
        "Petit Verdot and Malbec were added to the final blend.",
        "The final blend contains Cabernet Franc and Merlot.",
    ],
)
def test_final_blend_text_can_contradict_complete_table(claim):
    r = wine_detail(
        "<dt>Grapes</dt><dd>90% Merlot; 10% Cabernet Sauvignon</dd>"
        + f'<p class="intro">{claim}</p>'
    )
    assert "grape_shares" not in r and "blend_conflict" in r["flags"]
    assert r["blend_discrepancy"]["listed"]["merlot"] == 90
    assert r["blend_discrepancy"]["additional_mentions"]


def test_dont_change_blend_for_maceration_or_vineyard_names():
    r = wine_detail(
        "<dt>Grapes</dt><dd>85% Carmenere; 15% Mourvedre</dd>"
        "<h2>Winemaking</h2><p>Merlot was macerated for 10 days. "
        "The final blend was aged 12 months in French oak barrels.</p>"
    )
    assert r["grape_shares"] == {"carmenere": 85, "mourvedre": 15}
    assert r["maturation"]["months_min"] == 12


@pytest.mark.parametrize(
    ("grapes", "flag"),
    [
        ("100% Chardonnay; Merlot", "blend_conflict"),
        ("98% Pinot Grigio", "incomplete_blend"),
        ("75% Cabernet Sauvignon; 30% Malbec", "blend_conflict"),
        ("Merlot", "blend_review"),
    ],
)
def test_unfinished_blend_is_not_a_complete_observation(grapes, flag):
    r = wine_detail(f"<dt>Grapes</dt><dd>{grapes}</dd>")
    assert flag in r["flags"] and "grape_shares" not in r


def test_label_column_requires_review_not_arbitrary_percentages():
    r = sheet("Blend\nHarvest\nBarrel Ageing\n80% Merlot\n20% Malbec\n38% new oak")
    assert r["grape_shares"] == {"merlot": 80, "malbec": 20}
    assert "blend_columns" in r["flags"]
    r = sheet("Blend\nVineyard composition\n100% Merlot")
    assert "grape_shares" not in r
    r = sheet(
        "Composition\nW I N E M A K I N G  I N F O R M AT I O N\n100% Chardonnay\n78% fermented on oak staves."
    )
    assert r["grape_shares"] == {"chardonnay": 100}
    assert "maturation" not in r


@pytest.mark.parametrize(
    ("text", "months"),
    [
        (
            "The final blend was racked to French oak barrels (30% new) and aged for 18 months.",
            18,
        ),
        ("Aging Fifteen months in barrel", 15),
        ("The wine was aged sur lie for six months.", 6),
        ("Aged for 13-months in oak barrels.", 13),
        ("Fermented in steel and then aged for nine months in oak.", 9),
        ("The wine transferred to barrels for ten months malolactic and aging.", 10),
    ],
)
def test_anchored_months(text, months):
    r = sheet(text)
    assert r["maturation"]["months_min"] == r["maturation"]["months_max"] == months


@pytest.mark.parametrize(
    "text",
    [
        "Aged in oak for 12 months. Blended and further aged for another 12 months.",
        "The wine was aged for eleven months in barrels and 10% in foudres.",
        "Aged in barrel for twenty-one months.",
        "Aged 3 months and another six months after bottling.",
        "Up to 20% of the wine transferred to barrels for ten months malolactic and aging.",
        "Aging in tanks and oak for 11 months.",
    ],
)
def test_unsupported_or_separate_stages(text):
    assert "maturation" not in sheet(text)


def test_repeated_intro_and_note_boundaries():
    r = wine_detail(
        '<p class="intro">Aged 9 months in oak. Nose of blackberries and lily of the valley.</p>'
        "<h2>Winemaking</h2><p>Aged 9 months in oak. Nose of blackberries and lily of the valley.</p>"
    )
    assert "maturation" not in r and "repeated_note" in r["flags"]
    assert [obs["expression"] for obs in r["observations"]] == ["블랙베리", "은방울꽃"]
    r = sheet(
        "WINEMAKER’S NOTES\nTropical fruit aromas. A mix of aromas with citrus and pineapple flavors. Black fruits on the palate."
    )
    assert [(o["section"], o["expression"]) for o in r["observations"]] == [
        ("aroma", "열대과일"),
        ("palate", "검은 과일"),
    ]


def test_source_routing_never_approves_and_separates_vintages():
    from tools.catalog.technical_sheet import review_route

    r = sheet("Alcohol: 13.5%")
    assert review_route(WINE, r)["route"] == "reader"
    assert review_route(WINE, dict(r, label_abv_percent=13.5))["route"] == "reader"
    assert review_route(dict(WINE, abv=None), dict(r, label_abv_percent=14)) == {
        "route": "sol",
        "checks": ["abv_conflict"],
    }
    assert review_route(WINE, r, conflicts=["producer"])["route"] == "sol"
    assert review_route(dict(WINE, abv=13), r)["route"] == "sol"
    assert (
        review_route(WINE, sheet("Alcohol: 14%", "Pinot Noir 2021"))["route"]
        == "visual"
    )
    assert review_route(WINE, sheet("Alcohol: 14%", "Pinot Noir"))["route"] == "visual"
    assert (
        review_route(
            WINE, sheet("Aged 12 months. Further aged for another 12 months.")
        )["route"]
        == "sol"
    )
    assert review_route(WINE, sheet("A\fB"))["route"] == "sol"
    assert review_route(SPIRIT, whisky("<p>Proof: 100 Proof</p>"))["route"] == "reader"
    with pytest.raises(ValueError):
        review_route(WINE, {"review_only": False})


@pytest.mark.parametrize(
    ("sentence", "months", "new"),
    [
        ("Aged for 14 months in French oak barrels, 30% of which were new.", 14, 30),
        ("16 Months Barrel Aged in French oak, 45% new", 16, 45),
        (
            "Traditional red wine vinification followed by 15 months ageing in French oak barrels (50% new).",
            15,
            50,
        ),
        ("Left maturing on lees with frequent stirring for 12 months.", 12, None),
    ],
)
def test_new_wood_percent_and_months_are_separate(sentence, months, new):
    r = wine_detail("<h2>Winemaking</h2><p>" + sentence + "</p>")
    assert r["maturation"]["months_min"] == months
    assert r["maturation"].get("new_percent") == new
    assert r["maturation"].get("lees", False) == (new is None)


def test_aroma_described_on_palate_stays_on_palate():
    r = sheet(
        "Tasting notes\nThe palate features aromas of mandarin and tropical fruits."
    )
    assert all(o["section"] == "palate" for o in r["observations"])


def test_edition_qualifier_and_external_check_override_missing_vintage():
    from tools.catalog.technical_sheet import review_route

    r = extract(
        '<title>Estate Pinot Noir Organic 2022</title><h1 class="product-name">Estate Pinot Noir Organic 2022</h1>',
        "wine_detail",
        WINE,
    )
    assert "edition_review" in r["flags"] and review_route(WINE, r)["route"] == "sol"
    assert (
        review_route(
            WINE, sheet("Alcohol: 14%", "Estate Pinot Noir"), conflicts=["producer"]
        )["route"]
        == "sol"
    )


def test_route_competing_product_and_new_vintage_scope():
    from tools.catalog.technical_sheet import review_route

    t = dict(WINE, candidate_id="c", parent_id="p", abv=None)
    d = {"candidate_id": "c", "catalog_ids": ["p"], "vintage_year": 2022, "issues": []}
    x = sheet("ABV: 13.5%")
    assert review_route(t, x, discovery=d)["route"] == "reader"
    for peers in (["p", "q"], ["q"], []):
        assert (
            "competing_identity"
            in review_route(t, x, discovery=dict(d, catalog_ids=peers))["checks"]
        )
    with pytest.raises(ValueError):
        review_route(t, x, discovery=dict(d, candidate_id="wrong"))


def test_explicit_time_in_wood_and_post_fermentation_limits():
    for content, months in [
        (
            "After fermentation, the wine spent 10 months in French oak barriques on the lees to add texture.",
            10,
        ),
        (
            "The wine was drained and then kept for 13 months in French oak barrels, 15% of them new.",
            13,
        ),
    ]:
        x = wine_detail("<h2>Winemaking</h2><p>" + content + "</p>")
        assert x["maturation"]["months_min"] == months
        assert x["maturation"]["oak"] and x["maturation"]["barrel"]
    for content in [
        "25% of the wine spent 10 months in French oak barrels.",
        "The wine spent 10 months in French oak barrels fermenting.",
        "The wine spent 10 months in French oak barrels, 150% new.",
    ]:
        assert "maturation" not in sheet(content)
    r = sheet(
        "85% of the wine was aged for 11 months in used French oak barrels, 15% of them new."
    )
    assert "vessel_conflict" in r["flags"] and "maturation" not in r


def test_mixed_notes_only_flag_a_different_document_in_the_named_section():
    from tools.catalog.technical_sheet import cross_sheet_checks

    notes = {
        1: "Nose of lemon.",
        2: "The finish is white pepper.",
        3: "Mandarin on the palate.",
    }
    docs = {i: sheet("Tasting Notes\n" + text) for i, text in notes.items()}
    proposals = {
        1: [
            {"section": "finish", "expression": "길고 흰 후추 뉘앙스"},
            {"section": "aroma", "expression": "흰 후추"},
            {"section": None, "expression": "백후추"},
        ],
        2: [],
        3: [],
    }
    assert cross_sheet_checks(docs, proposals, notes) == [
        {
            "case": 1,
            "section": "finish",
            "expression": "길고 흰 후추 뉘앙스",
            "compare": [2],
        }
    ]
    assert not cross_sheet_checks(
        docs, proposals, dict(notes) | {1: "A hint of white pepper."}
    )
    assert not cross_sheet_checks({**docs, 1: docs[2]}, proposals, notes)
    with pytest.raises(ValueError):
        cross_sheet_checks({}, proposals, notes)


@pytest.mark.parametrize("label", ["Teneur en alcool", "Alcohol content"])
def test_bottling_strength_in_technical_information(label):
    result = sheet(f"Merlot 90%\n{label} : 13,5 % vol.\npH : 3,8")
    assert result["abv_percent"] == 13.5
    result = sheet(f"{label} : 12.71 % vol.")
    assert result["abv_percent"] == 12.71 and "abv_conflict" in result["flags"]
    assert "abv_percent" not in sheet(f"{label} : 12–13 % vol.")
    assert "abv_percent" not in sheet(f"{label} : 12 % vol.\nABV: 13.5%")
    assert "abv_percent" not in sheet(f"{label} potentiel : 12.5 % vol.")


def test_hide_catalog_strength_and_check_the_reported_position():
    from tools.catalog.technical_sheet import strength_packet, strength_positions

    sections = [
        "14% new oak. 13.5% Merlot. Fermented at 20°C.",
        "Harvest 2021. Alcohol: 14,0% vol.",
        "<tr><td>ALCOHOL</td><td>14.0%</td></tr>",
        "Título alcoométrico a 20ºC 13,5",
    ]
    packet = strength_packet(8, sections)
    assert packet == {"case": 8, "sections": dict(enumerate(sections, 1))}
    assert strength_positions(sections, 14) == [2, 3]
    assert strength_positions(sections, "13,50") == [4]
    assert strength_positions(sections, 20) == []
    assert strength_positions(sections, None) == []
    assert (
        strength_positions(["Alcohol 14%–15%", "Target ABV 14%", "ABV 14.5%"], 14) == []
    )
    with pytest.raises(ValueError):
        strength_packet(1, [""])
    with pytest.raises(ValueError):
        strength_positions(sections, 0)
