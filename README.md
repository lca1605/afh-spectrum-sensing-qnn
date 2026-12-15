# AFH QNN pipeline bằng Verilog

Project nhận dữ liệu I/Q, biến phổ FFT thành 256 số INT8 và phân loại trạng thái
kênh bằng CNN đã lượng tử hóa. Toàn bộ phần sau FFT đã được nối và kiểm tra
bit-chính-xác với mô hình Python.

## Pipeline hiện tại

```text
I/Q ngoài hoặc bộ tạo I/Q
    -> đóng frame 256 mẫu I/Q
    -> [FFT 256 điểm: CHƯA CÓ TRONG RTL]
    -> power = Re^2 + Im^2
    -> log = floor(log2(power))
    -> feature = saturate((log - 16) * 4)       [signed INT8]
    -> gom 256 feature theo thứ tự tần số
    -> chuẩn hóa và CNN INT8
    -> 5 score + class có score lớn nhất
```

`iq_frontend_top` tạo luồng đầu vào cho FFT. `afh_qnn_top` nhận đầu ra của FFT và
thực hiện toàn bộ phần còn lại. Hai module chưa nối trực tiếp vì FFT 256 điểm vẫn
## Tự động đánh giá kênh và cập nhật hopset

`rtl/afh_adaptive_top.v` chia 256 feature thành 16 kênh liên tiếp, ước lượng
nhiễu nền từ bốn kênh yên nhất, loại kênh xấu sau 2 frame và thêm lại sau 3
frame tốt. Bản đồ này được nối trực tiếp vào `hopset_manager` để sinh kênh nhảy.
Chi tiết giao diện, ngưỡng và ánh xạ nằm trong `CHANNEL_HOPSET_PIPELINE.md`.

là khối cần triển khai hoặc dùng IP của FPGA.

## Ánh xạ dữ liệu

| Bước | Dữ liệu vào | Dữ liệu ra |
|---|---:|---:|
| Gom I/Q | từng cặp `I,Q`, mỗi số 16 bit | một frame 256 cặp I/Q |
| FFT ngoài | 256 cặp I/Q | 256 cặp `fft_re,fft_im`, mỗi số 16 bit |
| Tiền xử lý | một cặp FFT hợp lệ/clock | một feature signed INT8/clock, trễ 3 clock |
| Bộ gom | 256 feature INT8 | bus 2048 bit; feature 0 ở `frame[7:0]` |
| QNN | một frame 256 feature | 5 score signed INT8 và một class 0..4 |

Năm nhãn:

| Class | Ý nghĩa |
|---:|---|
| 0 | `free`: chỉ có nhiễu nền |
| 1 | `normal`: giao tiếp bình thường, không jammer |
| 2 | `tone`: jammer một tần số hẹp |
| 3 | `sweep`: jammer quét tần số |
| 4 | `barrage`: jammer phủ một dải tần |

Tín hiệu giao tiếp giả lập khi train gồm BPSK, QPSK, 16QAM, WiFi/OFDM-like và
Bluetooth/FHSS-like. Đây là dữ liệu tổng hợp, chưa phải bằng chứng hiệu năng trên
sóng RF thật.

## CNN INT8 trong RTL

`rtl/qnn_int8_core.v` khớp kiến trúc đã train:

```text
256 input
 -> Conv1D 1->16, kernel 3, ReLU
 -> Conv1D 16->32, kernel 3, ReLU
 -> flatten 8192
 -> fully connected 8192->5
 -> argmax
```

Trọng số/bias nằm trong `rtl/weights/*.mem`. Các hệ số lượng tử hóa Q30 nằm tại
`rtl/weights/afh5_quant_params.vh`. Đầu vào 256 feature được chuẩn hóa tuần tự để
không tạo 256 bộ nhân song song trong một nhịp.

Lớp fully connected dùng `FC_LANES=8`: tám phép nhân INT8 được cộng mỗi clock.
Cấu hình này giảm độ trễ QNN từ 53.504 xuống 17.664 clock, nhanh khoảng 3,03 lần,
trong khi số bộ nhân INT8 hoạt động đồng thời tăng từ khoảng 52 lên 59. Có thể
đặt `FC_LANES=1` để lấy lại kiến trúc tuần tự cũ.

