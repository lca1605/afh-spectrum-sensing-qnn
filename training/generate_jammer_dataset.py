#!/usr/bin/env python3
"""Generate synthetic I/Q for AFH channel state and jammer classification.

Labels: 0=free, 1=normal, 2=tone, 3=sweep, 4=barrage.
Communication families are randomized independently from labels.
"""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import numpy as np
from generate_iq_dataset import rtl_features

ROOT = Path(__file__).resolve().parent
LABEL_NAMES = np.array(["free", "normal", "tone", "sweep", "barrage"])
MODULATION_NAMES = np.array([
    "BPSK", "QPSK", "16QAM", "WIFI_OFDM_LIKE", "BLUETOOTH_FHSS_LIKE"
])


def qpsk(rng, count):
    return (rng.choice([-1.0, 1.0], count) +
            1j * rng.choice([-1.0, 1.0], count)) / np.sqrt(2.0)


def single_carrier(rng, modulation_id, size, samples_per_symbol):
    count = (size + samples_per_symbol - 1) // samples_per_symbol + 1
    if modulation_id == 0:
        symbols = rng.choice([-1.0, 1.0], count).astype(np.complex128)
    elif modulation_id == 1:
        symbols = qpsk(rng, count)
    elif modulation_id == 2:
        levels = np.array([-3.0, -1.0, 1.0, 3.0])
        symbols = (rng.choice(levels, count) +
                   1j * rng.choice(levels, count)) / np.sqrt(10.0)
    else:
        raise ValueError("single-carrier modulation id must be 0, 1 or 2")
    waveform = np.repeat(symbols, samples_per_symbol)[:size]
    return np.roll(waveform, int(rng.integers(0, samples_per_symbol)))


def wifi_ofdm_like(rng, size):
    """Simplified 64-bin, 52-active-subcarrier OFDM with 16-sample CP."""
    blocks = []
    active = np.r_[np.arange(-26, 0), np.arange(1, 27)]
    while sum(len(block) for block in blocks) < size + 80:
        spectrum = np.zeros(64, dtype=np.complex128)
        spectrum[(active + 32) % 64] = qpsk(rng, active.size)
        time = np.fft.ifft(np.fft.ifftshift(spectrum), norm="ortho")
        block = np.concatenate((time[-16:], time))
        blocks.append(block * rng.uniform(0.75, 1.25))
    waveform = np.concatenate(blocks)
    start = int(rng.integers(0, len(waveform) - size + 1))
    return waveform[start:start + size]


def bluetooth_fhss_like(rng, size):
    """Simplified continuous-phase FSK signal with randomized frequency hops."""
    frequencies = np.empty(size, dtype=np.float64)
    position = 0
    while position < size:
        hop_length = int(rng.integers(16, 33))
        stop = min(position + hop_length, size)
        base = rng.uniform(-0.35, 0.35)
        bits = rng.choice([-1.0, 1.0], stop - position)
        frequencies[position:stop] = base + 0.025 * bits
        position = stop
    return np.exp(1j * (rng.uniform(-np.pi, np.pi) + 2 * np.pi * np.cumsum(frequencies)))


def communication_signal(rng, size, config):
    modulation_id = int(rng.integers(0, len(MODULATION_NAMES)))
    if modulation_id <= 2:
        waveform = single_carrier(rng, modulation_id, size, int(config["samples_per_symbol"]))
    elif modulation_id == 3:
        waveform = wifi_ofdm_like(rng, size)
    else:
        waveform = bluetooth_fhss_like(rng, size)
    index = np.arange(size, dtype=np.float64)
    frequency = rng.uniform(-config["carrier_offset_max"], config["carrier_offset_max"])
    phase = rng.uniform(-np.pi, np.pi)
    waveform *= np.exp(1j * (2 * np.pi * frequency * index + phase))
    target_rms = float(config["signal_rms"]) * 10 ** (
        rng.uniform(config["signal_gain_db_min"], config["signal_gain_db_max"]) / 20
    )
    waveform *= target_rms / max(np.sqrt(np.mean(np.abs(waveform) ** 2)), 1e-12)
    return waveform, modulation_id, target_rms


def make_jammer(rng, label, size, target_rms, config):
    index = np.arange(size, dtype=np.float64)
    phase = rng.uniform(-np.pi, np.pi)
    if label == 2:
        frequency = rng.uniform(config["tone_frequency_min"], config["tone_frequency_max"])
        jammer = target_rms * np.exp(1j * (2 * np.pi * frequency * index + phase))
        return jammer, frequency, frequency
    if label == 3:
        start = rng.uniform(config["sweep_frequency_min"], config["sweep_frequency_max"])
        end = rng.uniform(config["sweep_frequency_min"], config["sweep_frequency_max"])
        while abs(end - start) < 0.2:
            end = rng.uniform(config["sweep_frequency_min"], config["sweep_frequency_max"])
        frequency = np.linspace(start, end, size)
        jammer = target_rms * np.exp(1j * (phase + 2 * np.pi * np.cumsum(frequency)))
        return jammer, start, end
    if label == 4:
        bandwidth = rng.uniform(config["barrage_bandwidth_min"], config["barrage_bandwidth_max"])
        bin_count = max(2, int(round(bandwidth * size)))
        start_bin = int(rng.integers(0, size - bin_count + 1))
        spectrum = np.zeros(size, dtype=np.complex128)
        spectrum[start_bin:start_bin + bin_count] = (
            rng.normal(size=bin_count) + 1j * rng.normal(size=bin_count)
        )
        jammer = np.fft.ifft(np.fft.ifftshift(spectrum), norm="ortho")
        jammer *= target_rms / max(np.sqrt(np.mean(np.abs(jammer) ** 2)), 1e-12)
        return jammer, start_bin / size - 0.5, (start_bin + bin_count) / size - 0.5
    raise ValueError(f"unsupported jammer label {label}")


