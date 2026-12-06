"""The catalog's photos as the picture model reads them, kept in catalog_photo_vectors for the label
camera's picture search (supabase/functions/_shared/label_find/photo_alike.ts).

A drink needs a row when it is published with a published photo and has no row of that photo by the
current model; a row goes when its drink has no such photo any more. The numbers come from SigLIP 2
base (patch 16, 224 px), its image half alone, as the file `onnx/vision_model.onnx` of
huggingface.co/onnx-community/siglip2-base-patch16-224-ONNX; the phone runs the same model, shrunk.
A photo is put on white, cut to the bottle and squashed to the model's square, as it was when the
model was chosen: a change to that needs every row read again.

  photo_vectors.py plan                       what would be written and removed; reads only
  photo_vectors.py read <model.onnx> <out.npz> [--known <vectors.npy> <ids.json>]
                                              the numbers of the photos that need a row; a photo
                                              already read elsewhere (--known, by drink id) is not
                                              read again
  photo_vectors.py write <out.npz>            writes the rows and removes the ones to go: a remote write

SUPABASE_URL and SUPABASE_SECRET_KEY (the service role's key) say which project. `read` needs
numpy, pillow and onnxruntime.
"""

from __future__ import annotations

import io
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

# The picture model's name, as the label find's server code names it (CATALOG_PHOTO_MODEL).
MODEL_KEY = "siglip2-base-patch16-224"
NUMBERS = 768
SIDE = 224
BUCKET = "alcohol-product-images"
PAGE = 1000


def rows_to_change(
    photos: dict[str, str], kept: dict[str, tuple[str, str]], model_key: str = MODEL_KEY
) -> tuple[dict[str, str], list[str]]:
    """The photos to read (drink id -> photo path) and the drink ids whose row goes.

    `photos` is every published drink's published photo; `kept` is every row as (photo path, model).
    """
    to_read = {
        drink: path
        for drink, path in photos.items()
        if kept.get(drink) != (path, model_key)
    }
    to_remove = sorted(drink for drink in kept if drink not in photos)
    return to_read, to_remove


def tight(image):
    """The picture on white, cut to what is not background: a catalog photo is a bottle on a plain ground."""
    import numpy as np
    from PIL import Image

    if image.mode in ("RGBA", "LA", "P"):
        image = image.convert("RGBA")
        image = Image.alpha_composite(Image.new("RGBA", image.size, (255, 255, 255, 255)), image)
    image = image.convert("RGB")
    pixels = np.asarray(image).astype(np.int16)
    corners = np.concatenate(
        [
            pixels[:4, :4].reshape(-1, 3),
            pixels[:4, -4:].reshape(-1, 3),
            pixels[-4:, :4].reshape(-1, 3),
            pixels[-4:, -4:].reshape(-1, 3),
        ]
    )
    ground = np.median(corners, axis=0)
    shown = np.abs(pixels - ground).sum(axis=2) > 36
    ys, xs = np.where(shown)
    # Nearly nothing stands out, or what does is a sliver: the photo is taken whole.
    if len(xs) < 0.02 * shown.size:
        return image
    left, right, top, bottom = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    if (right - left) < 0.15 * image.width or (bottom - top) < 0.3 * image.height:
        return image
    return image.crop((int(left), int(top), int(right), int(bottom)))


def model_input(image):
    """The picture as the model takes it: 224 x 224, each colour from -1 to 1, colours first."""
    import numpy as np
    from PIL import Image

    square = image.convert("RGB").resize((SIDE, SIDE), Image.BILINEAR)
    values = np.asarray(square, dtype=np.float32) / 255
    return ((values - 0.5) / 0.5).transpose(2, 0, 1)


def vector_text(vector) -> str:
    """A vector as the database reads one."""
    return "[" + ",".join(f"{float(value):.5f}" for value in vector) + "]"


class Project:
    """One Supabase project, asked through its REST API with the service role's key."""

    def __init__(self, url: str, key: str):
        self.url = url.rstrip("/")
        self.key = key

    @classmethod
    def from_env(cls) -> "Project":
        url, key = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_SECRET_KEY")
        if not url or not key:
            sys.exit("SUPABASE_URL and SUPABASE_SECRET_KEY are not set")
        return cls(url, key)

    def call(self, method: str, path: str, body=None, prefer: str | None = None):
        headers = {
            "apikey": self.key,
            "Authorization": f"Bearer {self.key}",
            "Content-Type": "application/json",
            "User-Agent": "catalog-tool",
        }
        if prefer:
            headers["Prefer"] = prefer
        request = urllib.request.Request(
            f"{self.url}/rest/v1/{path}",
            data=None if body is None else json.dumps(body).encode(),
            method=method,
            headers=headers,
        )
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                text = response.read().decode()
        except urllib.error.HTTPError as error:
            sys.exit(f"{method} {path.split('?')[0]}: {error.code} {error.read().decode()[:300]}")
        return json.loads(text) if text else None

    def every(self, path: str, order: str) -> list[dict]:
        rows: list[dict] = []
        while True:
            page = self.call("GET", f"{path}&order={order}&limit={PAGE}&offset={len(rows)}")
            rows += page
            if len(page) < PAGE:
                return rows

    def published_photos(self) -> dict[str, str]:
        rows = self.every(
            "catalog_media_assets?select=alcohol_item_id,media_path,"
            "item:alcohol_items!inner(publish_status)"
            "&publish_status=eq.published&published_at=not.is.null"
            "&item.publish_status=eq.published",
            "alcohol_item_id",
        )
        return {row["alcohol_item_id"]: row["media_path"] for row in rows}

    def kept_rows(self) -> dict[str, tuple[str, str]]:
        rows = self.every(
            "catalog_photo_vectors?select=alcohol_item_id,media_path,model_key", "alcohol_item_id"
        )
        return {row["alcohol_item_id"]: (row["media_path"], row["model_key"]) for row in rows}

    def photo(self, path: str) -> bytes:
        address = f"{self.url}/storage/v1/object/public/{BUCKET}/{urllib.parse.quote(path)}"
        with urllib.request.urlopen(address, timeout=60) as response:
            return response.read()


