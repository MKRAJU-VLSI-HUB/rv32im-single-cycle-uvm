// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_alu.sv
// Description    : Combinational ALU for RV32I plus the M extension
//                  (MUL/MULH/MULHSU/MULHU/DIV/DIVU/REM/REMU). Division follows
//                  the RISC-V spec for divide-by-zero and signed overflow.
// Ports          : op (in)  ALU operation
//                  a  (in)  operand A
//                  b  (in)  operand B
//                  y  (out) result
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_alu
  import rv32im_pkg::*;
(
  input  alu_op_t     op,
  input  logic [31:0] a,
  input  logic [31:0] b,
  output logic [31:0] y
);

  logic signed [31:0] a_s, b_s;
  logic        [4:0]  shamt;
  logic        [63:0] a_sx, b_sx, a_zx, b_zx;   // sign / zero extended to 64 bits
  logic        [63:0] prod_ss, prod_su, prod_uu;
  logic               div_by_zero, div_overflow;

  assign a_s   = a;
  assign b_s   = b;
  assign shamt = b[4:0];

  assign a_sx = {{32{a[31]}}, a};
  assign b_sx = {{32{b[31]}}, b};
  assign a_zx = {32'b0, a};
  assign b_zx = {32'b0, b};

  // 64-bit products (modulo 2^64, so sign-extended operands give the signed result)
  assign prod_ss = a_sx * b_sx;
  assign prod_su = a_sx * b_zx;
  assign prod_uu = a_zx * b_zx;

  assign div_by_zero  = (b == 32'b0);
  assign div_overflow = (a == 32'h8000_0000) && (b == 32'hFFFF_FFFF);

  always_comb begin
    case (op)
      ALU_ADD:    y = a + b;
      ALU_SUB:    y = a - b;
      ALU_SLL:    y = a << shamt;
      ALU_SLT:    y = (a_s < b_s) ? 32'd1 : 32'd0;
      ALU_SLTU:   y = (a < b)     ? 32'd1 : 32'd0;
      ALU_XOR:    y = a ^ b;
      ALU_SRL:    y = a >> shamt;
      ALU_SRA:    y = a_s >>> shamt;
      ALU_OR:     y = a | b;
      ALU_AND:    y = a & b;
      ALU_PASSB:  y = b;
      ALU_MUL:    y = prod_uu[31:0];
      ALU_MULH:   y = prod_ss[63:32];
      ALU_MULHSU: y = prod_su[63:32];
      ALU_MULHU:  y = prod_uu[63:32];
      ALU_DIV: begin
        if      (div_by_zero)  y = 32'hFFFF_FFFF;
        else if (div_overflow) y = 32'h8000_0000;
        else                   y = a_s / b_s;
      end
      ALU_DIVU: begin
        if (div_by_zero) y = 32'hFFFF_FFFF;
        else             y = a / b;
      end
      ALU_REM: begin
        if      (div_by_zero)  y = a;
        else if (div_overflow) y = 32'b0;
        else                   y = a_s % b_s;
      end
      ALU_REMU: begin
        if (div_by_zero) y = a;
        else             y = a % b;
      end
      default:    y = 32'b0;
    endcase
  end

endmodule
