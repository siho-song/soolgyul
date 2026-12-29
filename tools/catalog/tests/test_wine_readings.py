import pytest

from tools.catalog.wine_readings import (
    check_readings,
    read_answers,
    repair_readings,
    retry_packets,
)


def test_repair_one_field_and_preserve_other_answers():
    tasks = [
        [12, "APF", "X", "Nose: pear. Palate: lime. Long finish."],
        [7, "M", "Y", "Aged for 18 months in French oak."],
    ]
    valid = [["pear", "배"]]
    first = [[12, {"A": valid, "M": [], "F": [], "P": [["peach", "복숭아"]]}]]
    errors = check_readings(tasks, first)
    assert errors == {
        (12, "P"): ["absent"],
        (12, "M"): ["extra"],
        (7, "M"): ["missing"],
    }
    assert retry_packets(tasks, errors) == [[12, "P", *tasks[0][2:]], tasks[1]]
    fixes = [
        [
            7,
            {
                "M": [
                    ["Aged for 18 months in French oak", "프렌치 오크에서 18개월 숙성"]
                ]
            },
        ],
        [12, {"P": [["lime", "라임"]]}],
    ]
    result = repair_readings(tasks, first, fixes)
    assert result == [[12, {"A": valid, "P": [["lime", "라임"]], "F": []}], fixes[0]]
    assert not check_readings(tasks, result)
    assert "M" in first[0][1]
    for bad in (
        fixes[:1],
        [*fixes[:1], [12, {"A": [], "P": []}]],
        [*fixes, [7, {}]],
        [[7, {"M": []}], [12, {"P": [["pear juice", "배즙"]]}]],
    ):
        with pytest.raises(ValueError):
            repair_readings(tasks, first, bad)


@pytest.mark.parametrize("label", ["The palate", "AROMA & PALATE", "입안:", "Finish"])
def test_section_heading_alone_cannot_support_a_descriptor(label):
    packet = [[9, "P", "Wine", label + "\nOn the palate, fresh lime."]]
    errors = check_readings(packet, [[9, {"P": [[label, "과실감"]]}]])
    assert errors == {(9, "P"): ["heading_only"]}
    assert not check_readings(packet, [[9, {"P": [["fresh lime", "신선한 라임"]]}]])


def test_missing_does_not_equal_blank_and_extras_do_not_trigger_new_calls():
    task = [[5, "A", "Y", "Nose: flowers."]]
    assert check_readings(task, []) == {(5, "A"): ["missing"]}
    assert repair_readings(task, [[5, {"A": [], "F": []}]], []) == [[5, {"A": []}]]
    for invalid in ([[5, {}], [5, {}]], [[True, {}]], [[6, {}]]):
        with pytest.raises(ValueError):
            check_readings(task, invalid)
    with pytest.raises(TypeError):
        check_readings(task, [[5, []]])
    with pytest.raises(ValueError):
        check_readings(task * 2, [])
    with pytest.raises(ValueError):
        check_readings([[1, "AA", "Y", "nose"]], [])


def test_collect_all_errors_and_keep_source_text_private():
    packet = [[1, "APFM", "Y", "Fresh red fruit. " + "a" * 90]]
    bad = [
        [
            1,
            {
                "A": [["Fresh RED  fruit", "신선한 붉은 과일"]],
                "P": [["a" * 26, "길이"]],
                "F": [["x", "길이"], ["fresh", " "], None],
                "M": [["a" * 90, "공정"]],
            },
        ]
    ]
    assert check_readings(packet, bad) == {
        (1, "P"): ["span_length"],
        (1, "F"): ["absent", "format", "span_length"],
    }
    assert check_readings(
        packet, [[1, {"A": None, "P": [], "F": [], "M": [["a" * 91, "공정"]]}]]
    ) == {(1, "A"): ["format"], (1, "M"): ["absent", "span_length"]}


def test_read_answers_reports_all_malformed_rows_without_quotes():
    valid = '[1, {"A": []}]'
    assert read_answers([valid]) == [[1, {"A": []}]]
    with pytest.raises(ValueError) as exc:
        read_answers(
            [valid, '[2,{"P":[],"P":[]}]', valid, '[4,{"A":["private text"]]', ""]
        )
    assert str(exc.value) == "Invalid JSON or duplicate fields on lines [2, 4, 5]"
