"""Check Saryu LoRA tensors and numerically test each low-rank update."""
import argparse
import json
import re
import struct
from pathlib import Path
import numpy as np

def main():
    p = argparse.ArgumentParser()
    p.add_argument("weights", type=Path)
    args = p.parse_args()
    with args.weights.open("rb") as f:
        size = struct.unpack("<Q", f.read(8))[0]
        header = json.loads(f.read(size))
    tensors = {k: v for k, v in header.items() if k != "__metadata__"}
    groups = {}
    for name, meta in tensors.items():
        m = re.fullmatch(r"(.+)\.lora_([AB])\.weight", name)
        assert m and meta["dtype"] == "F32", name
        groups.setdefault(m[1], {})[m[2]] = meta
    assert len(groups) == 252, len(groups)
    rng = np.random.default_rng(42)
    maximum = 0.0
    for name, pair in groups.items():
        assert set(pair) == {"A", "B"}, name
        mats = []
        for key in ("A", "B"):
            meta = pair[key]
            start, end = meta["data_offsets"]
            shape = meta["shape"]
            assert end-start == int(np.prod(shape))*4
            a = np.memmap(args.weights, dtype="<f4", mode="r", offset=8+size+start, shape=tuple(shape))
            assert np.isfinite(a).all(), name
            mats.append(a)
        a, b = mats
        assert a.shape[0] == b.shape[1] == 16, name
        x = rng.standard_normal(a.shape[1])
        hidden = np.einsum("ij,j->i", a, x, optimize=False)
        delta = np.einsum("ij,j->i", b, hidden, optimize=False)
        assert np.isfinite(delta).all(), name
        norm = float(np.linalg.norm(delta))
        maximum = max(maximum, norm)
        assert norm > 0, name
    print(json.dumps({"tensor_pairs": len(groups), "rank": 16, "all_finite": True,
                      "all_updates_nonzero": True, "max_test_update_norm": maximum}, indent=2))

if __name__ == "__main__":
    main()
