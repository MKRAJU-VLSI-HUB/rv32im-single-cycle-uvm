# =============================================================================
# Author         : Magupalli Kamaraju
# File Name      : run.do
# Description    : Questa GUI/console script. From the repository root:
#                    vsim -do "set TEST rv_branch_test; do sim/questa/run.do"
#                  Compiles, loads tb_top + bind module, adds key waves,
#                  runs the test and prints the covergroup report.
# Ports          : None (script)
# Testbench Name : tb_top
# Simulator      : Questa
# =============================================================================
if {![info exists TEST]} { set TEST rv_regression_test }
if {![info exists SEED]} { set SEED 1 }

vlib work
vlog -sv -timescale 1ns/1ps -L mtiUvm +incdir+tb -f sim/files.f
vsim -L mtiUvm -sv_seed $SEED +UVM_TESTNAME=$TEST tb_top rv32im_bind

add wave -divider core
add wave sim:/tb_top/dut/clk sim:/tb_top/dut/rst_n
add wave -hex sim:/tb_top/dut/pc sim:/tb_top/dut/insn sim:/tb_top/dut/next_pc
add wave sim:/tb_top/dut/alu_op
add wave -hex sim:/tb_top/dut/alu_a sim:/tb_top/dut/alu_b sim:/tb_top/dut/alu_y
add wave -divider commit
add wave sim:/tb_top/dut/commit_rd_we
add wave -unsigned sim:/tb_top/dut/commit_rd
add wave -hex sim:/tb_top/dut/commit_rd_wdata
add wave sim:/tb_top/dut/dmem_we sim:/tb_top/dut/dmem_re
add wave -hex sim:/tb_top/dut/dmem_addr sim:/tb_top/dut/dmem_wdata
add wave sim:/tb_top/dut/dmem_wstrb

run -all
coverage report -cvg -details
