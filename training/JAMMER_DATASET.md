# Five-class synthetic AFH dataset

The dataset has 256 complex I/Q samples per example and five balanced labels:

| Label | Name | Contents | AFH action |
|---:|---|---|---|
| 0 | free | AWGN only | candidate channel |
| 1 | normal | legitimate communication plus AWGN | occupied; avoid |
| 2 | tone | legitimate communication plus one-tone jammer | avoid narrow region |
| 3 | sweep | legitimate communication plus sweep jammer | monitor and hop |
| 4 | barrage | legitimate communication plus band-limited noise jammer | avoid covered band |

For every non-free example, the legitimate waveform is selected independently
from BPSK, QPSK, 16-QAM, simplified Wi-Fi/OFDM, and simplified
Bluetooth/FHSS. Signal gain, SNR, carrier offset, phase, jammer-to-signal ratio,
jammer frequency, sweep direction, and barrage bandwidth are randomized.

The default deterministic split contains 20,000 training, 5,000 validation,
and 5,000 calibration examples. Each split is exactly class-balanced and uses
a different seed. Raw signal, jammer, combined I/Q, FFT, RTL-style log-power
features, labels, and generation metadata are stored in each NPZ.

```bash
training/.venv/bin/python training/generate_jammer_dataset.py
training/.venv/bin/python training/tests/test_jammer_dataset.py

training/.venv/bin/python training/train_float.py \
  --config training/jammer_training_config.json \
  --train training/data/jammer_synthetic/train.npz \
  --val training/data/jammer_synthetic/val.npz \
  --output training/artifacts/afh5_float.pt

training/.venv/bin/python training/quantize_int8.py \
  --checkpoint training/artifacts/afh5_float.pt \
  --calibration training/data/jammer_synthetic/calibration.npz \
  --output training/artifacts/afh5_int8.npz \
  --metadata training/artifacts/afh5_int8.json

training/.venv/bin/python training/evaluate_quantized.py \
  --checkpoint training/artifacts/afh5_float.pt \
  --parameters training/artifacts/afh5_int8.npz \
  --metadata training/artifacts/afh5_int8.json \
  --data training/data/jammer_synthetic/val.npz \
  --report training/artifacts/afh5_float_vs_int8.json
```

Current seeded result: float validation accuracy 93.74%, integer INT8 accuracy
92.58%, free/busy accuracy 99.30%, and jammer/no-jammer accuracy 94.90%.

This is a controlled approximation, not a reproduction of the paper's
unavailable over-the-air captures. Wi-Fi and Bluetooth waveforms are simplified
physical-layer lookalikes, not complete protocol implementations. Real SDR
captures and unseen RF conditions are required before claiming deployment
performance.
