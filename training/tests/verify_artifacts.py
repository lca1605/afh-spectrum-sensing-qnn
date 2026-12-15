#!/usr/bin/env python3
import json
import sys
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
artifact = np.load(ROOT / "artifacts/afh5_int8.npz")
expected = {
    "conv1_weight": ((16, 1, 3), np.int8),
    "conv1_bias": ((16,), np.int32),
    "conv2_weight": ((32, 16, 3), np.int8),
    "conv2_bias": ((32,), np.int32),
    "fc_weight": ((5, 8192), np.int8),
    "fc_bias": ((5,), np.int32),
}
for name, (shape, dtype) in expected.items():
    array = artifact[name]
    assert array.shape == shape, (name, array.shape, shape)
    assert array.dtype == dtype, (name, array.dtype, dtype)
    if dtype == np.int8:
        assert int(array.min()) >= -127 and int(array.max()) <= 127

metadata = json.loads((ROOT / "artifacts/afh5_int8.json").read_text())
assert metadata["model_args"]["input_length"] == 256
assert metadata["model_args"]["num_classes"] == 5
assert metadata["calibration_examples"] == 5000
assert all(scale > 0 for scale in metadata["scales"].values())
print("PASS: INT8 artifact shapes, dtypes, ranges and scales")
