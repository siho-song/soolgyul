"""The phone's picture model for Android: the iPhone app's model (picture_model_coreml.py) as one ONNX
file with the same weights, which android/app/src/main/kotlin/com/fitkle/soolgyul/PictureModel.kt runs
with ONNX Runtime (93 MB, android/app/src/main/assets/photo_model/).

The iPhone's file keeps each large layer as a table of 256 values and one byte a weight. This reads
those tables and bytes out of the compiled Core ML folder and writes them into the ONNX file as they
are, so the two phones compute with the same weights and the Android file is no larger. The small
layers (biases, norms) are timm's own numbers, which the iPhone's file holds rounded to 16 bits.

  picture_model_onnx.py <siglip2-base-patch16-224.mlmodelc> <out folder>
      makes <out folder>/siglip2-base-patch16-224.onnx

Needs torch, timm, onnx and onnxruntime.
"""

from __future__ import annotations

import re
import struct
import sys
import tempfile
from pathlib import Path

import numpy as np

NAME = "siglip2-base-patch16-224"
WEIGHTS = "vit_base_patch16_siglip_224.v2_webli"
SIDE = 224

_TABLE = re.compile(
    r"> (\w+)_to_fp16_palettized = constexpr_lut_to_dense\(\)\[indices = tensor<uint8, \[\d+\]>"
    r"\(BLOBFILE\(path = [^)]*\), offset = tensor<uint64, \[\]>\((\d+)\)\)\), lut = tensor<fp16, \[256\]>"
    r"\(BLOBFILE\(path = [^)]*\), offset = tensor<uint64, \[\]>\((\d+)\)\)\).*?"
    r"shape = tensor<uint32, \[\d+\]>\(\[([\d, ]+)\]\)"
)


def _blob(weights: bytes, at: int, kind: type) -> np.ndarray:
    """The numbers Core ML's weight file keeps at [at]: a 64-byte heading, then the numbers."""
    mark, _, size, start = struct.unpack_from("<IIQQ", weights, at)
    if mark != 0xDEADBEEF:
        raise ValueError(f"no weights begin at byte {at}")
    return np.frombuffer(weights, dtype=kind, count=size // np.dtype(kind).itemsize, offset=start)


def weight_tables(compiled: Path) -> dict[str, tuple[np.ndarray, np.ndarray]]:
    """Each large layer of the Core ML folder [compiled] by its Core ML name (timm's with underscores):
    its 256 values and, in the layer's shape, which of them every weight is."""
    weights = (compiled / "weights" / "weight.bin").read_bytes()
    tables = {}
    for name, indices_at, table_at, shape in _TABLE.findall((compiled / "model.mil").read_text()):
        table = _blob(weights, int(table_at), np.float16).astype(np.float32)
        which = _blob(weights, int(indices_at), np.uint8).reshape([int(side) for side in shape.split(",")])
        tables[name] = (table, which)
    return tables


def main(compiled: Path, out: Path) -> None:
    import onnx
    import onnxruntime
    import timm
    import torch
    from onnx import TensorProto, helper, numpy_helper

    tables = weight_tables(compiled)
    timm.layers.set_fused_attn(False)
    model = timm.create_model(WEIGHTS, pretrained=True, num_classes=0).eval()
    state = model.state_dict()
    for key in state:
        name = key.replace(".", "_")
        if name in tables:
            table, which = tables[name]
            state[key] = torch.from_numpy(table[which]).reshape(state[key].shape)
    left = set(tables) - {key.replace(".", "_") for key in state}
    if left:
        raise ValueError(f"layers of the Core ML file that the model lacks: {sorted(left)}")
    model.load_state_dict(state)

    example = torch.rand(1, 3, SIDE, SIDE) * 2 - 1
    with tempfile.TemporaryDirectory() as work:
        whole = Path(work) / "whole.onnx"
        torch.onnx.export(
            model, example, str(whole), input_names=["pixels"], output_names=["vector"], opset_version=17,
            dynamo=False,
        )
        graph = onnx.load(str(whole)).graph

    # Every layer written out in full is put back as its table and bytes; the runtime looks the
    # weights up once, when it opens the file.
    by_shape: dict[tuple[int, ...], list[str]] = {}
    for name, (_, which) in tables.items():
        by_shape.setdefault(which.shape, []).append(name)
    packed = set()
    for full in list(graph.initializer):
        if full.data_type != TensorProto.FLOAT or np.prod(full.dims) < 2048:
            continue
        values = numpy_helper.to_array(full)
        for turned in (False, True):
            shape = tuple(values.shape[::-1]) if turned else tuple(values.shape)
            for name in by_shape.get(shape, []):
                table, which = tables[name]
                kept = which.T if turned else which
                if name in packed or not np.array_equal(table[kept], values):
                    continue
                packed.add(name)
                graph.initializer.remove(full)
                graph.initializer.append(numpy_helper.from_array(table, f"{full.name}_table"))
                graph.initializer.append(numpy_helper.from_array(np.ascontiguousarray(kept), f"{full.name}_which"))
                graph.node.insert(0, helper.make_node("Gather", [f"{full.name}_table", f"{full.name}_at"], [full.name]))
                graph.node.insert(
                    0, helper.make_node("Cast", [f"{full.name}_which"], [f"{full.name}_at"], to=TensorProto.INT32)
                )
                break
            else:
                continue
            break
    if packed != set(tables):
        raise ValueError(f"layers not found in the ONNX file: {sorted(set(tables) - packed)}")

    made = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 17)], ir_version=8)
    onnx.checker.check_model(made)
    file = out / f"{NAME}.onnx"
    out.mkdir(parents=True, exist_ok=True)
    onnx.save(made, str(file))

    session = onnxruntime.InferenceSession(str(file), providers=["CPUExecutionProvider"])
    answer = session.run(None, {"pixels": example.numpy()})[0][0]
    with torch.no_grad():
        expected = model(example)[0].numpy()
    alike = float(answer @ expected / np.linalg.norm(answer) / np.linalg.norm(expected))
    print(f"{file}: {file.stat().st_size / 1e6:.1f} MB, {len(packed)} layers as tables, likeness to the model {alike:.6f}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(Path(sys.argv[1]), Path(sys.argv[2]))
