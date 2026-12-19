#!/usr/bin/env python3
"""Export the trained AFH5 INT8 model as Verilog memory and test-vector files."""
import argparse
import json
from pathlib import Path
import numpy as np
import sys

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
from evaluate_quantized import int8_forward


def write_mem(path, values, bits):
    mask = (1 << bits) - 1
    digits = (bits + 3) // 4
    flat = np.asarray(values).reshape(-1)
    path.write_text("".join(f"{int(value) & mask:0{digits}x}\n" for value in flat))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--parameters", type=Path, default=ROOT / "artifacts/afh5_int8.npz")
    parser.add_argument("--metadata", type=Path, default=ROOT / "artifacts/afh5_int8.json")
    parser.add_argument("--validation", type=Path, default=ROOT / "data/afh5/val.npz")
    parser.add_argument("--output-dir", type=Path, default=ROOT.parent / "rtl/weights")
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    params = np.load(args.parameters)
    metadata = json.loads(args.metadata.read_text())
    scales = metadata["scales"]
    norm = metadata["normalization"]
    qshift = 30
    qscale = 1 << qshift
    constants = {
        "INPUT_GAIN_Q": round(qscale / (norm["std"] * scales["input"])),
        "INPUT_OFFSET_Q": round(-norm["mean"] * qscale / (norm["std"] * scales["input"])),
        "CONV1_MULT_Q": round(qscale * scales["input"] * scales["conv1_weight"] / scales["conv1_output"]),
        "CONV2_MULT_Q": round(qscale * scales["conv1_output"] * scales["conv2_weight"] / scales["conv2_output"]),
        "FC_MULT_Q": round(qscale * scales["conv2_output"] * scales["fc_weight"] / scales["output"]),
    }
    (args.output_dir / "afh5_quant_params.vh").write_text(
        f"localparam integer Q_SHIFT = {qshift};\n"
        f"localparam signed [31:0] INPUT_GAIN_Q = 32'sd{constants['INPUT_GAIN_Q']};\n"
        f"localparam signed [63:0] INPUT_OFFSET_Q = -64'sd{abs(constants['INPUT_OFFSET_Q'])};\n"
        f"localparam signed [31:0] CONV1_MULT_Q = 32'sd{constants['CONV1_MULT_Q']};\n"
        f"localparam signed [31:0] CONV2_MULT_Q = 32'sd{constants['CONV2_MULT_Q']};\n"
        f"localparam signed [31:0] FC_MULT_Q = 32'sd{constants['FC_MULT_Q']};\n"
    )
    for name, bits in (("conv1_weight", 8), ("conv1_bias", 32),
                       ("conv2_weight", 8), ("conv2_bias", 32),
                       ("fc_weight", 8), ("fc_bias", 32)):
        write_mem(args.output_dir / f"afh5_{name}.mem", params[name], bits)

    data = np.load(args.validation)
    features = data["features"].astype(np.float32)
    labels = data["labels"].astype(np.int64)
    logits, _ = int8_forward(features, params, metadata)
    prediction = logits.argmax(1)
    selected = []
    for label in range(5):
        candidates = np.flatnonzero((labels == label) & (prediction == label))
        if not candidates.size:
            raise RuntimeError(f"no correctly classified validation sample for label {label}")
        selected.append(int(candidates[0]))
    selected = np.array(selected)
    write_mem(args.output_dir / "afh5_test_iq_i.mem", data["iq_i"][selected], 16)
    write_mem(args.output_dir / "afh5_test_iq_q.mem", data["iq_q"][selected], 16)
    write_mem(args.output_dir / "afh5_test_features.mem", data["features"][selected], 8)
    write_mem(args.output_dir / "afh5_test_fft_re.mem", data["fft_re"][selected], 16)
    write_mem(args.output_dir / "afh5_test_fft_im.mem", data["fft_im"][selected], 16)
    write_mem(args.output_dir / "afh5_test_classes.mem", prediction[selected], 8)
    write_mem(args.output_dir / "afh5_test_scores.mem", logits[selected], 8)
    manifest = {
        "q_shift": qshift,
        "constants": constants,
        "selected_validation_indices": selected.tolist(),
        "expected_classes": prediction[selected].tolist(),
        "expected_scores": logits[selected].tolist(),
    }
    (args.output_dir / "afh5_rtl_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
