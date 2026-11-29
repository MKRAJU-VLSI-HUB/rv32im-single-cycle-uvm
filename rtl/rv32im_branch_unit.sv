// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_branch_unit.sv
// Description    : Branch comparator. Evaluates BEQ/BNE/BLT/BGE/BLTU/BGEU
//                  conditions from funct3 and the two source operands.
// Ports          : funct3 (in)  branch type (insn[14:12])
//                  rs1    (in)  source operand 1
//                  rs2    (in)  source operand 2
//                  taken  (out) branch condition is true
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_branch_unit (
  input  logic [2:0]  funct3,
  input  logic [31:0] rs1,
  input  logic [31:0] rs2,
  output logic        taken
);

  always_comb begin
    case (funct3)
      3'b000:  taken = (rs1 == rs2);                     // BEQ
      3'b001:  taken = (rs1 != rs2);                     // BNE
      3'b100:  taken = ($signed(rs1) <  $signed(rs2));   // BLT
      3'b101:  taken = ($signed(rs1) >= $signed(rs2));   // BGE
      3'b110:  taken = (rs1 <  rs2);                     // BLTU
      3'b111:  taken = (rs1 >= rs2);                     // BGEU
      default: taken = 1'b0;
    endcase
  end

endmodule
