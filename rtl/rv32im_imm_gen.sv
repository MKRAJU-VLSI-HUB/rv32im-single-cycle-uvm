// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_imm_gen.sv
// Description    : Immediate generator. Extracts and sign-extends the I, S, B,
//                  U and J immediates of an RV32 instruction.
// Ports          : insn     (in)  32-bit instruction
//                  imm_type (in)  immediate format select
//                  imm      (out) 32-bit sign-extended immediate
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_imm_gen
  import rv32im_pkg::*;
(
  input  logic [31:0] insn,
  input  imm_t        imm_type,
  output logic [31:0] imm
);

  always_comb begin
    case (imm_type)
      IMM_I:   imm = {{20{insn[31]}}, insn[31:20]};
      IMM_S:   imm = {{20{insn[31]}}, insn[31:25], insn[11:7]};
      IMM_B:   imm = {{19{insn[31]}}, insn[31], insn[7], insn[30:25], insn[11:8], 1'b0};
      IMM_U:   imm = {insn[31:12], 12'b0};
      IMM_J:   imm = {{11{insn[31]}}, insn[31], insn[19:12], insn[20], insn[30:21], 1'b0};
      default: imm = 32'b0;
    endcase
  end

endmodule
