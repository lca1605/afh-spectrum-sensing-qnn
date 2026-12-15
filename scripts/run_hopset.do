transcript on

if {[file exists work_hopset]} {
  vdel -lib work_hopset -all
}

vlib work_hopset
vmap work work_hopset
vlog rtl/hopset_manager.v
vlog tb/tb_hopset_manager.v

vsim -voptargs=+acc work.tb_hopset_manager
onfinish stop
run -all
quit -sim
