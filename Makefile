.PHONY: all test synth clean
all: test synth

test:
	mkdir -p build
	iverilog -Wall -g2012 -s tb -o build/test rtl/*.sv tb/tb.sv
	vvp build/test

YOSYS ?= yosys
synth:
	mkdir -p build
	$(YOSYS) -q -l build/synth.log -p 'read_verilog -sv rtl/*.sv; synth -top soc_top; check -assert; stat; write_json build/netlist.json'

clean:
	rm -rf build

.PHONY: figures xc7
figures: test
	python3 scripts/trace.py

xc7:
	mkdir -p build
	$(YOSYS) -q -l build/xc7.log -p 'read_verilog -sv rtl/*.sv; synth_xilinx -family xc7 -top soc_top -noiopad; check -assert; stat -tech xilinx; write_json build/xc7.json'
