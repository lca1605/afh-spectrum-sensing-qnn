transcript on

if {[file exists work]} {
  vdel -lib work -all
}

vlib work
vmap work work
vlog rtl/iq/iq_test_generator.v
vlog rtl/iq/iq_input_framer.v
vlog rtl/iq/iq_frontend_top.v
vlog tb/tb_iq_frontend.v
vsim -voptargs=+acc work.tb_iq_frontend

# Chỉ hiển thị các tín hiệu cần theo dõi trong giao diện waveform.
# Tên hiển thị được rút gọn; frame_valid/frame_index lấy từ output của DUT.
add wave -label clk           sim:/tb_iq_frontend/clk
add wave -label reset         sim:/tb_iq_frontend/reset
add wave -label use_generator sim:/tb_iq_frontend/use_generator_i
add wave -label iq_i          sim:/tb_iq_frontend/iq_i_i
add wave -label iq_q          sim:/tb_iq_frontend/iq_q_i
add wave -label iq_valid      sim:/tb_iq_frontend/iq_valid_i
add wave -label iq_ready      sim:/tb_iq_frontend/iq_ready_o
add wave -label frame_valid   sim:/tb_iq_frontend/dut/fft_valid_o
add wave -label frame_index   sim:/tb_iq_frontend/dut/fft_sample_index_o
view wave
run -all
wave zoom full
