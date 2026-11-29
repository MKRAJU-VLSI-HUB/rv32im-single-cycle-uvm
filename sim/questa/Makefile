# =============================================================================
# Author         : Magupalli Kamaraju
# File Name      : Makefile
# Description    : Questa flow. Run from the repository root:
#                    make -f sim/questa/Makefile compile
#                    make -f sim/questa/Makefile run TEST=rv_random_test SEED=7
#                    make -f sim/questa/Makefile regress
#                  Each run writes reports/logs/<test>.log and a covergroup
#                  report reports/coverage/<test>_cov.txt.
# Ports          : None (build script)
# Testbench Name : tb_top
# Simulator      : Questa
# =============================================================================
TEST  ?= rv_regression_test
SEED  ?= 1
TESTS  = rv_x0_test rv_signed_boundary_test rv_overflow_test rv_branch_test \
         rv_jump_test rv_ldst_align_test rv_imm_sext_test rv_operand_corner_test \
         rv_system_test rv_random_test rv_regression_test

VLOG_FLAGS = -sv -timescale 1ns/1ps -L mtiUvm +incdir+tb
VSIM_FLAGS = -c -L mtiUvm -sv_seed $(SEED) +UVM_TESTNAME=$(TEST)

.PHONY: compile run regress clean

compile:
	vlib work
	vlog $(VLOG_FLAGS) -f sim/files.f

run: compile
	mkdir -p reports/logs reports/coverage
	vsim $(VSIM_FLAGS) tb_top rv32im_bind -l reports/logs/$(TEST).log \
	  -do "run -all; coverage report -cvg -details -file reports/coverage/$(TEST)_cov.txt; quit -f"

regress: compile
	mkdir -p reports/logs reports/coverage
	@for t in $(TESTS); do \
	  vsim -c -L mtiUvm -sv_seed $(SEED) +UVM_TESTNAME=$$t tb_top rv32im_bind \
	    -l reports/logs/$$t.log \
	    -do "run -all; coverage report -cvg -details -file reports/coverage/$${t}_cov.txt; quit -f" > /dev/null; \
	  if grep -q "TEST PASSED" reports/logs/$$t.log; then echo "PASS  $$t"; else echo "FAIL  $$t"; fi; \
	done

clean:
	rm -rf work transcript vsim.wlf waves.vcd