def plan(project: Project) -> tuple[dict[str, str], list[str]]:
    photos, kept = project.published_photos(), project.kept_rows()
    to_read, to_remove = rows_to_change(photos, kept)
    print(
        f"published drinks with a photo {len(photos)} | rows kept {len(kept)} | "
        f"to read {len(to_read)} | rows to remove {len(to_remove)}"
    )
    return to_read, to_remove


def read(project: Project, model_path: str, out: str, known: tuple[str, str] | None) -> None:
    import numpy as np
    import onnxruntime
    from PIL import Image

    to_read, _ = plan(project)
    ids, vectors = [], []
    if known:
        saved = np.load(known[0])
        place = {drink: n for n, drink in enumerate(json.load(open(known[1])))}
        for drink in to_read:
            if drink in place:
                ids.append(drink)
                vectors.append(saved[place[drink]])
        print(f"already read elsewhere {len(ids)}")
    left = [drink for drink in to_read if drink not in set(ids)]
    session = onnxruntime.InferenceSession(model_path, providers=["CPUExecutionProvider"])
    name = session.get_inputs()[0].name
    outputs = [output.name for output in session.get_outputs()]
    pooled = outputs.index("pooler_output") if "pooler_output" in outputs else len(outputs) - 1

    def prepared(drink: str):
        try:
            return model_input(tight(Image.open(io.BytesIO(project.photo(to_read[drink])))))
        except Exception as error:  # a photo that cannot be fetched or opened is left for the next run
            print(f"skipped {drink}: {str(error)[:80]}")
            return None

    with ThreadPoolExecutor(8) as pool:
        for start in range(0, len(left), 64):
            part = left[start : start + 64]
            arrays = list(pool.map(prepared, part))
            for drink, array in zip(part, arrays):
                if array is None:
                    continue
                vector = session.run(None, {name: array[None]})[pooled][0]
                ids.append(drink)
                vectors.append(vector / np.linalg.norm(vector))
            print(f"read {min(start + 64, len(left))} of {len(left)}", flush=True)
    np.savez(
        out,
        ids=np.array(ids),
        paths=np.array([to_read[drink] for drink in ids]),
        vectors=np.stack(vectors).astype(np.float16) if vectors else np.zeros((0, NUMBERS), np.float16),
    )
    print(f"saved {len(ids)} to {out}")


def write(project: Project, saved: str) -> None:
    import numpy as np

    to_read, to_remove = plan(project)
    data = np.load(saved)
    rows = [
        {
            "alcohol_item_id": drink,
            "media_path": path,
            "model_key": MODEL_KEY,
            "photo_vector": vector_text(vector),
        }
        # A photo that changed since it was read waits for the next read.
        for drink, path, vector in zip(data["ids"].tolist(), data["paths"].tolist(), data["vectors"])
        if to_read.get(drink) == path
    ]
    for start in range(0, len(rows), 200):
        project.call(
            "POST",
            "catalog_photo_vectors?on_conflict=alcohol_item_id",
            rows[start : start + 200],
            prefer="resolution=merge-duplicates,return=minimal",
        )
        print(f"written {min(start + 200, len(rows))} of {len(rows)}", flush=True)
    for start in range(0, len(to_remove), 100):
        ids = ",".join(to_remove[start : start + 100])
        project.call("DELETE", f"catalog_photo_vectors?alcohol_item_id=in.({ids})")
    print(f"removed {len(to_remove)}")
    plan(project)


def main(arguments: list[str]) -> None:
    if arguments[:1] == ["plan"] and len(arguments) == 1:
        plan(Project.from_env())
    elif arguments[:1] == ["read"] and len(arguments) in (3, 6) and arguments[3:4] in ([], ["--known"]):
        known = (arguments[4], arguments[5]) if len(arguments) == 6 else None
        read(Project.from_env(), arguments[1], arguments[2], known)
    elif arguments[:1] == ["write"] and len(arguments) == 2:
        write(Project.from_env(), arguments[1])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
