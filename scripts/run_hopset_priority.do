transcript on
if {[file exists work_hopset_priority]} {
  vdel -lib work_hopset_priority -all
}
vlib work_hopset_priority
vmap work work_hopset_priority
vlog rtl/hopset_manager.v
vlog tb/tb_hopset_map_priority.v
vsim -voptargs=+acc work.tb_hopset_map_priority
onfinish stop
run -all
quit -sim
