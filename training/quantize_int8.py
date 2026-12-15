#!/usr/bin/env python3
"""Post-training symmetric INT8 export using representative calibration data."""
import argparse, json
from pathlib import Path
import numpy as np
import torch
from afh_cnn.data import load_npz
from afh_cnn.model import SpectrumCNN

ROOT = Path(__file__).resolve().parent

def scale_for(tensor):
    return max(float(tensor.detach().abs().max()) / 127.0, 1e-12)

def quantize_tensor(tensor, scale):
    return torch.round(tensor.detach().cpu() / scale).clamp(-127, 127).to(torch.int8).numpy()

def quantize_bias(bias, input_scale, weight_scale):
    return torch.round(bias.detach().cpu() / (input_scale * weight_scale)).to(torch.int32).numpy()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--checkpoint", type=Path, default=ROOT / "artifacts/afh5_float.pt")
    parser.add_argument("--calibration", type=Path, default=ROOT / "data/afh5/calibration.npz")
    parser.add_argument("--output", type=Path, default=ROOT / "artifacts/afh5_int8.npz")
    parser.add_argument("--metadata", type=Path, default=ROOT / "artifacts/afh5_int8.json")
    args = parser.parse_args()

    checkpoint = torch.load(args.checkpoint, map_location="cpu", weights_only=False)
    model = SpectrumCNN(**checkpoint["model_args"])
    model.load_state_dict(checkpoint["model_state"])
    model.eval()
    raw_x, _ = load_npz(args.calibration, model.input_length)
    mean = float(checkpoint["normalization"]["mean"])
    std = float(checkpoint["normalization"]["std"])
    x = torch.from_numpy((raw_x - mean) / std)

    conv1, relu1, conv2, relu2 = model.features
    with torch.no_grad():
        input_activation = x.unsqueeze(1)
        act1 = relu1(conv1(input_activation))
        act2 = relu2(conv2(act1))
        logits = model.classifier(act2.flatten(1))

    input_scale = scale_for(input_activation)
    act1_scale = scale_for(act1)
    act2_scale = scale_for(act2)
    output_scale = scale_for(logits)
    conv1_w_scale = scale_for(conv1.weight)
    conv2_w_scale = scale_for(conv2.weight)
    fc_w_scale = scale_for(model.classifier.weight)
    arrays = {
        "conv1_weight": quantize_tensor(conv1.weight, conv1_w_scale),
        "conv1_bias": quantize_bias(conv1.bias, input_scale, conv1_w_scale),
        "conv2_weight": quantize_tensor(conv2.weight, conv2_w_scale),
        "conv2_bias": quantize_bias(conv2.bias, act1_scale, conv2_w_scale),
        "fc_weight": quantize_tensor(model.classifier.weight, fc_w_scale),
        "fc_bias": quantize_bias(model.classifier.bias, act2_scale, fc_w_scale),
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    np.savez(args.output, **arrays)
    metadata = {
        "format": "symmetric_int8_weights_int32_bias",
        "model_args": checkpoint["model_args"],
        "normalization": checkpoint["normalization"],
        "scales": {
            "input": input_scale, "conv1_weight": conv1_w_scale,
            "conv1_output": act1_scale, "conv2_weight": conv2_w_scale,
            "conv2_output": act2_scale, "fc_weight": fc_w_scale,
            "output": output_scale,
        },
        "calibration_examples": int(raw_x.shape[0]),
    }
    args.metadata.write_text(json.dumps(metadata, indent=2) + "\n")
    for name, array in arrays.items():
        print(f"{name}: shape={array.shape} dtype={array.dtype}")
    print(f"saved={args.output}\nsaved={args.metadata}")

if __name__ == "__main__":
    main()
