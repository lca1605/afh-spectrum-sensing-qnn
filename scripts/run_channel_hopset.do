transcript on

if {[file exists work_channel_hopset]} {
  vdel -lib work_channel_hopset -all
}
vlib work_channel_hopset
vmap work work_channel_hopset

vlog rtl/hopset_manager.v
vlog rtl/channel_quality_mapper.v
vlog rtl/channel_hopset_top.v
vlog tb/tb_channel_hopset_top.v

vsim -voptargs=+acc work.tb_channel_hopset_top
onfinish stop
run -all
quit -sim

vlog rtl/complex_power.v
vlog rtl/log2_floor.v
vlog rtl/affine_quantizer.v
vlog rtl/qnn_preprocess_top.v
vlog rtl/feature_frame_buffer.v
vlog rtl/qnn_frontend_top.v
vlog rtl/qnn_int8_core.v
vlog rtl/afh_qnn_top.v
vlog rtl/afh_adaptive_top.v
vlog tb/tb_afh_adaptive_top.v

vsim -voptargs=+acc work.tb_afh_adaptive_top
onfinish stop
run -all
quit -sim

# Do not leave the project's default work mapping pointed at a temporary lib.
vmap work work
