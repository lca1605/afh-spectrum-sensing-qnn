#!/usr/bin/env python3
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import torch
from afh_cnn.model import SpectrumCNN

def main():
    model = SpectrumCNN(input_length=256, num_classes=5)
    batch = torch.randn(4, 256)
    logits = model(batch)
    assert logits.shape == (4, 5)
    loss = torch.nn.CrossEntropyLoss()(logits, torch.tensor([0, 1, 2, 4]))
    loss.backward()
    assert all(parameter.grad is not None for parameter in model.parameters())
    try:
        model(torch.randn(4, 255))
    except ValueError:
        pass
    else:
        raise AssertionError("model accepted the wrong feature length")
    print("PASS: CNN forward shape, backward pass and input validation")

if __name__ == "__main__":
    main()
