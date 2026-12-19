VSIM ?= /home/lecong1605/altera/26.3/questa_fse/linux_x86_64/vsim

.PHONY: sim gui qnn-gui

sim:
	$(VSIM) -c -do "do scripts/run.do; quit -f"

gui:
	$(VSIM) -gui -do scripts/open_gui.do

qnn-gui:
	$(VSIM) -gui -do scripts/open_qnn_gui.do
