#!/usr/bin/env python3
import sys
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from generate_iq_dataset import rtl_features

dataset = np.load(ROOT / "data/iq_synthetic/train.npz")
count, size = dataset["iq_i"].shape
assert (count, size) == (4096, 8)
assert dataset["iq_i"].dtype == np.int16
assert dataset["iq_q"].dtype == np.int16
assert dataset["fft_re"].dtype == np.int16
assert dataset["fft_im"].dtype == np.int16
assert dataset["features"].shape == (4096, 8)
assert dataset["features"].dtype == np.int8
assert dataset["labels"].dtype == np.int64
assert np.array_equal(np.bincount(dataset["labels"], minlength=2), [2048, 2048])
recomputed = rtl_features(dataset["fft_re"][:32], dataset["fft_im"][:32])
assert np.array_equal(recomputed, dataset["features"][:32])
assert np.all(dataset["tone_bin"][dataset["labels"] == 0] == -1)
assert np.all(dataset["tone_bin"][dataset["labels"] == 1] >= 0)
print("PASS: synthetic I/Q shapes, dtypes, class balance and RTL feature mapping")
