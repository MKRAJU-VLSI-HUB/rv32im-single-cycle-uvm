// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_decoder.sv
// Description    : Main control decoder. Turns a 32-bit RV32IM instruction into
//                  datapath control signals. FENCE, ECALL and EBREAK retire as
//                  no-ops (no trap/CSR unit). Any unsupported encoding is flagged
//                  illegal and also retires as a no-op (no state change).
// Ports          : insn      (in)  32-bit instruction
//                  alu_op    (out) ALU operation
//                  imm_type  (out) immediate format
//                  a_sel_pc  (out) ALU operand A = PC (else rs1)
//                  b_sel_imm (out) ALU operand B = immediate (else rs2)
//                  reg_write (out) write rd
//                  mem_read  (out) load
//                  mem_write (out) store
//                  branch    (out) conditional branch
//                  jal       (out) JAL
//                  jalr      (out) JALR
//                  wb_sel    (out) write-back source
//                  uses_rs1  (out) instruction reads rs1
//                  uses_rs2  (out) instruction reads rs2
//                  illegal   (out) unsupported encoding
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_decoder
  import rv32im_pkg::*;
(
  input  logic [31:0] insn,
  output alu_op_t     alu_op,
  output imm_t        imm_type,
  output logic        a_sel_pc,
  output logic        b_sel_imm,
  output logic        reg_write,
  output logic        mem_read,
  output logic        mem_write,
  output logic        branch,
  output logic        jal,
  output logic        jalr,
  output wb_sel_t     wb_sel,
  output logic        uses_rs1,
  output logic        uses_rs2,
  output logic        illegal
);

  logic [6:0] opcode;
  logic [2:0] funct3;
  logic [6:0] funct7;

  assign opcode = insn[6:0];
  assign funct3 = insn[14:12];
  assign funct7 = insn[31:25];

  always_comb begin
    // Safe defaults: a no-op
    alu_op    = ALU_ADD;
    imm_type  = IMM_I;
    a_sel_pc  = 1'b0;
    b_sel_imm = 1'b0;
    reg_write = 1'b0;
    mem_read  = 1'b0;
    mem_write = 1'b0;
    branch    = 1'b0;
    jal       = 1'b0;
    jalr      = 1'b0;
    wb_sel    = WB_ALU;
    uses_rs1  = 1'b0;
    uses_rs2  = 1'b0;
    illegal   = 1'b0;

    case (opcode)
      OP_LUI: begin
        reg_write = 1'b1;
        imm_type  = IMM_U;
        b_sel_imm = 1'b1;
        alu_op    = ALU_PASSB;
      end

      OP_AUIPC: begin
        reg_write = 1'b1;
        imm_type  = IMM_U;
        a_sel_pc  = 1'b1;
        b_sel_imm = 1'b1;
        alu_op    = ALU_ADD;
      end

      OP_JAL: begin
        reg_write = 1'b1;
        jal       = 1'b1;
        imm_type  = IMM_J;
        wb_sel    = WB_PC4;
      end

      OP_JALR: begin
        if (funct3 == 3'b000) begin
          reg_write = 1'b1;
          jalr      = 1'b1;
          b_sel_imm = 1'b1;          // ALU computes rs1 + imm
          wb_sel    = WB_PC4;
          uses_rs1  = 1'b1;
        end else begin
          illegal = 1'b1;
        end
      end

      OP_BRANCH: begin
        if (funct3 != 3'b010 && funct3 != 3'b011) begin
          branch   = 1'b1;
          imm_type = IMM_B;
          uses_rs1 = 1'b1;
          uses_rs2 = 1'b1;
        end else begin
          illegal = 1'b1;
        end
      end

      OP_LOAD: begin
        if (funct3 == 3'b000 || funct3 == 3'b001 || funct3 == 3'b010 ||
            funct3 == 3'b100 || funct3 == 3'b101) begin
          reg_write = 1'b1;
          mem_read  = 1'b1;
          b_sel_imm = 1'b1;
          wb_sel    = WB_MEM;
          uses_rs1  = 1'b1;
        end else begin
          illegal = 1'b1;
        end
      end

      OP_STORE: begin
        if (funct3 == 3'b000 || funct3 == 3'b001 || funct3 == 3'b010) begin
          mem_write = 1'b1;
          b_sel_imm = 1'b1;
          imm_type  = IMM_S;
          uses_rs1  = 1'b1;
          uses_rs2  = 1'b1;
        end else begin
          illegal = 1'b1;
        end
      end

      OP_IMM: begin
        reg_write = 1'b1;
        b_sel_imm = 1'b1;
        uses_rs1  = 1'b1;
        case (funct3)
          3'b000: alu_op = ALU_ADD;
          3'b010: alu_op = ALU_SLT;
          3'b011: alu_op = ALU_SLTU;
          3'b100: alu_op = ALU_XOR;
          3'b110: alu_op = ALU_OR;
          3'b111: alu_op = ALU_AND;
          3'b001: begin
            if (funct7 == F7_BASE) alu_op = ALU_SLL;
            else                   illegal = 1'b1;
          end
          3'b101: begin
            if      (funct7 == F7_BASE) alu_op = ALU_SRL;
            else if (funct7 == F7_ALT)  alu_op = ALU_SRA;
            else                        illegal = 1'b1;
          end
          default: illegal = 1'b1;
        endcase
      end

      OP_REG: begin
        reg_write = 1'b1;
        uses_rs1  = 1'b1;
        uses_rs2  = 1'b1;
        if (funct7 == F7_MULDIV) begin
          case (funct3)
            3'b000: alu_op = ALU_MUL;
            3'b001: alu_op = ALU_MULH;
            3'b010: alu_op = ALU_MULHSU;
            3'b011: alu_op = ALU_MULHU;
            3'b100: alu_op = ALU_DIV;
            3'b101: alu_op = ALU_DIVU;
            3'b110: alu_op = ALU_REM;
            default: alu_op = ALU_REMU;   // 3'b111
          endcase
        end else if (funct7 == F7_BASE) begin
          case (funct3)
            3'b000: alu_op = ALU_ADD;
            3'b001: alu_op = ALU_SLL;
            3'b010: alu_op = ALU_SLT;
            3'b011: alu_op = ALU_SLTU;
            3'b100: alu_op = ALU_XOR;
            3'b101: alu_op = ALU_SRL;
            3'b110: alu_op = ALU_OR;
            default: alu_op = ALU_AND;    // 3'b111
          endcase
        end else if (funct7 == F7_ALT && funct3 == 3'b000) begin
          alu_op = ALU_SUB;
        end else if (funct7 == F7_ALT && funct3 == 3'b101) begin
          alu_op = ALU_SRA;
        end else begin
          illegal = 1'b1;
        end
      end

      OP_FENCE: begin
        // FENCE is a no-op on this in-order, single-hart core
        if (funct3 != 3'b000) illegal = 1'b1;
      end

      OP_SYSTEM: begin
        // ECALL / EBREAK retire as no-ops (no trap unit). CSRs not implemented.
        if (insn != 32'h0000_0073 && insn != 32'h0010_0073) illegal = 1'b1;
      end

      default: illegal = 1'b1;
    endcase

    // An illegal instruction must not change any architectural state
    if (illegal) begin
      reg_write = 1'b0;
      mem_read  = 1'b0;
      mem_write = 1'b0;
      branch    = 1'b0;
      jal       = 1'b0;
      jalr      = 1'b0;
      uses_rs1  = 1'b0;
      uses_rs2  = 1'b0;
    end
  end

endmodule
