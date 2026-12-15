#!/usr/bin/env python3
"""Create deterministic synthetic data only for checking the training code."""
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent

def make_split(rng, count):
    labels = rng.integers(0, 2, size=count, dtype=np.int64)
    features = rng.normal(0.0, 0.35, size=(count, 8)).astype(np.float32)
    features[labels == 0, 1:4] += 1.5
    features[labels == 1, 4:7] += 1.5
    return features, labels

def main():
    rng = np.random.default_rng(2026)
    data_dir = ROOT / "data"
    data_dir.mkdir(parents=True, exist_ok=True)
    for name, count in (("train", 512), ("val", 128), ("calibration", 128)):
        features, labels = make_split(rng, count)
        np.savez(data_dir / f"{name}.npz", features=features, labels=labels)
        print(f"wrote {name}.npz: features={features.shape}, labels={labels.shape}")
    print("DEMO DATA ONLY: do not report its accuracy as a research result")

if __name__ == "__main__":
    main()
