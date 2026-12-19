# AFH Spectrum Sensing QNN bằng Verilog

Dự án mô phỏng một pipeline cảm nhận phổ cho hệ thống nhảy tần thích nghi
(Adaptive Frequency Hopping - AFH). Dữ liệu phổ sau FFT được chuyển thành 256
feature INT8 để:

- phân loại trạng thái phổ bằng CNN lượng tử hóa 5 lớp;
- đánh giá chất lượng 16 kênh và tự động cập nhật hopset.

Repository chỉ duy trì một cấu hình hoạt động: 256 mẫu I/Q, CNN INT8 5 lớp
và 16 kênh hopset. `afh_full_top` nối trực tiếp đầu vào I/Q, FFT, QNN, đánh
giá kênh và xuất chỉ số kênh kế tiếp; mạch RF/PLL vật lý nằm ngoài RTL này.

## Kiến trúc hiện tại

```text
I/Q ngoài hoặc bộ tạo I/Q
    -> đóng frame 256 mẫu I/Q
    -> FFT radix-2 fixed-point 256 điểm
    -> power = Re^2 + Im^2
    -> log = floor(log2(power))
    -> feature = saturate((log - 16) * 4) [signed INT8]
    -> một frame gồm 256 feature
         |-> CNN INT8 -> 5 score -> class 0..4
         `-> chia 16 kênh -> đánh giá nền -> QNN hop policy -> hopset
```

`iq_frontend_top` chọn I/Q ngoài hoặc bộ tạo thử. `fft256_fixed` tính FFT không
chuẩn hóa giống dataset Python và saturation về INT16. `afh_full_top` nối các
khối
này với `afh_adaptive_top`, sau đó cấp chung feature cho hai nhánh QNN và
hopset. Hai phần này chạy song song, không phải QNN xử lý xong rồi
mới đánh giá kênh. `channel_quality_mapper` vẫn tạo candidate map bằng
noise floor, margin và hysteresis. Sau đó `hop_policy` dùng `class_o` của QNN
để mở rộng vùng loại kênh: `free/normal` giữ nguyên, `tone` loại thêm một
kênh lân cận, `sweep` thêm hai kênh và `barrage` thêm ba kênh về mỗi phía.
Map cuối chỉ được chốt khi candidate map và `qnn_done_o` của cùng frame đã
sẵn sàng.

## Ánh xạ dữ liệu mặc định

| Bước | Dữ liệu vào | Dữ liệu ra |
|---|---:|---:|
| Gom I/Q | từng cặp `I,Q`, mỗi số 16 bit | một frame 256 cặp I/Q |
| FFT RTL | 256 cặp I/Q | 256 cặp `fft_re,fft_im`, mỗi số 16 bit |
| Tiền xử lý | một cặp FFT hợp lệ/clock | một feature signed INT8/clock, trễ 3 clock |
| Bộ gom | 256 feature INT8 | bus 2048 bit; feature 0 ở `frame[7:0]` |
| QNN | một frame 256 feature | 5 score signed INT8 và class 0..4 |
| Đánh giá kênh | 256 feature | 16 mức kênh và candidate map 16 bit |
| QNN hop policy | candidate map + class QNN | final map 16 bit theo loại nhiễu |
| Hopset manager | bản đồ enable và yêu cầu hop | chỉ số kênh tiếp theo 0..15 |

Cấu hình RTL và bộ trọng số hiện tại được tạo riêng cho:

- `FEATURE_COUNT = 256`;
- `CHANNEL_COUNT = 16`;
- `BINS_PER_CHANNEL = 16`;
- `CLASS_COUNT = 5`;
- `FC_LANES = 8`.

Luôn phải bảo đảm
`FEATURE_COUNT = CHANNEL_COUNT * BINS_PER_CHANNEL`. ROM trọng số hiện cố định
cho 256 feature và 5 class; không nên đổi `FEATURE_COUNT` hoặc `CLASS_COUNT` nếu
chưa train lại và xuất lại toàn bộ trọng số.

## Năm nhãn QNN

| Class | Nhãn | Ý nghĩa |
|---:|---|---|
| 0 | `free` | chỉ có nhiễu nền |
| 1 | `normal` | giao tiếp bình thường, không có jammer |
| 2 | `tone` | jammer một tần số hẹp |
| 3 | `sweep` | jammer quét tần số |
| 4 | `barrage` | jammer phủ một dải tần |

Dữ liệu train là dữ liệu tổng hợp. Tín hiệu giao tiếp giả lập gồm BPSK, QPSK,
16QAM, WiFi/OFDM-like và Bluetooth/FHSS-like. Kết quả trong
`training/artifacts/afh5_float_vs_int8.json` trên 5.000 mẫu đánh giá tổng hợp:

| Mô hình | Accuracy |
|---|---:|
| Float | 93,74% |
| INT8 | 92,58% |

Hai mô hình đồng ý 96,78% dự đoán; accuracy INT8 thấp hơn 1,16 điểm phần trăm.
Các con số này chưa chứng minh hiệu năng trên tín hiệu RF thật.

## CNN INT8 trong RTL

```text
256 input
 -> Conv1D 1->16, kernel 3, ReLU
 -> Conv1D 16->32, kernel 3, ReLU
 -> flatten 8192
 -> fully connected 8192->5
 -> argmax
