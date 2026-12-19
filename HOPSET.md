# Hopset manager

`rtl/hopset/hopset_manager.v` quản lý danh sách kênh nhảy sau khi map đã được
điều chỉnh bởi QNN policy. Khối chính sách nạp
`channel_enable_map_i`; bit `n = 1` nghĩa là kênh `n` được phép sử dụng.

## Giao diện dữ liệu

| Tín hiệu | Ý nghĩa |
|---|---|
| `map_valid_i` | Nạp bản đồ hopset mới |
| `channel_enable_map_i` | Một bit cho mỗi kênh; `1` là được phép dùng |
| `seed_valid_i`, `seed_i` | Nạp seed chung giữa transmitter và receiver |
| `hop_request_i` | Yêu cầu chọn kênh kế tiếp |
| `hop_valid_o`, `hop_channel_o` | Kênh kế tiếp hợp lệ |
| `active_map_o`, `active_count_o` | Hopset hiện tại và số kênh hoạt động |
| `hopset_degraded_o` | Số kênh thấp hơn `MIN_ACTIVE_CHANNELS` |
| `hopset_empty_o` | Không còn kênh nào; manager không phát hop hợp lệ |

Manager tránh lặp kênh liên tiếp khi có ít nhất hai kênh hoạt động. Nó không
tự bật lại một kênh đã bị tắt chỉ để đạt số lượng tối thiểu. Mặc định có 16
kênh, tối thiểu 4 kênh và LFSR/seed 16 bit.

`rtl/hopset/hop_policy.v` là module chính sách riêng. Nó giữ nguyên map nền với
`free/normal`, rồi mở rộng vùng loại quanh các kênh xấu với `tone/sweep/barrage`
theo bán kính 1/2/3 kênh. `hopset_manager` không cần biết loại nhiễu và vẫn chỉ
quản lý map cuối cùng, seed và yêu cầu hop.

Chạy test cô lập:

```bash
/home/lecong1605/altera/26.3/questa_fse/linux_x86_64/vsim -c \
  -do "do scripts/run.do; quit -f"
```

Test kiểm tra reset, bản đồ nhiều kênh, tránh lặp, hopset một kênh, hopset rỗng
và phục hồi khi người dùng nạp seed bằng 0.