| Tầng | Trước tối ưu | `FC_LANES=8` |
|---|---:|---:|
| Nạp/chuẩn hóa input | 256 clock | 256 clock |
| Conv1 | 4.096 clock | 4.096 clock |
| Conv2 | 8.192 clock | 8.192 clock |
| Fully connected | 40.960 clock | 5.120 clock |
| **Tổng QNN** | **53.504 clock** | **17.664 clock** |

Con số 59 bộ nhân INT8 là số đếm từ cấu trúc RTL, chưa phải báo cáo DSP sau
synthesis. Việc đọc tám trọng số mỗi clock cũng cần được công cụ ánh xạ vào BRAM,
LUT hoặc các bank ROM phù hợp với FPGA mục tiêu.

Ở 100 MHz, độ trễ 17.664 clock xấp xỉ 176,64 microsecond, chưa gồm thời gian FFT
và tạo feature. Core chỉ nhận
frame mới khi `qnn_busy_o=0`; `afh_qnn_top` bật `dropped_frame_o` nếu upstream gửi
frame mới khi core đang bận. Muốn xử lý liên tục tốc độ cao cần backpressure,
buffer nhiều frame hoặc kiến trúc CNN song song hơn.

## File chính

- `rtl/iq_frontend_top.v`: chọn I/Q ngoài hoặc bộ tạo thử, đóng frame 256 mẫu.
- `rtl/qnn_preprocess_top.v`: power, log2 và affine INT8.
- `rtl/feature_frame_buffer.v`: gom đúng 256 feature.
- `rtl/qnn_int8_core.v`: CNN INT8 và argmax.
- `rtl/afh_qnn_top.v`: top-level của toàn bộ phần sau FFT.
- `rtl/channel_quality_mapper.v`: đánh giá mức từng kênh và tạo enable map.
- `rtl/channel_hopset_top.v`: nối mapper với hopset manager ở miền feature.
- `rtl/afh_adaptive_top.v`: top-level hoàn chỉnh của toàn bộ phần sau FFT.
- `training/export_rtl_qnn.py`: xuất trọng số, hệ số và vector test sang RTL.
- `tb/tb_afh_qnn_top.v`: test tích hợp từ FFT bin tới nhãn QNN.

## Chạy

Chạy toàn bộ test tự kiểm tra:

```bash
cd /home/lecong1605/VHDL/afh_qnn_project
make sim
```

Mở giao diện sóng của QNN trong Questa:

```bash
make qnn-gui
```

Mở giao diện sóng của nguồn I/Q:

```bash
make gui
```

Xuất lại ROM RTL sau khi train/quantize mô hình mới:

```bash
training/.venv/bin/python training/export_rtl_qnn.py
```

## Trạng thái kiểm chứng

Questa regression hiện kiểm tra:

- công thức power/log2/INT8 và saturation;
- bộ gom 8 phần tử cũ và bộ gom mặc định đủ 256 phần tử, kể cả khi `valid` có gap;
- framing I/Q, stall và đầu vào I/Q ngoài;
- QNN RTL khớp chính xác class và cả 5 score của Python cho 5 mẫu đại diện;
- core 1-lane và 8-lane cho kết quả bit-chính-xác như nhau, với 53.504 và 17.664 clock;
- toàn pipeline sau FFT khớp Python cho đủ 5 class.
- noise floor tăng đều, loại/phục hồi kênh và hop hợp lệ được kiểm tra tự động;
- top tự động từ FFT feature tới cập nhật hopset đã được mô phỏng.

Kết quả mô phỏng: tất cả test pass, không có lỗi compile. Project chưa được chạy
synthesis/place-and-route nên chưa có số LUT/DSP/BRAM, timing thực hoặc xác nhận
chạy trên board. Khối FFT 256 điểm cũng chưa được triển khai.
