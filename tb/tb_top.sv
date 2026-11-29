// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : tb_top.sv
// Description    : Top-level testbench module. Generates the clock,
//                  instantiates the interface and the single-cycle RV32IM
//                  core, mirrors the DUT register file into the interface,
//                  registers the virtual interface with UVM and starts the
//                  test selected by +UVM_TESTNAME. SVA checkers are attached
//                  through sva/rv32im_bind.sv.
// Ports          : None (top module)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
`timescale 1ns/1ps

module tb_top;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import rv_tb_pkg::*;

  logic clk = 1'b0;
  always #5 clk = ~clk;          // 100 MHz

  rv_if vif (.clk(clk));

  rv32im_core #(.RESET_PC(32'h0)) dut (
    .clk              (clk),
    .rst_n            (vif.rst_n),
    .imem_addr        (vif.imem_addr),
    .imem_rdata       (vif.imem_rdata),
    .dmem_addr        (vif.dmem_addr),
    .dmem_wdata       (vif.dmem_wdata),
    .dmem_wstrb       (vif.dmem_wstrb),
    .dmem_we          (vif.dmem_we),
    .dmem_re          (vif.dmem_re),
    .dmem_rdata       (vif.dmem_rdata),
    .commit_valid     (vif.commit_valid),
    .commit_pc        (vif.commit_pc),
    .commit_insn      (vif.commit_insn),
    .commit_next_pc   (vif.commit_next_pc),
    .commit_rd_we     (vif.commit_rd_we),
    .commit_rd        (vif.commit_rd),
    .commit_rd_wdata  (vif.commit_rd_wdata),
    .commit_rs1_rdata (vif.commit_rs1_rdata),
    .commit_rs2_rdata (vif.commit_rs2_rdata),
    .commit_mem_we    (vif.commit_mem_we),
    .commit_mem_re    (vif.commit_mem_re),
    .commit_mem_addr  (vif.commit_mem_addr),
    .commit_mem_wdata (vif.commit_mem_wdata),
    .commit_mem_wstrb (vif.commit_mem_wstrb)
  );

  // Register-file mirror for the end-of-program state check
  for (genvar g = 0; g < 32; g++) begin : g_rf_mirror
    assign vif.rf[g] = dut.u_rf.regs[g];
  end

  initial begin
    uvm_config_db#(virtual rv_if)::set(null, "*", "vif", vif);
    run_test();
  end

  // Optional waveform dump: +WAVES
  initial begin
    if ($test$plusargs("WAVES")) begin
      $dumpfile("waves.vcd");
      $dumpvars(0, tb_top);
    end
  end
endmodule
