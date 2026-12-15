#!/usr/bin/env python3
"""Compare float CNN with bit-oriented symmetric INT8 inference."""
import argparse
import json
from pathlib import Path
import numpy as np
import torch
from afh_cnn.data import load_npz
from afh_cnn.model import SpectrumCNN

ROOT = Path(__file__).resolve().parent

def int_conv1d(x, weight, bias, padding):
    x64 = x.astype(np.int64)
    w64 = weight.astype(np.int64)
    batch, in_channels, length = x64.shape
    out_channels, weight_channels, kernel = w64.shape
    if in_channels != weight_channels:
        raise ValueError("convolution input channel mismatch")
    padded = np.pad(x64, ((0, 0), (0, 0), (padding, padding)))
    output = np.empty((batch, out_channels, length), dtype=np.int64)
    for position in range(length):
        window = padded[:, :, position:position + kernel]
        output[:, :, position] = np.einsum("bck,ock->bo", window, w64) + bias
    return output

def requantize(accumulator, accumulator_scale, output_scale, relu=False):
    values = np.rint(accumulator * (accumulator_scale / output_scale))
    if relu:
        values = np.maximum(values, 0)
    return np.clip(values, -127, 127).astype(np.int8)

def int8_forward(raw_features, parameters, metadata):
    scales = metadata["scales"]
    normalization = metadata["normalization"]
    normalized = (raw_features.astype(np.float64) - normalization["mean"]) / normalization["std"]
    input_q = np.clip(np.rint(normalized / scales["input"]), -127, 127).astype(np.int8)
    input_q = input_q[:, None, :]

    conv1_acc = int_conv1d(input_q, parameters["conv1_weight"], parameters["conv1_bias"], 1)
    act1_q = requantize(
        conv1_acc, scales["input"] * scales["conv1_weight"],
        scales["conv1_output"], relu=True,
    )
    conv2_acc = int_conv1d(act1_q, parameters["conv2_weight"], parameters["conv2_bias"], 1)
    act2_q = requantize(
        conv2_acc, scales["conv1_output"] * scales["conv2_weight"],
        scales["conv2_output"], relu=True,
    )
    flat = act2_q.reshape(act2_q.shape[0], -1).astype(np.int64)
    logits_acc = flat @ parameters["fc_weight"].astype(np.int64).T + parameters["fc_bias"]
    logits_q = requantize(
        logits_acc, scales["conv2_output"] * scales["fc_weight"],
        scales["output"], relu=False,
    )
    return logits_q, logits_q.astype(np.float64) * scales["output"]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--checkpoint", type=Path, default=ROOT / "artifacts/iq_synthetic_float.pt")
    parser.add_argument("--parameters", type=Path, default=ROOT / "artifacts/iq_synthetic_int8.npz")
    parser.add_argument("--metadata", type=Path, default=ROOT / "artifacts/iq_synthetic_int8.json")
    parser.add_argument("--data", type=Path, default=ROOT / "data/iq_synthetic/val.npz")
    parser.add_argument("--report", type=Path, default=ROOT / "artifacts/float_vs_int8.json")
    args = parser.parse_args()

    checkpoint = torch.load(args.checkpoint, map_location="cpu", weights_only=False)
    model = SpectrumCNN(**checkpoint["model_args"])
    model.load_state_dict(checkpoint["model_state"])
    model.eval()
    features, labels = load_npz(args.data, model.input_length)
    mean = checkpoint["normalization"]["mean"]
    std = checkpoint["normalization"]["std"]
    with torch.no_grad():
        normalized = torch.from_numpy((features - mean) / std)
        float_logits = model(normalized).numpy()

    parameters = np.load(args.parameters)
    metadata = json.loads(args.metadata.read_text())
    int8_logits, dequantized_logits = int8_forward(features, parameters, metadata)
    float_prediction = float_logits.argmax(1)
    int8_prediction = int8_logits.argmax(1)
    float_accuracy = float((float_prediction == labels).mean())
    int8_accuracy = float((int8_prediction == labels).mean())
    agreement = float((float_prediction == int8_prediction).mean())
    report = {
        "examples": int(labels.shape[0]),
        "float_accuracy": float_accuracy,
        "int8_accuracy": int8_accuracy,
        "accuracy_change": int8_accuracy - float_accuracy,
        "prediction_agreement": agreement,
        "different_predictions": int((float_prediction != int8_prediction).sum()),
        "mean_absolute_logit_error": float(np.abs(float_logits - dequantized_logits).mean()),
        "max_absolute_logit_error": float(np.abs(float_logits - dequantized_logits).max()),
    }
    args.report.write_text(json.dumps(report, indent=2) + "\n")
    for key, value in report.items():
        print(f"{key}: {value}")
    print(f"saved={args.report}")

if __name__ == "__main__":
    main()
