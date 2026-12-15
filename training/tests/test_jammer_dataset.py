#!/usr/bin/env python3
import json
import sys
from pathlib import Path
import numpy as np
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from generate_iq_dataset import rtl_features
from generate_jammer_dataset import LABEL_NAMES, MODULATION_NAMES, make_split

config = json.loads((ROOT / "jammer_dataset_config.json").read_text())
dataset = np.load(ROOT / "data/jammer_synthetic/train.npz")
count, size = int(config["train_examples"]), int(config["fft_size"])
assert dataset["iq_i"].shape == (count, size)
assert dataset["features"].shape == (count, size)
assert dataset["iq_i"].dtype == np.int16
assert dataset["features"].dtype == np.int8
assert dataset["labels"].dtype == np.int64
assert np.array_equal(dataset["label_names"], LABEL_NAMES)
assert np.array_equal(dataset["modulation_names"], MODULATION_NAMES)
assert np.array_equal(np.bincount(dataset["labels"], minlength=5), np.full(5, count // 5))
recomputed = rtl_features(
    dataset["fft_re"][:32], dataset["fft_im"][:32],
    int(config["input_offset"]), int(config["scale_num"]), int(config["scale_shift"]),
)
assert np.array_equal(recomputed, dataset["features"][:32])
free = dataset["labels"] == 0
normal = dataset["labels"] == 1
jammed = dataset["labels"] >= 2
assert np.all(dataset["signal_i"][free] == 0) and np.all(dataset["signal_q"][free] == 0)
assert np.all(dataset["jammer_i"][free | normal] == 0)
assert np.all(dataset["jammer_q"][free | normal] == 0)
assert np.all(dataset["modulation_ids"][free] == -1)
assert np.all(dataset["modulation_ids"][~free] >= 0)
assert set(np.unique(dataset["modulation_ids"][~free])) == set(range(len(MODULATION_NAMES)))
assert np.all(np.isnan(dataset["snr_db"][free]))
assert np.all(np.isfinite(dataset["snr_db"][~free]))
assert np.all(np.isnan(dataset["jsr_db"][free | normal]))
assert np.all(np.isfinite(dataset["jsr_db"][jammed]))
assert np.all(np.any(dataset["jammer_i"][jammed] != 0, axis=1) |
              np.any(dataset["jammer_q"][jammed] != 0, axis=1))
same_a = make_split(np.random.default_rng(99), 10, dict(config))
same_b = make_split(np.random.default_rng(99), 10, dict(config))
different = make_split(np.random.default_rng(100), 10, dict(config))
assert np.array_equal(same_a["iq_i"], same_b["iq_i"])
assert not np.array_equal(same_a["iq_i"], different["iq_i"])
print("PASS: 5-class AFH data is balanced, reproducible and maps to RTL features")
