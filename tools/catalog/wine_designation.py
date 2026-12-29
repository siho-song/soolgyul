"""Screen label evidence for reviewed wine designation requirements.

A dictionary style or a region is never evidence that the wine qualifies.
Use a producer label or a named importer registration tied to the original
product. Check the effective regulations and the release before accepting a lead.
"""

import hashlib
import json
import re
from functools import cache
from pathlib import Path

from tools.catalog.discovery import PACK, YEAR
from tools.catalog.support import canonical_json, stable_database_uuid
from tools.label_bench.match.fold import fold

# Specific designation boundaries may be narrower than the dictionary profile.
# Pin the single reviewed process so new dictionary defaults cannot leak in.
_BOTTLE = "bottle_secondary_fermentation"
RULES = {
    "Champagne": ("fr_champagne", "champagne_sparkling", _BOTTLE),
    "Cava": ("es_cava", "cava_sparkling", _BOTTLE),
    "Franciacorta": ("it_franciacorta", "franciacorta_sparkling", _BOTTLE),
    "Crémant d'Alsace": ("fr_cremant_d_alsace", "cremant_alsace_sparkling", _BOTTLE),
    "Crémant de Bourgogne": ("fr_cremant_de_bourgogne", "burgundy_sparkling", _BOTTLE),
    "Crémant du Jura": ("fr_cremant_du_jura", "cremant_jura_sparkling", _BOTTLE),
    "Crémant de Loire": ("fr_cremant_de_loire", "cremant_loire_sparkling", _BOTTLE),
    "Crémant de Limoux": ("fr_cremant_de_limoux", "cremant_limoux_sparkling", _BOTTLE),
    "Barolo": ("it_barolo", "barolo_red", "wooden_cask"),
    "Barbaresco": ("it_barbaresco", "barbaresco_red", "wooden_cask"),
    "Amarone della Valpolicella": (
        "it_amarone_della_valpolicella",
        "amarone_red",
        "appassimento",
    ),
    "Valpolicella Ripasso": (
        "it_valpolicella_ripasso",
        "valpolicella_ripasso_red",
        "ripasso",
    ),
    "Porto": ("pt_douro", "douro_port_fortified", "spirit_fortification"),
}
_OTHER = re.compile(
    r"\b(?:coteaux champenois|rose des riceys|ratafia|corpinnat|classic penedes|ancestral[e]?|chinato|dolcetto|prosecco|frizzante)\b"
)
# fmt: off
_VARIANT = frozenset({
    "rose", "rosato", "rosado", "extra", "nature", "demi", "sec",
    "brut", "reserva", "riserva", "reserve", "superiore", "classico", "millesime",
    "vintage", "branco", "bianco", "gran", "grand", "premier", "cru",
    "dosage", "saten", "special", "tawny", "ruby", "colheita", "noirs",
    "blancs", "unfiltered", "filtrado", "collection", "prestige", "premium", "zero",
})
_COMPANY = frozenset({
    "champagne", "cava", "barolo", "barbaresco", "estate", "brut", "chateau",
    "port", "porto", "wines", "cantina", "casa", "des", "vignobles",
    "domaine", "azienda", "agricola", "coop", "vigne", "societa", "vigneti",
    "dei", "del", "della", "dos", "adega", "maison", "fils",
    "fratelli", "company", "bodegas", "wine", "srl", "sas", "quinta",
    "cuvee", "tenuta", "castello",
})
_ARTICLES = frozenset({
    "azienda", "agricola", "di", "castello", "domaine", "tenuta", "cantina",
    "la", "le", "de", "du", "del", "da", "los",
    "les", "et", "des", "della", "il", "el", "agr",
    "az",
})
# fmt: on


def _places(nodes, ancestors=()):
    for place in nodes:
        path = (*ancestors, place["key"])
        yield place["key"], path
        yield from _places(place.get("places", ()), path)


@cache
def _dictionary():
    wine = json.loads(
        (
            Path(__file__).resolve().parents[2] / "catalog/dictionary/wine.json"
        ).read_text()
    )
    profiles = {s["key"]: (k["key"], s) for k in wine["kinds"] for s in k["styles"]}
    return dict(_places(wine["places"])), profiles


