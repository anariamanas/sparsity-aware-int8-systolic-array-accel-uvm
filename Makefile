VERILATOR ?= verilator
N ?= 4
PE = rtl/processing_element/pe_sparse.v
RTL = $(PE) rtl/systolic_array/delay_line.v rtl/systolic_array/systolic_array.v
FLAGS = --binary --timing --assert --trace --timescale 1ns/1ps -DUSE_SVA --output-split 0
.PHONY: test init python lint pe array demo icarus
test: python lint pe array reset-test
init:
	mkdir -p build results/simulation
python:
	python3 -m unittest discover -s scripts -v
lint:
	$(VERILATOR) --lint-only --language 1364-2001 --top-module systolic_array -GN=$(N) $(RTL)
pe: init
	$(VERILATOR) $(FLAGS) --top-module pe_sparse_tb --Mdir build/pe tb/pe_sparse_tb.sv sva/accelerator/pe_sparse_sva.sv $(PE)
	build/pe/Vpe_sparse_tb
array demo: init
	python3 scripts/vectors.py $(N)
	$(VERILATOR) $(FLAGS) --top-module array_tb -GN=$(N) --Mdir build/grid$(N) tb/array_tb.sv $(RTL) sva/accelerator/systolic_array_sva.sv
	build/grid$(N)/Varray_tb $(if $(filter demo,$@),+demo +wave)
icarus: init
	python3 scripts/vectors.py $(N)
	iverilog -g2001 -s systolic_array -o build/rtl $(RTL)
	iverilog -g2012 -s array_tb -Parray_tb.N=$(N) -o build/grid tb/array_tb.sv $(RTL)
	vvp build/grid

# Separate builds keep tracing out of normal regression and demo targets.
.PHONY: coverage
coverage: init
	python3 scripts/vectors.py $(N)
	$(VERILATOR) $(FLAGS) --top-module array_tb -GN=$(N) --Mdir build/cov_array$(N) tb/array_tb.sv $(RTL) sva/accelerator/systolic_array_sva.sv tb/coverage/array_trace.sv
	build/cov_array$(N)/Varray_tb +events=build/array$(N).events
	$(VERILATOR) $(FLAGS) --top-module reset_tb -GN=$(N) --Mdir build/cov_reset$(N) tb/reset_tb.sv $(RTL) sva/accelerator/systolic_array_sva.sv tb/coverage/array_trace.sv
	build/cov_reset$(N)/Vreset_tb +events=build/reset$(N).events
	python3 scripts/array_coverage.py $(N)

.PHONY: reset-test
reset-test: init
	$(VERILATOR) $(FLAGS) --top-module reset_tb -GN=$(N) --Mdir build/reset$(N) tb/reset_tb.sv $(RTL) sva/accelerator/systolic_array_sva.sv
	build/reset$(N)/Vreset_tb

.PHONY: pe-exhaustive

pe-exhaustive: init
	iverilog -g2012 -Wall -s pe_exhaustive_tb -o build/pe_exhaustive.vvp tb/pe_exhaustive_tb.sv $(PE)
	vvp build/pe_exhaustive.vvp
