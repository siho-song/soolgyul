import pytest

from tools.catalog.wine_archive import Reference, check_release, references

PAGE = "https://maker.example/it/vino/rosa/"


def test_lang_and_attached_sheets_are_scoped_and_deduplicated():
    doc = """
    <link rel="alternate" href="/en/rose/" hreflang="en">
    <link href="/en/rose/#top" hreflang="x-default" rel="alternate">
    <link rel="alternate" hreflang="it" href="/it/vino/rosa/">
    <link rel="alternate" href="/rss">
    <link rel="alternate" hreflang="de" href="//other.example/rose/">
    <a href="/static/file.pdf"><span>Scheda tecnica</span></a>
    <a href="/history.pdf">Download brochure</a>
    <a href="/other.pdf">Policy</a>
    <a href="/label.pdf" download>scarica</a>
    <a href="?gen_pdf=1">Download Datasheet</a>
    <a href="/other/?gen_pdf=1">Technical sheet</a>
    <a href="/vintage.pdf#page=1">2019</a>
    """
    assert set(references(PAGE, doc)) == {
        Reference("https://maker.example/en/rose/", "language"),
        Reference("https://maker.example/static/file.pdf", "sheet"),
        Reference("https://maker.example/label.pdf", "sheet"),
        Reference(PAGE + "?gen_pdf=1", "sheet"),
        Reference("https://maker.example/vintage.pdf", "sheet", 2019),
    }


def test_year_must_come_from_a_product_selector_or_labelled_pdf():
    doc = """
    <a href="?wineyear=2019">2019</a><a href="?wineyear=2019#top">2019</a>
    <a href="/news/award">2019</a>
    <a href="/another/?wineyear=2019">2019</a>
    <a href="?wineyear=2018">2019</a>
    <a href="?wineyear=2020&amp;wineyear=2019">2020</a>
    <a href="/master.pdf">2020</a><a href="/master.pdf">2021</a>
    <a href="https://maker.example@other.example/file.pdf">2018</a>
    <a href="http://maker.example/other.pdf">Technical sheet</a>
    <script>document.write('<a href="/test.pdf">2019</a>');</script>
    """
    assert references(PAGE, doc) == [
        Reference(PAGE + "?wineyear=2019", "vintage", 2019)
    ]


def test_foreign_base_cannot_rewrite_a_relative_reference():
    assert not references(
        PAGE, '<base href="https://other.test/"><a href="./file.pdf">2019</a>'
    )
    with pytest.raises(ValueError):
        references("http://maker.example/", "")


def test_request_year_and_release_title_are_checked_independently():
    ref = Reference(PAGE + "?wineyear=2008", "vintage", 2008)
    name = "Vigna Chianti Classico DOCG Riserva"

    def route(title, year=2008):
        return check_release(ref, expected=name, heading=title, selected_year=year)

    assert route(name + " 2008") == "release"
    assert route("Vigna Chianti Classico DOCG Gran Selezione 2008") == "label_review"
    assert route("Vigna Chianti Classico DOC Riserva 2008") == "label_review"
    assert route(name + " 2008", 2009) == "year_review"
    assert route(name + " 2009") == "year_review"
    assert route(name + " 2008 2009") == "year_review"
    assert route(name) == "year_review"
    with pytest.raises(ValueError):
        check_release(
            Reference(PAGE, "sheet"), expected=name, heading=name, selected_year=None
        )


def test_pdf_query_keeps_its_release_and_fragments_cannot_hide_conflicting_labels():
    doc = """
    <a href="?wineyear=2015&amp;gen_pdf=1">Scheda tecnica</a>
    <a href="/master.pdf#1">2015</a>
    <a href="https://maker.example/master.pdf#2">2013</a>
    <a href="https://[broken">Download</a>
    <a href="?wineyear=2016&amp;wineyear=2017&amp;gen_pdf=1">Technical sheet</a>
    """
    (ref,) = references(PAGE, doc)
    assert ref == Reference(PAGE + "?wineyear=2015&gen_pdf=1", "sheet", 2015)
    assert (
        check_release(
            ref,
            expected="Rosso IGT",
            heading="Rosso IGT 2015",
            selected_year=2015,
            harvest_year=2013,
        )
        == "year_review"
    )