def make_split(rng, count, config):
    class_count = len(LABEL_NAMES)
    if count % class_count:
        raise ValueError(f"example count must be divisible by {class_count}")
    size = int(config["fft_size"])
    labels = np.repeat(np.arange(class_count, dtype=np.int64), count // class_count)
    rng.shuffle(labels)
    iq = np.empty((count, size), dtype=np.complex128)
    signal_iq = np.zeros((count, size), dtype=np.complex128)
    jammer_iq = np.zeros((count, size), dtype=np.complex128)
    modulation_ids = np.full(count, -1, dtype=np.int8)
    snr_db = np.full(count, np.nan, dtype=np.float32)
    jsr_db = np.full(count, np.nan, dtype=np.float32)
    noise_std = np.empty(count, dtype=np.float32)
    frequency_a = np.full(count, np.nan, dtype=np.float32)
    frequency_b = np.full(count, np.nan, dtype=np.float32)

    for row, label in enumerate(labels):
        reference_rms = float(config["signal_rms"]) * 10 ** (
            rng.uniform(config["signal_gain_db_min"], config["signal_gain_db_max"]) / 20
        )
        signal = np.zeros(size, dtype=np.complex128)
        if label != 0:
            signal, modulation_ids[row], reference_rms = communication_signal(rng, size, config)
            snr_db[row] = rng.uniform(config["snr_db_min"], config["snr_db_max"])
            snr_for_noise = float(snr_db[row])
        else:
            snr_for_noise = rng.uniform(config["snr_db_min"], config["snr_db_max"])
        noise_std[row] = reference_rms / np.sqrt(2 * 10 ** (snr_for_noise / 10))
        noise = noise_std[row] * (rng.normal(size=size) + 1j * rng.normal(size=size))
        jammer = np.zeros(size, dtype=np.complex128)
        if label >= 2:
            jsr_db[row] = rng.uniform(config["jsr_db_min"], config["jsr_db_max"])
            jammer_rms = reference_rms * 10 ** (float(jsr_db[row]) / 20)
            jammer, frequency_a[row], frequency_b[row] = make_jammer(
                rng, int(label), size, jammer_rms, config
            )
        iq[row] = signal + noise + jammer
        signal_iq[row] = signal
        jammer_iq[row] = jammer

    def int16_parts(values):
        return (np.clip(np.rint(values.real), -32768, 32767).astype(np.int16),
                np.clip(np.rint(values.imag), -32768, 32767).astype(np.int16))
    iq_i, iq_q = int16_parts(iq)
    signal_i, signal_q = int16_parts(signal_iq)
    jammer_i, jammer_q = int16_parts(jammer_iq)
    fft = np.fft.fft(iq_i.astype(np.float64) + 1j * iq_q.astype(np.float64), axis=1)
    fft_re = np.clip(np.rint(fft.real), -32768, 32767).astype(np.int16)
    fft_im = np.clip(np.rint(fft.imag), -32768, 32767).astype(np.int16)
    features = rtl_features(
        fft_re, fft_im, int(config["input_offset"]),
        int(config["scale_num"]), int(config["scale_shift"]),
    )
    return {
        "iq_i": iq_i, "iq_q": iq_q, "signal_i": signal_i, "signal_q": signal_q,
        "jammer_i": jammer_i, "jammer_q": jammer_q, "fft_re": fft_re,
        "fft_im": fft_im, "features": features, "labels": labels,
        "label_names": LABEL_NAMES, "modulation_ids": modulation_ids,
        "modulation_names": MODULATION_NAMES, "snr_db": snr_db,
        "jsr_db": jsr_db, "noise_std": noise_std,
        "jammer_frequency_a": frequency_a, "jammer_frequency_b": frequency_b,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", type=Path, default=ROOT / "jammer_dataset_config.json")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "data/jammer_synthetic")
    args = parser.parse_args()
    config = json.loads(args.config.read_text())
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for split_number, (name, key) in enumerate((
        ("train", "train_examples"), ("val", "val_examples"),
        ("calibration", "calibration_examples"),
    )):
        arrays = make_split(
            np.random.default_rng(int(config["seed"]) + split_number),
            int(config[key]), config,
        )
        arrays["generator_config"] = np.array(json.dumps(config))
        destination = args.output_dir / f"{name}.npz"
        np.savez_compressed(destination, **arrays)
        counts = np.bincount(arrays["labels"], minlength=len(LABEL_NAMES))
        print(f"{destination}: features={arrays['features'].shape} labels={counts.tolist()}")
    print("SYNTHETIC DATA: validate with real RF captures before claiming RF performance")


if __name__ == "__main__":
    main()
