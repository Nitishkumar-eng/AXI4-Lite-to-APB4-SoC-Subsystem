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
