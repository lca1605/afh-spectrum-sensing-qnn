#!/usr/bin/env python3
"""Generate reproducible synthetic I/Q for binary noise-versus-tone training."""
import argparse
import json
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent

def rtl_features(fft_re, fft_im, input_offset=16, scale_num=8, scale_shift=0):
    re64 = fft_re.astype(np.int64)
    im64 = fft_im.astype(np.int64)
    power = re64 * re64 + im64 * im64
    log_power = np.zeros_like(power, dtype=np.int64)
    nonzero = power > 0
    log_power[nonzero] = np.floor(np.log2(power[nonzero])).astype(np.int64)
    quantized = ((log_power - input_offset) * scale_num) >> scale_shift
    return np.clip(quantized, -128, 127).astype(np.int8)

def make_split(rng, count, config):
    size = int(config["fft_size"])
    labels = np.zeros(count, dtype=np.int64)
    labels[count // 2:] = 1
    rng.shuffle(labels)
    sample_index = np.arange(size, dtype=np.float64)
    iq = np.empty((count, size), dtype=np.complex128)
    tone_bin = np.full(count, -1, dtype=np.int16)
    tone_amplitude = np.zeros(count, dtype=np.float32)
    noise_std = rng.uniform(config["noise_std_min"], config["noise_std_max"], count)

    for row in range(count):
        noise = rng.normal(0.0, noise_std[row], size) + 1j * rng.normal(0.0, noise_std[row], size)
        signal = noise
        if labels[row] == 1:
            selected_bin = int(rng.integers(0, size))
            offset = rng.uniform(-config["fractional_bin_offset_max"], config["fractional_bin_offset_max"])
            amplitude = rng.uniform(config["tone_amplitude_min"], config["tone_amplitude_max"])
            phase = rng.uniform(-np.pi, np.pi)
            tone = amplitude * np.exp(1j * (2.0 * np.pi * (selected_bin + offset) * sample_index / size + phase))
            signal = signal + tone
            tone_bin[row] = selected_bin
            tone_amplitude[row] = amplitude
        iq[row] = signal

    iq_i = np.clip(np.rint(iq.real), -32768, 32767).astype(np.int16)
    iq_q = np.clip(np.rint(iq.imag), -32768, 32767).astype(np.int16)
    quantized_iq = iq_i.astype(np.float64) + 1j * iq_q.astype(np.float64)
    fft = np.fft.fft(quantized_iq, axis=1)
    fft_re = np.clip(np.rint(fft.real), -32768, 32767).astype(np.int16)
    fft_im = np.clip(np.rint(fft.imag), -32768, 32767).astype(np.int16)
    features = rtl_features(
        fft_re, fft_im, int(config["input_offset"]),
        int(config["scale_num"]), int(config["scale_shift"]),
    )
    return {
        "iq_i": iq_i, "iq_q": iq_q,
        "fft_re": fft_re, "fft_im": fft_im,
        "features": features, "labels": labels,
        "tone_bin": tone_bin, "tone_amplitude": tone_amplitude,
        "noise_std": noise_std.astype(np.float32),
    }

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", type=Path, default=ROOT / "iq_dataset_config.json")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "data/iq_synthetic")
    args = parser.parse_args()
    config = json.loads(args.config.read_text())
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for split_number, (name, key) in enumerate((
        ("train", "train_examples"), ("val", "val_examples"),
        ("calibration", "calibration_examples"),
    )):
        rng = np.random.default_rng(int(config["seed"]) + split_number)
        arrays = make_split(rng, int(config[key]), config)
        arrays["generator_config"] = np.array(json.dumps(config))
        destination = args.output_dir / f"{name}.npz"
        np.savez_compressed(destination, **arrays)
        counts = np.bincount(arrays["labels"], minlength=2)
        print(f"{destination}: features={arrays['features'].shape} labels={counts.tolist()}")
    print("SYNTHETIC DATA: validate with real RF captures before drawing conclusions")

if __name__ == "__main__":
    main()
