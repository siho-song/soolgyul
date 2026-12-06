"""The phone's picture model: SigLIP 2 base (patch 16, 224 px), its image half alone, as the Core ML
folder the iPhone app carries in ios/Runner/PhotoModel/ (93 MB) and ios/Runner/PhotoVector.swift runs.

The weights are timm's vit_base_patch16_siglip_224.v2_webli, the same model photo_vectors.py reads
the catalog's photos with. They are stored as 16-bit numbers and then as tables of 256 values a
layer (8 bits a weight, found by k-means): on the test photos the search found the same bottles as
with the full-size file. Tables of 64 values lost some, and tables of 16 nearly all. The tables come
out a little different on every run, so the folder in the app is kept and not made for each build.

  picture_model_coreml.py <out folder>     makes <out folder>/siglip2-base-patch16-224.mlmodelc

Needs torch, timm, coremltools and Xcode's coremlcompiler; a few minutes on a laptop.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

# The model's name, as photo_vectors.py (MODEL_KEY) and the server name it.
NAME = "siglip2-base-patch16-224"
WEIGHTS = "vit_base_patch16_siglip_224.v2_webli"
SIDE = 224


def main(out: Path) -> None:
    import coremltools as ct
    import coremltools.optimize.coreml as cto
    import timm
    import torch

    # The fused attention operator does not convert.
    timm.layers.set_fused_attn(False)
    model = timm.create_model(WEIGHTS, pretrained=True, num_classes=0).eval()
    example = torch.rand(1, 3, SIDE, SIDE) * 2 - 1
    whole = ct.convert(
        torch.jit.trace(model, example, strict=False),
        inputs=[ct.TensorType(name="pixels", shape=example.shape)],
        convert_to="mlprogram",
        compute_precision=ct.precision.FLOAT16,
        minimum_deployment_target=ct.target.iOS16,
    )
    small = cto.palettize_weights(
        whole,
        cto.OptimizationConfig(global_config=cto.OpPalettizerConfig(mode="kmeans", nbits=8)),
    )
    with tempfile.TemporaryDirectory() as work:
        package = Path(work) / f"{NAME}.mlpackage"
        small.save(str(package))
        subprocess.run(["xcrun", "coremlcompiler", "compile", str(package), work], check=True)
        folder = out / f"{NAME}.mlmodelc"
        shutil.rmtree(folder, ignore_errors=True)
        shutil.copytree(Path(work) / f"{NAME}.mlmodelc", folder)
    size = sum(file.stat().st_size for file in folder.rglob("*") if file.is_file())
    print(f"{folder}: {size / 1e6:.1f} MB")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(Path(sys.argv[1]))
