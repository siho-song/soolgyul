from tools.catalog.vintage_table import (
    has_malolactic_step,
    index_vintages,
    share_conflicts,
    wine_figures,
)


def test_index_keeps_wines_separate_and_removes_collisions():
    valid = ("Estate Blanc", "2021", "Estate Blanc", 2021, 11)
    red = ("Estate", "2021", "Estate", 2021, 12)
    other = ("Estate", "2022", "Estate", "2023", 13)
    mislabeled = ("Estate II", "2021", "Estate", 2021, 14)
    data, bad = index_vintages([red, valid, other, red, mislabeled, red])
    assert list(data.values()) == [11]
    assert len(bad) == 3


def test_numeric_cells_are_not_interchangeable():
    assert wine_figures("Alcohol\n13, 5°", "New barrels\n40.4 %") == {
        "abv": 13.5,
        "new_pct": 40.4,
    }
    assert wine_figures("pH: 3; Alcohol: 13,14% vol.", "18 months (75% new wood)") == {
        "abv": 13.14,
        "new_pct": 75,
    }
    assert wine_figures("Analysis\n13 % vol.", "80% in new barrels, 20% used") == {
        "abv": 13,
        "new_pct": 80,
    }
    assert (
        wine_figures("Merlot 14%\nFermentation 22°C", "10% of wine in small barrels")
        == {}
    )


def test_no_estimates_ranges_or_ambiguous_cells():
    assert wine_figures("Alcohol 15% (estimated)", "50–70% new oak") == {}
    assert wine_figures("Alcohol: 13°\nAlcohol: 14°", "40% new oak\n60% new oak") == {}
    assert wine_figures("Alc. : 14-15 % vol.", "up to 30% new oak") == {}
    assert wine_figures("Alcohol: 101%", "50 to 65% new wood") == {}
    assert wine_figures("Potential alcohol: 14%", "60% new oak (estimated)") == {}
    assert wine_figures("Target alcohol: 13%", "approximately 35% new wood") == {}


def test_same_totals_do_not_hide_swapped_grapes():
    a = {"merlot": 56, "cabernet_franc": "6,5%", "cabernet_sauvignon": "37.5"}
    b = {"cabernet_sauvignon": 6.5, "merlot": "56,0", "cabernet_franc": 37.5}
    assert share_conflicts(a, b) == ["cabernet_franc", "cabernet_sauvignon"]
    assert share_conflicts(a, {"cabernet_franc": 6.5, "merlot": 56.0}) == []


def test_planned_fermentation_is_not_an_observed_step():
    assert not has_malolactic_step(
        "with the intention of putting it through the malolactic fermentation"
    )
    assert not has_malolactic_step(
        "in order to go through a complete malolactic fermentation"
    )
    assert not has_malolactic_step("no malolactic fermentation took place")
    assert not has_malolactic_step("only partial malolactic fermentation took place")
    assert has_malolactic_step(
        "After malolactic\nfermentation, the wine was transferred to oak."
    )
    assert has_malolactic_step("Malolactic fermentation began in barriques.")
    assert has_malolactic_step(
        "fermentazione malolattica, che è decorsa in maniera spontanea"
    )