```

Trọng số và bias nằm trong `rtl/weights/*.mem`. Hệ số lượng tử hóa Q30 nằm tại
`rtl/weights/afh5_quant_params.vh`.

Lớp fully connected dùng `FC_LANES=8`, cộng tám phép nhân INT8 mỗi clock. Kết
quả mô phỏng cho thấy cấu hình này bit-chính-xác với bản một lane và giảm độ trễ
QNN từ 53.504 xuống 17.664 clock.

| Tầng | `FC_LANES=1` | `FC_LANES=8` |
|---|---:|---:|
| Nạp và chuẩn hóa input | 256 clock | 256 clock |
| Conv1 | 4.096 clock | 4.096 clock |
| Conv2 | 8.192 clock | 8.192 clock |
| Fully connected | 40.960 clock | 5.120 clock |
| **Tổng QNN** | **53.504 clock** | **17.664 clock** |

Ở 100 MHz, 17.664 clock tương đương khoảng 176,64 microsecond, chưa tính FFT và
tạo feature. Đây là độ trễ mô phỏng theo số clock, chưa phải kết quả timing sau
synthesis. Con số khoảng 59 bộ nhân INT8 cũng chỉ là đếm theo cấu trúc RTL, chưa
phải số DSP thực tế trên FPGA.

Core chỉ nhận frame mới khi `qnn_busy_o=0`. `afh_full_top` dùng backpressure:
`iq_ready_o` hạ xuống sau khi nhận đủ 256 mẫu và chỉ mở lại khi QNN hoàn tất, nên
không nhận rồi làm rơi frame. Muốn tăng throughput cần buffer nhiều frame hoặc
tăng mức song song của CNN.

## Đánh giá kênh và quản lý hopset

`channel_quality_mapper` chia 256 feature theo thứ tự thành 16 kênh, mỗi kênh
16 feature liên tiếp. Noise floor được ước lượng bằng trung bình của bốn kênh
yên nhất trong frame.

Với cấu hình mặc định:

- kênh bị loại sau 2 frame xấu liên tiếp;
- kênh được thêm lại sau 3 frame tốt liên tiếp;
- `BAD_MARGIN = 12` và `GOOD_MARGIN = 8` đơn vị feature;
- `hopset_manager` tránh lặp lại kênh cũ khi còn ít nhất hai kênh hợp lệ;
- hopset được báo degraded nếu còn dưới 4 kênh và báo empty nếu không còn kênh.

Thứ tự FFT bin phải đúng thứ tự tần số mong muốn. Nếu IP FFT xuất bin dạng
bit-reversed hoặc chưa FFT-shift, cần sắp xếp lại trước khi đưa vào pipeline.
Sau khi mapper hoàn tất, `hop_policy` dùng nhãn QNN để thay đổi vùng loại kênh
theo từng loại jammer. Chi tiết nằm trong `CHANNEL_HOPSET_PIPELINE.md` và
`HOPSET.md`.

## Các file chính

- `rtl/iq/iq_frontend_top.v`: chọn I/Q ngoài hoặc bộ tạo thử, đóng frame 256 mẫu.
- `rtl/fft/fft256_fixed.v`: FFT radix-2 256 điểm, Q15 twiddle, đầu ra natural order.
- `rtl/preprocess/qnn_preprocess_top.v`: tính power, log2 và affine INT8.
- `rtl/preprocess/feature_frame_buffer.v`: gom 256 feature thành một frame.
- `rtl/qnn/qnn_int8_core.v`: CNN INT8 và argmax.
- `rtl/top/afh_qnn_top.v`: pipeline QNN từ đầu ra FFT.
- `rtl/hopset/channel_quality_mapper.v`: đánh giá mức từng kênh và tạo enable map.
- `rtl/hopset/hop_policy.v`: kết hợp candidate map với class QNN để điều chỉnh vùng loại kênh.
- `rtl/hopset/hopset_manager.v`: lưu bản đồ kênh và chọn kênh nhảy tiếp theo.
- `rtl/hopset/channel_hopset_top.v`: nối mapper với hopset manager.
- `rtl/top/afh_adaptive_top.v`: top-level của toàn bộ phần sau FFT.
- `rtl/top/afh_full_top.v`: top-level số hoàn chỉnh từ I/Q tới QNN và hopset.
- `training/generate_jammer_dataset.py`: sinh dataset I/Q AFH5 cân bằng 5 lớp.
- `training/train_float.py`: train checkpoint float AFH5.
- `training/quantize_int8.py`: lượng tử checkpoint sang INT8.
- `training/export_rtl_qnn.py`: xuất trọng số, hệ số và vector test sang RTL.
- `scripts/run.do`: compile và chạy toàn bộ regression Questa.

## Chạy mô phỏng

Yêu cầu Questa/ModelSim. Đường dẫn mặc định tới `vsim` được đặt trong `Makefile`;
có thể ghi đè bằng biến `VSIM`.

```bash
make sim
```

Ví dụ dùng một bản Questa khác:

```bash
make sim VSIM=/duong/dan/toi/vsim
```

Mở waveform của QNN hoặc nguồn I/Q:

```bash
make qnn-gui
make gui
```

Chạy pipeline ML duy nhất từ tạo dataset đến xuất ROM RTL:

```bash
training/.venv/bin/python training/generate_jammer_dataset.py
training/.venv/bin/python training/train_float.py
training/.venv/bin/python training/quantize_int8.py
training/.venv/bin/python training/evaluate_quantized.py
training/.venv/bin/python training/export_rtl_qnn.py
```

Các lệnh dùng chung `training/dataset_config.json`,
`training/training_config.json`, `training/data/afh5/` và artifact `afh5_*`.

## Trạng thái kiểm chứng

Regression Questa hiện kiểm tra:

- power, log2, lượng tử INT8 và saturation;
- gom 256 feature đúng thứ tự, kể cả khi `valid` có khoảng trống;
- framing I/Q, stall, bộ tạo thử và đầu vào I/Q ngoài;
- FFT 256 điểm đúng gain/thứ tự cho DC và complex tone;
- backpressure và pipeline end-to-end từ I/Q tới QNN/hopset;
- full-top phát lại 5 frame I/Q signed 16 bit từ validation dataset, gồm đủ
  `free`, `normal`, `tone`, `sweep`, `barrage`; mỗi frame có I và Q biến thiên,
  256 FFT bin, class tham chiếu và một hop hợp lệ;
- QNN RTL khớp class và cả 5 score với vector do Python xuất cho 5 mẫu đại diện;
- core một lane và tám lane cho kết quả bit-chính-xác như nhau;
- pipeline từ FFT bin đến QNN cho đủ 5 class;
- noise floor thay đổi, loại và phục hồi kênh, map update và hop hợp lệ;
- QNN class policy mở rộng vùng loại cho `tone`, `sweep`, `barrage` và giữ
  nguyên map cho `free/normal`;
- kết nối từ FFT feature đến cập nhật hopset trong `afh_adaptive_top`.

Lần kiểm tra gần nhất bằng `make sim`: toàn bộ 14 testbench pass, compile không
có lỗi. Cảnh báo Questa duy nhất đến từ tùy chọn debug `+acc` làm tắt một số tối
ưu mô phỏng.

## Phần chưa hoàn thành hoặc chưa xác minh

- chưa synthesis, place-and-route hoặc kiểm tra timing;
- chưa có báo cáo LUT, DSP và BRAM;
- chưa chạy trên FPGA/board thật;
- chưa đánh giá bằng dataset RF đo thực tế;
- chưa đồng bộ hop sequence giữa transmitter và receiver ngoài mô phỏng;
- chưa có chính sách né riêng cho `tone`, `sweep` và `barrage`.
