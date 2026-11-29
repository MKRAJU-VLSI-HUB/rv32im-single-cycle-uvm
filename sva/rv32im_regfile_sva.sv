// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_regfile_sva.sv
// Description    : Register-file SVA checker (bound to rv32im_regfile):
//                  x0 is never written and always reads zero, a write to a
//                  non-zero register lands with the written value, write data
//                  and read data are never unknown.
// Ports          : clk, rst_n     (in) clock / reset
//                  we, waddr      (in) write enable / address
//                  wdata          (in) write data
//                  x0_value       (in) stored value of register x0
//                  raddr1, rdata1 (in) read port 1
//                  raddr2, rdata2 (in) read port 2
//                  regs_flat      (in) all 32 stored register values
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_regfile_sva
  import uvm_pkg::*;
(
  input logic        clk,
  input logic        rst_n,
  input logic        we,
  input logic [4:0]  waddr,
  input logic [31:0] wdata,
  input logic [31:0] x0_value,
  input logic [4:0]  raddr1,
  input logic [31:0] rdata1,
  input logic [4:0]  raddr2,
  input logic [31:0] rdata2,
  input logic [31:0] regs_flat [0:31]
);
  `include "uvm_macros.svh"

  default clocking cb @(posedge clk); endclocking

  a_x0_always_zero: assert property (disable iff (rst_n !== 1'b1) x0_value == 32'h0)
    else `uvm_error("SVA", $sformatf("x0 holds %h", x0_value))

  a_x0_write_ignored: assert property (disable iff (rst_n !== 1'b1) we && waddr == 5'd0 |=> x0_value == 32'h0)
    else `uvm_error("SVA", "write to x0 changed x0")

  a_write_lands: assert property (disable iff (rst_n !== 1'b1) we && waddr != 5'd0 |=> regs_flat[$past(waddr)] == $past(wdata))
    else `uvm_error("SVA", "register write did not land")

  a_read_x0_zero1: assert property (disable iff (rst_n !== 1'b1) raddr1 == 5'd0 |-> rdata1 == 32'h0)
    else `uvm_error("SVA", "read of x0 (port 1) is non-zero")

  a_read_x0_zero2: assert property (disable iff (rst_n !== 1'b1) raddr2 == 5'd0 |-> rdata2 == 32'h0)
    else `uvm_error("SVA", "read of x0 (port 2) is non-zero")

  a_wdata_known: assert property (disable iff (rst_n !== 1'b1) we |-> !$isunknown(wdata))
    else `uvm_error("SVA", "register write data unknown")

  a_rdata_known: assert property (disable iff (rst_n !== 1'b1) !$isunknown(rdata1) && !$isunknown(rdata2))
    else `uvm_error("SVA", "register read data unknown")

  c_x0_write_attempt: cover property (disable iff (rst_n !== 1'b1) we && waddr == 5'd0);

endmodule
