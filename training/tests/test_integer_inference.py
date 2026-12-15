#!/usr/bin/env python3
import sys
from pathlib import Path
import numpy as np
import torch
from torch.nn import functional as F

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from evaluate_quantized import int_conv1d, requantize

rng = np.random.default_rng(2026)
x = rng.integers(-5, 6, size=(3, 2, 8), dtype=np.int8)
w = rng.integers(-4, 5, size=(4, 2, 3), dtype=np.int8)
b = rng.integers(-20, 21, size=(4,), dtype=np.int32)
integer_result = int_conv1d(x, w, b, padding=1)
torch_result = F.conv1d(
    torch.from_numpy(x.astype(np.float32)),
    torch.from_numpy(w.astype(np.float32)),
    torch.from_numpy(b.astype(np.float32)), padding=1,
).numpy().astype(np.int64)
assert np.array_equal(integer_result, torch_result)
q = requantize(np.array([-100, -1, 0, 1, 100]), 0.25, 0.5, relu=True)
assert np.array_equal(q, [0, 0, 0, 0, 50])
print("PASS: integer convolution and requantization match reference calculations")
