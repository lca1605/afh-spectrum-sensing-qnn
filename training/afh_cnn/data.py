from __future__ import annotations

from pathlib import Path

import numpy as np
import torch
from torch.utils.data import Dataset


def load_npz(path: str | Path, input_length: int) -> tuple[np.ndarray, np.ndarray]:
    payload = np.load(Path(path))
    if "features" not in payload or "labels" not in payload:
        raise ValueError("NPZ must contain 'features' and 'labels'")

    features = np.asarray(payload["features"], dtype=np.float32)
    labels = np.asarray(payload["labels"], dtype=np.int64)
    if features.ndim != 2 or features.shape[1] != input_length:
        raise ValueError(
            f"features must have shape [samples, {input_length}], got {features.shape}"
        )
    if labels.ndim != 1 or labels.shape[0] != features.shape[0]:
        raise ValueError("labels must have shape [samples]")
    return features, labels


class FeatureDataset(Dataset):
    def __init__(
        self,
        features: np.ndarray,
        labels: np.ndarray,
        mean: float,
        std: float,
    ) -> None:
        if std <= 0:
            raise ValueError("normalization std must be positive")
        normalized = (features.astype(np.float32) - mean) / std
        self.features = torch.from_numpy(normalized)
        self.labels = torch.from_numpy(labels.astype(np.int64))

    def __len__(self) -> int:
        return self.labels.shape[0]

    def __getitem__(self, index: int) -> tuple[torch.Tensor, torch.Tensor]:
        return self.features[index], self.labels[index]


def scalar_normalization(features: np.ndarray) -> tuple[float, float]:
    mean = float(features.mean())
    std = float(features.std())
    return mean, max(std, 1e-8)
