// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_core_sva.sv
// Description    : Core-level SVA checker (bound to rv32im_core, never inline):
//                  PC always valid (known, word aligned, reset value, follows
//                  next_pc, next_pc is one of the legal targets), no X/unknown
//                  on committed state, rd write never reports x0, memory
//                  accesses aligned with legal strobes.
//                  Failures are reported as UVM errors so they fail the test.
// Ports          : clk, rst_n                      (in) clock / reset
//                  pc, next_pc, pc_plus4, imm      (in) PC datapath
//                  alu_y                           (in) ALU result (JALR target)
//                  jal, jalr, branch, br_taken     (in) control-flow decode
//                  dmem_we, dmem_re, dmem_wstrb    (in) data memory controls
//                  ls_misaligned                   (in) LSU misalignment flag
//                  commit_*                        (in) commit port
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_core_sva
  import uvm_pkg::*;
#(
  parameter logic [31:0] RESET_PC = 32'h0
) (
  input logic        clk,
  input logic        rst_n,
  input logic [31:0] pc,
  input logic [31:0] next_pc,
  input logic [31:0] pc_plus4,
  input logic [31:0] imm,
  input logic [31:0] alu_y,
  input logic        jal,
  input logic        jalr,
  input logic        branch,
  input logic        br_taken,
  input logic        dmem_we,
  input logic        dmem_re,
  input logic [3:0]  dmem_wstrb,
  input logic        ls_misaligned,
  input logic        commit_valid,
  input logic [31:0] commit_pc,
  input logic [31:0] commit_insn,
  input logic [31:0] commit_next_pc,
  input logic        commit_rd_we,
  input logic [4:0]  commit_rd,
  input logic [31:0] commit_rd_wdata,
  input logic        commit_mem_we,
  input logic        commit_mem_re,
  input logic [31:0] commit_mem_addr,
  input logic [31:0] commit_mem_wdata,
  input logic [3:0]  commit_mem_wstrb
);
  `include "uvm_macros.svh"

  default clocking cb @(posedge clk); endclocking

  // ---------------- PC always valid ----------------
  a_pc_known:   assert property (disable iff (rst_n !== 1'b1) !$isunknown(pc))
    else `uvm_error("SVA", $sformatf("PC is unknown: %h", pc))

  a_pc_aligned: assert property (disable iff (rst_n !== 1'b1) pc[1:0] == 2'b00)
    else `uvm_error("SVA", $sformatf("PC not word aligned: %h", pc))

  a_pc_follows_next: assert property (disable iff (rst_n !== 1'b1) rst_n |=> pc == $past(next_pc))
    else `uvm_error("SVA", "PC did not take the previous next_pc")

  a_next_pc_sequential: assert property (disable iff (rst_n !== 1'b1) !jal && !jalr && !(branch && br_taken) |-> next_pc == pc_plus4)
    else `uvm_error("SVA", $sformatf("non-control instruction changed flow: pc=%h next=%h", pc, next_pc))

  a_next_pc_target: assert property (disable iff (rst_n !== 1'b1) (jal || (branch && br_taken)) |-> next_pc == pc + imm)
    else `uvm_error("SVA", $sformatf("branch/JAL target wrong: pc=%h next=%h", pc, next_pc))

  a_next_pc_jalr: assert property (disable iff (rst_n !== 1'b1) jalr |-> next_pc == {alu_y[31:1], 1'b0})
    else `uvm_error("SVA", $sformatf("JALR target wrong: next=%h", next_pc))

  // Reset value (checked while reset is asserted, so not disabled by reset)
  a_pc_reset: assert property ((rst_n === 1'b0) |-> pc == RESET_PC)
    else `uvm_error("SVA", "PC is not RESET_PC during reset")

  // ---------------- no X on committed state ----------------
  a_commit_known: assert property (disable iff (rst_n !== 1'b1) commit_valid |->
      !$isunknown({commit_pc, commit_insn, commit_next_pc, commit_rd_we, commit_mem_we, commit_mem_re}))
    else `uvm_error("SVA", "X/Z on commit control")

  a_commit_rd_known: assert property (disable iff (rst_n !== 1'b1) commit_rd_we |-> !$isunknown({commit_rd, commit_rd_wdata}))
    else `uvm_error("SVA", "X/Z on committed register write")

  a_commit_store_known: assert property (disable iff (rst_n !== 1'b1) commit_mem_we |->
      !$isunknown({commit_mem_addr, commit_mem_wdata, commit_mem_wstrb}))
    else `uvm_error("SVA", "X/Z on committed store")

  a_commit_load_addr_known: assert property (disable iff (rst_n !== 1'b1) commit_mem_re |-> !$isunknown(commit_mem_addr))
    else `uvm_error("SVA", "X/Z on load address")

  // ---------------- x0 / memory ----------------
  a_commit_no_x0_write: assert property (disable iff (rst_n !== 1'b1) commit_rd_we |-> commit_rd != 5'd0)
    else `uvm_error("SVA", "commit reports a write to x0")

  a_mem_aligned: assert property (disable iff (rst_n !== 1'b1) (dmem_we || dmem_re) |-> !ls_misaligned)
    else `uvm_error("SVA", "misaligned data memory access")

  a_store_strobe_legal: assert property (dmem_we |->
      dmem_wstrb inside {4'b0001, 4'b0010, 4'b0100, 4'b1000, 4'b0011, 4'b1100, 4'b1111})
    else `uvm_error("SVA", $sformatf("illegal store strobe %b", dmem_wstrb))

  a_no_load_and_store: assert property (disable iff (rst_n !== 1'b1) !(dmem_we && dmem_re))
    else `uvm_error("SVA", "load and store in the same cycle")

  // ---------------- covers ----------------
  c_branch_taken:   cover property (disable iff (rst_n !== 1'b1) branch && br_taken);
  c_branch_not:     cover property (disable iff (rst_n !== 1'b1) branch && !br_taken);
  c_jalr:           cover property (disable iff (rst_n !== 1'b1) jalr);

endmodule
