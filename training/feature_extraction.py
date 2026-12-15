"""Feature extraction shared by dataset generation and RTL verification."""
import numpy as np


def rtl_features(fft_re, fft_im, input_offset=16, scale_num=4, scale_shift=0):
    """Match RTL power, floor(log2), affine scaling and INT8 saturation."""
    re64 = np.asarray(fft_re).astype(np.int64)
    im64 = np.asarray(fft_im).astype(np.int64)
    power = re64 * re64 + im64 * im64
    log_power = np.zeros_like(power, dtype=np.int64)
    nonzero = power > 0
    log_power[nonzero] = np.floor(np.log2(power[nonzero])).astype(np.int64)
    quantized = ((log_power - int(input_offset)) * int(scale_num)) >> int(scale_shift)
    return np.clip(quantized, -128, 127).astype(np.int8)
