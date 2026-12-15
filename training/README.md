# CNN training then INT8 export

Current assumption: one example is an ordered vector of 8 scalar features from
the RTL frame, and the output has 2 classes. Change these values in
`config.json` after the selected paper and real dataset define them.

## Model

```text
[batch, 8]
  -> Conv1d(1, 16, kernel=3) -> ReLU
  -> Conv1d(16, 32, kernel=3) -> ReLU
  -> flatten (32 * 8 = 256)
  -> Linear(256, 2)
```

The model is trained in floating point first. `quantize_int8.py` then uses a
separate representative calibration split to export symmetric INT8 weights,
INT32 biases and the required scales.

## Real data format

Put `train.npz`, `val.npz` and `calibration.npz` in `training/data/`. Each file
contains `features` shaped `[examples, 8]` and `labels` shaped `[examples]`.
See `data/README.md` for the exact mapping to the RTL frame.

## Commands

```bash
cd /home/lecong1605/VHDL/afh_qnn_project
python3 -m venv training/.venv
training/.venv/bin/pip install -r training/requirements.txt

# Only for a code-path smoke test; never use demo accuracy as a research result.
training/.venv/bin/python training/make_demo_data.py

# Float training on whichever NPZ files are currently in training/data.
training/.venv/bin/python training/train_float.py

# Run only after float training and with representative calibration data.
training/.venv/bin/python training/quantize_int8.py
```

## Synthetic I/Q smoke dataset

Generate reproducible noise-only and noise-plus-tone examples:

```bash
training/.venv/bin/python training/generate_iq_dataset.py
training/.venv/bin/python training/tests/test_iq_dataset.py
```

Train and save a separate checkpoint:

```bash
training/.venv/bin/python training/train_float.py \
  --train training/data/iq_synthetic/train.npz \
  --val training/data/iq_synthetic/val.npz \
  --output training/artifacts/iq_synthetic_float.pt
```

Then export INT8 using the independent calibration split:

```bash
training/.venv/bin/python training/quantize_int8.py \
  --checkpoint training/artifacts/iq_synthetic_float.pt \
  --calibration training/data/iq_synthetic/calibration.npz \
  --output training/artifacts/iq_synthetic_int8.npz \
  --metadata training/artifacts/iq_synthetic_int8.json
```

This dataset is for pipeline development only. Its simulated channel, noise and
ADC behavior are not evidence of performance on real RF captures.

The two current labels are `0 = noise only` and `1 = noise plus one randomized
tone`. Compare the float checkpoint with integer INT8 inference using:

```bash
training/.venv/bin/python training/evaluate_quantized.py
```

The comparison report is written to `artifacts/float_vs_int8.json`.

Outputs:

- `artifacts/best_float.pt`: best float checkpoint by validation accuracy.
- `artifacts/cnn_int8.npz`: INT8 weights and INT32 biases.
- `artifacts/cnn_int8.json`: normalization, layer scales and model dimensions.

The current INT8 package is suitable as a parameter source for the future RTL
QNN. Bit-exact integer inference and comparison against the float validation
metric must be added before claiming that quantization preserves accuracy.
