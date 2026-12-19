# Huấn luyện và lượng tử hóa AFH5

Thư mục này chỉ chứa một pipeline mô hình: CNN 1D nhận 256 feature từ frontend
RTL và phân loại 5 trạng thái `free`, `normal`, `tone`, `sweep`, `barrage`.
Dataset là dữ liệu I/Q tổng hợp có seed cố định; nó phục vụ phát triển pipeline
và chưa thay thế phép đo RF thật.

## Kiến trúc

```text
256 feature
 -> Conv1D 1->16, kernel 3, ReLU
 -> Conv1D 16->32, kernel 3, ReLU
 -> flatten 8192
 -> Linear 8192->5
```

Cấu hình duy nhất nằm trong `dataset_config.json` và `training_config.json`.
Dữ liệu sinh ra ở `data/afh5/`; checkpoint và gói INT8 nằm trong
`artifacts/afh5_*`.

## Chạy toàn bộ pipeline

Từ thư mục gốc repository:

```bash
python3 -m venv training/.venv
training/.venv/bin/pip install -r training/requirements.txt
training/.venv/bin/python training/generate_jammer_dataset.py
training/.venv/bin/python training/train_float.py
training/.venv/bin/python training/quantize_int8.py
training/.venv/bin/python training/evaluate_quantized.py
training/.venv/bin/python training/export_rtl_qnn.py
make sim
```

Mọi lệnh đều có mặc định thống nhất cho AFH5. Bước export cập nhật ROM, tham số
lượng tử và vector kiểm thử trong `rtl/weights/`. Ngoài feature và FFT tham
chiếu, exporter còn ghi năm frame `afh5_test_iq_i.mem` và
`afh5_test_iq_q.mem`; `tb_afh_full_top` phát lại trực tiếp các cặp I/Q này qua
toàn bộ FFT, QNN, channel mapper và hopset.

## Kiểm thử Python

```bash
training/.venv/bin/python training/tests/test_smoke.py
training/.venv/bin/python training/tests/test_integer_inference.py
training/.venv/bin/python training/tests/test_jammer_dataset.py
training/.venv/bin/python training/tests/verify_artifacts.py
```

Dataset mặc định cân bằng 5 lớp: 20.000 mẫu train, 5.000 validation và 5.000
calibration. Tín hiệu hợp lệ được lấy ngẫu nhiên từ BPSK, QPSK, 16-QAM,
Wi-Fi/OFDM-like và Bluetooth/FHSS-like; jammer gồm tone, sweep và barrage.
Các waveform Wi-Fi/Bluetooth chỉ là mô phỏng lớp vật lý đơn giản.

Kết quả đã lưu trên tập validation tổng hợp: float 93,74%, INT8 92,58%, độ
đồng thuận dự đoán 96,78%. Không dùng các con số này để khẳng định hiệu năng
trên thiết bị RF thật.
