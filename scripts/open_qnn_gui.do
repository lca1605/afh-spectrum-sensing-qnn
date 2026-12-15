transcript on

if {[file exists work]} {
  vdel -lib work -all
}

vlib work
vmap work work
vlog rtl/qnn/qnn_int8_core.v
vlog tb/tb_qnn_int8_core.v
vsim -voptargs=+acc work.tb_qnn_int8_core
add wave sim:/tb_qnn_int8_core/clk
add wave sim:/tb_qnn_int8_core/reset
add wave sim:/tb_qnn_int8_core/frame_valid_i
add wave sim:/tb_qnn_int8_core/busy_o
add wave sim:/tb_qnn_int8_core/done_o
add wave -radix unsigned sim:/tb_qnn_int8_core/class_o
add wave -radix decimal sim:/tb_qnn_int8_core/scores_o
add wave -radix unsigned sim:/tb_qnn_int8_core/latency_cycles_o
add wave -radix unsigned sim:/tb_qnn_int8_core/dut/state
add wave -radix unsigned sim:/tb_qnn_int8_core/dut/load_index
add wave -radix unsigned sim:/tb_qnn_int8_core/dut/conv1_channel
add wave -radix unsigned sim:/tb_qnn_int8_core/dut/conv1_position
add wave -radix unsigned sim:/tb_qnn_int8_core/dut/conv2_channel
add wave -radix unsigned sim:/tb_qnn_int8_core/dut/conv2_position
add wave -radix unsigned sim:/tb_qnn_int8_core/dut/fc_class
add wave -radix unsigned sim:/tb_qnn_int8_core/dut/fc_index
view wave
run -all
wave zoom full
