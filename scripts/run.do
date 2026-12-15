transcript on

if {[file exists work]} {
  vdel -lib work -all
}

vlib work
vmap work work
vlog rtl/complex_power.v
vlog rtl/log2_floor.v
vlog rtl/affine_quantizer.v
vlog rtl/qnn_preprocess_top.v
vlog rtl/feature_frame_buffer.v
vlog rtl/qnn_frontend_top.v
vlog rtl/qnn_int8_core.v
vlog rtl/afh_qnn_top.v
vlog rtl/iq_test_generator.v
vlog rtl/iq_input_framer.v
vlog rtl/iq_frontend_top.v
vlog rtl/fft256_fixed.v
vlog rtl/hopset_manager.v
vlog rtl/channel_quality_mapper.v
vlog rtl/channel_hopset_top.v
vlog rtl/afh_adaptive_top.v
vlog rtl/afh_full_top.v
vlog tb/tb_qnn_preprocess.v
vlog tb/tb_feature_frame_buffer.v
vlog tb/tb_feature_frame_buffer_256.v
vlog tb/tb_qnn_frontend.v
vlog tb/tb_qnn_int8_core.v
vlog tb/tb_qnn_parallelism.v
vlog tb/tb_afh_qnn_top.v
vlog tb/tb_iq_frontend.v
vlog tb/tb_hopset_manager.v
vlog tb/tb_hopset_map_priority.v
vlog tb/tb_channel_hopset_top.v
vlog tb/tb_afh_adaptive_top.v
vlog tb/tb_fft256_fixed.v
vlog tb/tb_afh_full_top.v

vsim -voptargs=+acc work.tb_qnn_preprocess
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_feature_frame_buffer
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_feature_frame_buffer_256
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_qnn_frontend
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_iq_frontend
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_qnn_int8_core
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_qnn_parallelism
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_afh_qnn_top
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_hopset_manager
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_hopset_map_priority
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_channel_hopset_top
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_afh_adaptive_top
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_fft256_fixed
onfinish stop
run -all
quit -sim

vsim -voptargs=+acc work.tb_afh_full_top
onfinish stop
run -all
quit -sim
