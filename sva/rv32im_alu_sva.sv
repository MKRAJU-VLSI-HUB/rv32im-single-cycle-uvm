// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_alu_sva.sv
// Description    : ALU result-property SVA checker, one property per
//                  operation. Where possible the property is stated as an
//                  arithmetic relation rather than a copy of the RTL
//                  expression (SUB: y + b == a; XOR: y ^ b == a; SRA built
//                  from a logical shift plus sign fill; DIVU: q*b <= a and
//                  a - q*b < b; DIV/REM: |r| < |b| and r has the sign of a).
//                  Helper values are computed in plain combinational logic so
//                  the properties only compare signals. Bound inside
//                  rv32im_core so it can use the core clock.
// Ports          : clk, rst_n (in) clock / reset (assertion sampling)
//                  op          (in) ALU operation
//                  a, b        (in) ALU operands
//                  y           (in) ALU result
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_alu_sva
  import uvm_pkg::*;
  import rv32im_pkg::*;
(
  input logic        clk,
  input logic        rst_n,
  input alu_op_t     op,
  input logic [31:0] a,
  input logic [31:0] b,
  input logic [31:0] y
);
  `include "uvm_macros.svh"

  default clocking cb @(posedge clk); endclocking

  // ---------------- reference helpers (combinational) ----------------
  logic [4:0]  sh;
  logic [31:0] sra_ref;
  logic [63:0] a_sx, b_sx, a_zx, b_zx, y_zx;
  logic [63:0] p_ss, p_su, p_uu, qb_u;
  logic        div0, ovf, div_rel_ok, rem_rel_ok;

  assign sh      = b[4:0];
  assign sra_ref = (a >> sh) | (a[31] ? ~(32'hFFFF_FFFF >> sh) : 32'h0);   // sign fill

  assign a_sx = {{32{a[31]}}, a};
  assign b_sx = {{32{b[31]}}, b};
  assign a_zx = {32'h0, a};
  assign b_zx = {32'h0, b};
  assign y_zx = {32'h0, y};
  assign p_ss = a_sx * b_sx;
  assign p_su = a_sx * b_zx;
  assign p_uu = a_zx * b_zx;
  assign qb_u = y_zx * b_zx;

  assign div0 = (b == 32'h0);
  assign ovf  = (a == 32'h8000_0000) && (b == 32'hFFFF_FFFF);

  // Signed division relation: a = q*b + r, |r| < |b|, r == 0 or sign(r) == sign(a)
  always_comb begin
    longint sa, sb, sq, r, abs_r, abs_b;
    sa    = $signed(a);
    sb    = $signed(b);
    sq    = $signed(y);
    r     = sa - sq * sb;
    abs_r = (r  < 0) ? -r  : r;
    abs_b = (sb < 0) ? -sb : sb;
    div_rel_ok = (sb != 0) && (abs_r < abs_b) && (r == 0 || ((r < 0) == (sa < 0)));
  end

  // Signed remainder relation: |r| < |b|, sign rule, (a - r) divisible by b
  always_comb begin
    longint sa, sb, sr, abs_r, abs_b;
    sa    = $signed(a);
    sb    = $signed(b);
    sr    = $signed(y);
    abs_r = (sr < 0) ? -sr : sr;
    abs_b = (sb < 0) ? -sb : sb;
    rem_rel_ok = (sb != 0) && (abs_r < abs_b) && (sr == 0 || ((sr < 0) == (sa < 0))) &&
                 (((sa - sr) % sb) == 0);
  end

  // ---------------- base ops ----------------
  a_add:   assert property (disable iff (rst_n !== 1'b1) op == ALU_ADD   |-> y == a + b)
    else `uvm_error("SVA_ALU", $sformatf("ADD %h+%h=%h", a, b, y))
  a_sub:   assert property (disable iff (rst_n !== 1'b1) op == ALU_SUB   |-> y + b == a)
    else `uvm_error("SVA_ALU", $sformatf("SUB %h-%h=%h", a, b, y))
  a_and:   assert property (disable iff (rst_n !== 1'b1) op == ALU_AND   |-> y == (a & b))
    else `uvm_error("SVA_ALU", "AND")
  a_or:    assert property (disable iff (rst_n !== 1'b1) op == ALU_OR    |-> y == (a | b))
    else `uvm_error("SVA_ALU", "OR")
  a_xor:   assert property (disable iff (rst_n !== 1'b1) op == ALU_XOR   |-> (y ^ b) == a)
    else `uvm_error("SVA_ALU", "XOR")
  a_sll:   assert property (disable iff (rst_n !== 1'b1) op == ALU_SLL   |-> y == (a << sh))
    else `uvm_error("SVA_ALU", "SLL")
  a_srl:   assert property (disable iff (rst_n !== 1'b1) op == ALU_SRL   |-> y == (a >> sh))
    else `uvm_error("SVA_ALU", "SRL")
  a_sra:   assert property (disable iff (rst_n !== 1'b1) op == ALU_SRA   |-> y == sra_ref)
    else `uvm_error("SVA_ALU", "SRA")
  a_slt:   assert property (disable iff (rst_n !== 1'b1) op == ALU_SLT   |-> y == {31'b0, ($signed(a) < $signed(b))})
    else `uvm_error("SVA_ALU", "SLT")
  a_sltu:  assert property (disable iff (rst_n !== 1'b1) op == ALU_SLTU  |-> y == {31'b0, (a < b)})
    else `uvm_error("SVA_ALU", "SLTU")
  a_passb: assert property (disable iff (rst_n !== 1'b1) op == ALU_PASSB |-> y == b)
    else `uvm_error("SVA_ALU", "PASSB")

  // ---------------- multiply ----------------
  a_mul:    assert property (disable iff (rst_n !== 1'b1) op == ALU_MUL    |-> y == p_ss[31:0])
    else `uvm_error("SVA_ALU", "MUL")
  a_mulh:   assert property (disable iff (rst_n !== 1'b1) op == ALU_MULH   |-> y == p_ss[63:32])
    else `uvm_error("SVA_ALU", "MULH")
  a_mulhsu: assert property (disable iff (rst_n !== 1'b1) op == ALU_MULHSU |-> y == p_su[63:32])
    else `uvm_error("SVA_ALU", "MULHSU")
  a_mulhu:  assert property (disable iff (rst_n !== 1'b1) op == ALU_MULHU  |-> y == p_uu[63:32])
    else `uvm_error("SVA_ALU", "MULHU")

  // ---------------- divide / remainder ----------------
  a_divu:     assert property (disable iff (rst_n !== 1'b1) op == ALU_DIVU && !div0 |-> (qb_u <= a_zx) && (a_zx - qb_u < b_zx))
    else `uvm_error("SVA_ALU", $sformatf("DIVU %h/%h=%h", a, b, y))
  a_remu:     assert property (disable iff (rst_n !== 1'b1) op == ALU_REMU && !div0 |-> (y < b) && (((a - y) % b) == 0))
    else `uvm_error("SVA_ALU", $sformatf("REMU %h %% %h=%h", a, b, y))
  a_div:      assert property (disable iff (rst_n !== 1'b1) op == ALU_DIV && !div0 && !ovf |-> div_rel_ok)
    else `uvm_error("SVA_ALU", $sformatf("DIV %h/%h=%h", a, b, y))
  a_rem:      assert property (disable iff (rst_n !== 1'b1) op == ALU_REM && !div0 && !ovf |-> rem_rel_ok)
    else `uvm_error("SVA_ALU", $sformatf("REM %h %% %h=%h", a, b, y))
  a_div_zero: assert property (disable iff (rst_n !== 1'b1) (op == ALU_DIV || op == ALU_DIVU) && div0 |-> y == 32'hFFFF_FFFF)
    else `uvm_error("SVA_ALU", "divide by zero must give all ones")
  a_rem_zero: assert property (disable iff (rst_n !== 1'b1) (op == ALU_REM || op == ALU_REMU) && div0 |-> y == a)
    else `uvm_error("SVA_ALU", "remainder by zero must give the dividend")
  a_div_ovf:  assert property (disable iff (rst_n !== 1'b1) op == ALU_DIV && ovf |-> y == 32'h8000_0000)
    else `uvm_error("SVA_ALU", "DIV overflow must give INT_MIN")
  a_rem_ovf:  assert property (disable iff (rst_n !== 1'b1) op == ALU_REM && ovf |-> y == 32'h0)
    else `uvm_error("SVA_ALU", "REM overflow must give 0")

  // ---------------- generic ----------------
  a_y_known: assert property (disable iff (rst_n !== 1'b1) !$isunknown({a, b}) |-> !$isunknown(y))
    else `uvm_error("SVA_ALU", "ALU result unknown with known operands")

endmodule
