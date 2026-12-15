from __future__ import annotations

import torch
from torch import nn


class SpectrumCNN(nn.Module):
    """Small 1-D CNN for one vector of ordered frequency features."""

    def __init__(
        self,
        input_length: int = 8,
        num_classes: int = 2,
        channels_1: int = 16,
        channels_2: int = 32,
        kernel_size: int = 3,
    ) -> None:
        super().__init__()
        if input_length <= 0:
            raise ValueError("input_length must be positive")
        if num_classes < 2:
            raise ValueError("num_classes must be at least 2")
        if kernel_size % 2 == 0:
            raise ValueError("kernel_size must be odd so feature length is preserved")

        padding = kernel_size // 2
        self.input_length = input_length
        self.features = nn.Sequential(
            nn.Conv1d(1, channels_1, kernel_size, padding=padding),
            nn.ReLU(),
            nn.Conv1d(channels_1, channels_2, kernel_size, padding=padding),
            nn.ReLU(),
        )
        self.classifier = nn.Linear(channels_2 * input_length, num_classes)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        if x.ndim != 2 or x.shape[1] != self.input_length:
            raise ValueError(
                f"expected [batch, {self.input_length}], got {tuple(x.shape)}"
            )
        x = x.unsqueeze(1)
        x = self.features(x)
        x = x.flatten(start_dim=1)
        return self.classifier(x)
