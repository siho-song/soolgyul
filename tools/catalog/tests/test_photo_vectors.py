"""The catalog photo tool: which rows change, how a photo is cut, and the model's name on both sides."""

from __future__ import annotations

import re
from pathlib import Path

import pytest

from tools.catalog import photo_vectors

ROOT = Path(__file__).resolve().parents[3]


def test_a_drink_is_read_when_it_has_no_row_of_its_photo_by_the_model() -> None:
    photos = {"kept": "wine/kept.webp", "new": "wine/new.webp", "changed": "wine/changed-2.webp", "other": "wine/other.webp"}
    kept = {
        "kept": ("wine/kept.webp", photo_vectors.MODEL_KEY),
        "changed": ("wine/changed-1.webp", photo_vectors.MODEL_KEY),
        "other": ("wine/other.webp", "another-model"),
        "gone": ("wine/gone.webp", photo_vectors.MODEL_KEY),
    }
    to_read, to_remove = photo_vectors.rows_to_change(photos, kept)
    assert to_read == {"new": "wine/new.webp", "changed": "wine/changed-2.webp", "other": "wine/other.webp"}
    assert to_remove == ["gone"]


def test_the_model_is_named_as_the_server_names_it() -> None:
    server = (ROOT / "supabase/functions/_shared/label_find/photo_alike.ts").read_text()
    named = re.search(r'CATALOG_PHOTO_MODEL = "([^"]+)"', server)
    assert named and named.group(1) == photo_vectors.MODEL_KEY


def test_a_vector_is_written_as_the_database_reads_one() -> None:
    assert photo_vectors.vector_text([0.5, -0.25, 0]) == "[0.50000,-0.25000,0.00000]"


def test_a_photo_is_cut_to_the_bottle_on_its_plain_ground() -> None:
    pytest.importorskip("numpy")
    from PIL import Image

    photo = Image.new("RGB", (200, 400), (255, 255, 255))
    photo.paste((120, 30, 40), (60, 50, 140, 380))
    assert photo_vectors.tight(photo).size == (80, 330)

    # A cut-out on a clear ground is put on white first.
    clear = Image.new("RGBA", (200, 400), (0, 0, 0, 0))
    clear.paste((120, 30, 40, 255), (60, 50, 140, 380))
    assert photo_vectors.tight(clear).size == (80, 330)

    # A speck is no bottle: the photo is taken whole.
    speck = Image.new("RGB", (200, 400), (255, 255, 255))
    speck.paste((0, 0, 0), (100, 200, 104, 204))
    assert photo_vectors.tight(speck).size == (200, 400)

    square = photo_vectors.model_input(photo)
    assert square.shape == (3, 224, 224)
    assert square.min() >= -1 and square.max() <= 1