def process_lead(product, designation):
    """Only for a directly read designation on an identified undated wine."""
    if not isinstance(designation, str) or designation not in RULES:
        return None
    place, profile, process = RULES[designation]
    paths, profiles = _dictionary()
    kind, style = profiles[profile]
    path = paths.get(product["region"], ())
    title = product["name"] + " " + (product.get("ko") or "")
    if (
        product["category"] != "wine"
        or product["scope"] != "published"
        or product["parent"] is not None
        or product["year"] is not None
        or not product["producer"]
        or not product["abv"]
        or product["process"]
        or not path
        or path[0] != (product["country"] or "").lower()
        or place not in path
        or "fr_coteaux_champenois" in path
        or product["style"] not in [kind, *style.get("also_of_kinds", ())]
        or process not in style.get("making_by_rule", ())
        or YEAR.search(title)
        or PACK.search(title)
        or _OTHER.search(fold(title))
    ):
        return None
    if designation == "Porto" and product["style"] != "port_wine":
        return None
    if process == "wooden_cask" and set(product["grapes"] or []) != {"nebbiolo"}:
        return None
    return process


def label_signals(product, designation, lines, *, visual=""):
    """Flag mismatches before review. Keep OCR lines in their original order."""
    if not isinstance(designation, str) or designation not in RULES:
        return {"designation"}
    target = fold(designation)
    maker = fold(product["producer"])
    observed = fold(visual)
    parts = [fold(line) for line in lines]
    # Never infer a designation from isolated words anywhere in the OCR.
    standalone = any(
        " ".join(parts[i : i + n]) == target
        for i in range(len(parts))
        for n in (1, 2, 3)
    )
    stripped = (
        (" " + observed + " ").replace(" " + maker + " ", " ")
        if target in maker
        else " " + observed + " "
    )
    if maker == target or (not standalone and " " + target + " " not in stripped):
        return {"designation"}
    name = fold(product["name"])
    seen = " ".join([observed, *parts])
    source = set(seen.split())
    title = set(name.split())
    signals = set()
    markers = set(maker.split()) - set(target.split()) - _COMPANY
    if not any(len(word) >= 3 for word in markers & source):
        signals.add("producer")
    if title - source - _ARTICLES:
        signals.add("title")
    if _OTHER.search(seen):
        signals.add("other")
    if (source - title) & _VARIANT or any(
        release not in name for release in re.findall(r"\bcollection \d{2,4}\b", seen)
    ):
        signals.add("variant")
    grapes = set(product["grapes"] or [])
    if (
        ("blanc de noir" in name or "blanc de noir" in seen)
        and grapes & {"pinot_blanc", "chardonnay", "pinot_bianco"}
    ) or (
        ("blanc de blanc" in name or "blanc de blanc" in seen)
        and grapes & {"pinot_noir", "pinot_meunier", "pinot_nero", "meunier"}
    ):
        signals.add("grape_colour")
    if any(
        re.search(
            r"(?<![\d.,])(?:\d{1,2}(?:[,.]\d+)?\s*%|1[1-9][.,]\d+\s*(?:v\w*\b|[lm]\b)|1[1-9]\d\s*%)",
            s,
            re.IGNORECASE,
        )
        for s in [visual, *lines]
    ):
        signals.add("strength_note")
    return signals


def label_basis(product, photo, *, reader):
    """Identify a label screen only. New sources and other fields remain eligible."""
    if not photo or not reader:
        raise ValueError("A photo and reader version are required")
    identity = {
        k: product[k]
        for k in (
            "id",
            "category",
            "name",
            "ko",
            "producer",
            "country",
            "scope",
            "parent",
            "year",
            "abv",
            "region",
            "style",
            "grapes",
            "process",
        )
    }
    identity.update(reader=reader, photo=hashlib.sha256(photo).hexdigest())
    return stable_database_uuid("wine_label_screen", canonical_json(identity))


def prior_label_screen(previous, product, photo, *, reader):
    """Return a matching screen for this one image, never an approval."""
    if not previous or previous["id"] != product["id"] or not photo:
        return None
    if previous["basis"] == label_basis(product, photo, reader=reader):
        return previous
    return None
