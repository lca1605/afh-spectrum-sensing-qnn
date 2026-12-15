transcript on

if {[file exists work]} {
  vdel -lib work -all
}

vlib work
vmap work work
vlog rtl/iq_test_generator.v
vlog rtl/iq_input_framer.v
vlog rtl/iq_frontend_top.v
vlog tb/tb_iq_frontend.v
vsim -voptargs=+acc work.tb_iq_frontend
add wave -r sim:/tb_iq_frontend/*
view wave
run -all
wave zoom full
