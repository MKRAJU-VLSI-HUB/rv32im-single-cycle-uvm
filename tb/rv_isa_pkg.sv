// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_isa_pkg.sv
// Description    : Testbench-side RV32IM ISA helpers, written independently of
//                  the RTL decoder: mnemonic enumeration, instruction format,
//                  encoder (assembler), decoder, and operand-usage queries.
//                  Used by the stimulus, the golden reference model and the
//                  functional coverage collector.
// Ports          : None (package)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
package rv_isa_pkg;

  typedef enum int {
    RV_LUI, RV_AUIPC, RV_JAL, RV_JALR,
    RV_BEQ, RV_BNE, RV_BLT, RV_BGE, RV_BLTU, RV_BGEU,
    RV_LB, RV_LH, RV_LW, RV_LBU, RV_LHU,
    RV_SB, RV_SH, RV_SW,
    RV_ADDI, RV_SLTI, RV_SLTIU, RV_XORI, RV_ORI, RV_ANDI,
    RV_SLLI, RV_SRLI, RV_SRAI,
    RV_ADD, RV_SUB, RV_SLL, RV_SLT, RV_SLTU, RV_XOR, RV_SRL, RV_SRA, RV_OR, RV_AND,
    RV_FENCE, RV_ECALL, RV_EBREAK,
    RV_MUL, RV_MULH, RV_MULHSU, RV_MULHU, RV_DIV, RV_DIVU, RV_REM, RV_REMU,
    RV_ILLEGAL
  } rv_mn_e;

  typedef enum int { FMT_R, FMT_I, FMT_S, FMT_B, FMT_U, FMT_J } rv_fmt_e;

  localparam bit [31:0] HALT_INSN = 32'h0000_006F;   // jal x0, 0 (self loop)
  localparam bit [31:0] NOP_INSN  = 32'h0000_0013;   // addi x0, x0, 0
  localparam int        MEM_WORDS = 4096;            // 16 KB per memory

  // ---------------------------------------------------------------------------
  // Classification helpers
  // ---------------------------------------------------------------------------
  function automatic bit is_branch(rv_mn_e mn);
    return mn inside {RV_BEQ, RV_BNE, RV_BLT, RV_BGE, RV_BLTU, RV_BGEU};
  endfunction

  function automatic bit is_load(rv_mn_e mn);
    return mn inside {RV_LB, RV_LH, RV_LW, RV_LBU, RV_LHU};
  endfunction

  function automatic bit is_store(rv_mn_e mn);
    return mn inside {RV_SB, RV_SH, RV_SW};
  endfunction

  function automatic bit is_mext(rv_mn_e mn);
    return mn inside {RV_MUL, RV_MULH, RV_MULHSU, RV_MULHU,
                      RV_DIV, RV_DIVU, RV_REM, RV_REMU};
  endfunction

  function automatic bit is_alu_reg(rv_mn_e mn);
    return mn inside {RV_ADD, RV_SUB, RV_SLL, RV_SLT, RV_SLTU,
                      RV_XOR, RV_SRL, RV_SRA, RV_OR, RV_AND};
  endfunction

  function automatic bit is_alu_imm(rv_mn_e mn);
    return mn inside {RV_ADDI, RV_SLTI, RV_SLTIU, RV_XORI, RV_ORI, RV_ANDI,
                      RV_SLLI, RV_SRLI, RV_SRAI};
  endfunction

  function automatic bit is_shift_imm(rv_mn_e mn);
    return mn inside {RV_SLLI, RV_SRLI, RV_SRAI};
  endfunction

  function automatic bit is_nop_class(rv_mn_e mn);
    return mn inside {RV_FENCE, RV_ECALL, RV_EBREAK, RV_ILLEGAL};
  endfunction

  function automatic bit writes_rd(rv_mn_e mn);
    return !(is_branch(mn) || is_store(mn) || is_nop_class(mn));
  endfunction

  function automatic bit uses_rs1(rv_mn_e mn);
    return !(mn inside {RV_LUI, RV_AUIPC, RV_JAL} || is_nop_class(mn));
  endfunction

  function automatic bit uses_rs2(rv_mn_e mn);
    return is_branch(mn) || is_store(mn) || is_alu_reg(mn) || is_mext(mn);
  endfunction

  function automatic rv_fmt_e fmt_of(rv_mn_e mn);
    if (mn inside {RV_LUI, RV_AUIPC})        return FMT_U;
    if (mn == RV_JAL)                        return FMT_J;
    if (is_branch(mn))                       return FMT_B;
    if (is_store(mn))                        return FMT_S;
    if (is_alu_reg(mn) || is_mext(mn))       return FMT_R;
    return FMT_I;   // JALR, loads, ALU-immediate, FENCE, ECALL, EBREAK
  endfunction

  // ---------------------------------------------------------------------------
  // Field tables: opcode / funct3 / funct7 per mnemonic
  // ---------------------------------------------------------------------------
  function automatic void enc_fields(rv_mn_e mn, output bit [6:0] op,
                                     output bit [2:0] f3, output bit [6:0] f7);
    op = 7'h00; f3 = 3'h0; f7 = 7'h00;
    case (mn)
      RV_LUI:    op = 7'b0110111;
      RV_AUIPC:  op = 7'b0010111;
      RV_JAL:    op = 7'b1101111;
      RV_JALR:   op = 7'b1100111;
      RV_BEQ:    begin op = 7'b1100011; f3 = 3'b000; end
      RV_BNE:    begin op = 7'b1100011; f3 = 3'b001; end
      RV_BLT:    begin op = 7'b1100011; f3 = 3'b100; end
      RV_BGE:    begin op = 7'b1100011; f3 = 3'b101; end
      RV_BLTU:   begin op = 7'b1100011; f3 = 3'b110; end
      RV_BGEU:   begin op = 7'b1100011; f3 = 3'b111; end
      RV_LB:     begin op = 7'b0000011; f3 = 3'b000; end
      RV_LH:     begin op = 7'b0000011; f3 = 3'b001; end
      RV_LW:     begin op = 7'b0000011; f3 = 3'b010; end
      RV_LBU:    begin op = 7'b0000011; f3 = 3'b100; end
      RV_LHU:    begin op = 7'b0000011; f3 = 3'b101; end
      RV_SB:     begin op = 7'b0100011; f3 = 3'b000; end
      RV_SH:     begin op = 7'b0100011; f3 = 3'b001; end
      RV_SW:     begin op = 7'b0100011; f3 = 3'b010; end
      RV_ADDI:   begin op = 7'b0010011; f3 = 3'b000; end
      RV_SLTI:   begin op = 7'b0010011; f3 = 3'b010; end
      RV_SLTIU:  begin op = 7'b0010011; f3 = 3'b011; end
      RV_XORI:   begin op = 7'b0010011; f3 = 3'b100; end
      RV_ORI:    begin op = 7'b0010011; f3 = 3'b110; end
      RV_ANDI:   begin op = 7'b0010011; f3 = 3'b111; end
      RV_SLLI:   begin op = 7'b0010011; f3 = 3'b001; f7 = 7'h00; end
      RV_SRLI:   begin op = 7'b0010011; f3 = 3'b101; f7 = 7'h00; end
      RV_SRAI:   begin op = 7'b0010011; f3 = 3'b101; f7 = 7'h20; end
      RV_ADD:    begin op = 7'b0110011; f3 = 3'b000; f7 = 7'h00; end
      RV_SUB:    begin op = 7'b0110011; f3 = 3'b000; f7 = 7'h20; end
      RV_SLL:    begin op = 7'b0110011; f3 = 3'b001; f7 = 7'h00; end
      RV_SLT:    begin op = 7'b0110011; f3 = 3'b010; f7 = 7'h00; end
      RV_SLTU:   begin op = 7'b0110011; f3 = 3'b011; f7 = 7'h00; end
      RV_XOR:    begin op = 7'b0110011; f3 = 3'b100; f7 = 7'h00; end
      RV_SRL:    begin op = 7'b0110011; f3 = 3'b101; f7 = 7'h00; end
      RV_SRA:    begin op = 7'b0110011; f3 = 3'b101; f7 = 7'h20; end
      RV_OR:     begin op = 7'b0110011; f3 = 3'b110; f7 = 7'h00; end
      RV_AND:    begin op = 7'b0110011; f3 = 3'b111; f7 = 7'h00; end
      RV_MUL:    begin op = 7'b0110011; f3 = 3'b000; f7 = 7'h01; end
      RV_MULH:   begin op = 7'b0110011; f3 = 3'b001; f7 = 7'h01; end
      RV_MULHSU: begin op = 7'b0110011; f3 = 3'b010; f7 = 7'h01; end
      RV_MULHU:  begin op = 7'b0110011; f3 = 3'b011; f7 = 7'h01; end
      RV_DIV:    begin op = 7'b0110011; f3 = 3'b100; f7 = 7'h01; end
      RV_DIVU:   begin op = 7'b0110011; f3 = 3'b101; f7 = 7'h01; end
      RV_REM:    begin op = 7'b0110011; f3 = 3'b110; f7 = 7'h01; end
      RV_REMU:   begin op = 7'b0110011; f3 = 3'b111; f7 = 7'h01; end
      RV_FENCE:  begin op = 7'b0001111; f3 = 3'b000; end
      RV_ECALL:  op = 7'b1110011;
      RV_EBREAK: op = 7'b1110011;
      default:   op = 7'h00;
    endcase
  endfunction

  // ---------------------------------------------------------------------------
  // Encoder (a tiny assembler)
  //   imm meaning: I/S = 12-bit signed value, shifts = shamt,
  //                B/J = byte offset (even), U = 20-bit upper value
  // ---------------------------------------------------------------------------
  function automatic bit [31:0] encode(rv_mn_e mn, bit [4:0] rd, bit [4:0] rs1,
                                       bit [4:0] rs2, int imm);
    bit [6:0]  op, f7;
    bit [2:0]  f3;
    bit [31:0] i;
    i = imm;
    enc_fields(mn, op, f3, f7);
    case (mn)
      RV_FENCE:  return 32'h0FF0_000F;   // fence iorw, iorw
      RV_ECALL:  return 32'h0000_0073;
      RV_EBREAK: return 32'h0010_0073;
      default: ;
    endcase
    case (fmt_of(mn))
      FMT_R: return {f7, rs2, rs1, f3, rd, op};
      FMT_I: begin
        if (is_shift_imm(mn)) return {f7, i[4:0], rs1, f3, rd, op};
        return {i[11:0], rs1, f3, rd, op};
      end
      FMT_S: return {i[11:5], rs2, rs1, f3, i[4:0], op};
      FMT_B: return {i[12], i[10:5], rs2, rs1, f3, i[4:1], i[11], op};
      FMT_U: return {i[19:0], rd, op};
      FMT_J: return {i[20], i[10:1], i[11], i[19:12], rd, op};
      default: return NOP_INSN;
    endcase
  endfunction

  // ---------------------------------------------------------------------------
  // Decoder
  // ---------------------------------------------------------------------------
  function automatic rv_mn_e decode(bit [31:0] insn);
    bit [6:0] op = insn[6:0];
    bit [2:0] f3 = insn[14:12];
    bit [6:0] f7 = insn[31:25];
    case (op)
      7'b0110111: return RV_LUI;
      7'b0010111: return RV_AUIPC;
      7'b1101111: return RV_JAL;
      7'b1100111: return (f3 == 0) ? RV_JALR : RV_ILLEGAL;
      7'b1100011: begin
        case (f3)
          3'b000: return RV_BEQ;
          3'b001: return RV_BNE;
          3'b100: return RV_BLT;
          3'b101: return RV_BGE;
          3'b110: return RV_BLTU;
          3'b111: return RV_BGEU;
          default: return RV_ILLEGAL;
        endcase
      end
      7'b0000011: begin
        case (f3)
          3'b000: return RV_LB;
          3'b001: return RV_LH;
          3'b010: return RV_LW;
          3'b100: return RV_LBU;
          3'b101: return RV_LHU;
          default: return RV_ILLEGAL;
        endcase
      end
      7'b0100011: begin
        case (f3)
          3'b000: return RV_SB;
          3'b001: return RV_SH;
          3'b010: return RV_SW;
          default: return RV_ILLEGAL;
        endcase
      end
      7'b0010011: begin
        case (f3)
          3'b000: return RV_ADDI;
          3'b010: return RV_SLTI;
          3'b011: return RV_SLTIU;
          3'b100: return RV_XORI;
          3'b110: return RV_ORI;
          3'b111: return RV_ANDI;
          3'b001: return (f7 == 7'h00) ? RV_SLLI : RV_ILLEGAL;
          3'b101: begin
            if (f7 == 7'h00) return RV_SRLI;
            if (f7 == 7'h20) return RV_SRAI;
            return RV_ILLEGAL;
          end
        endcase
      end
      7'b0110011: begin
        if (f7 == 7'h01) begin
          rv_mn_e mtab[8] = '{RV_MUL, RV_MULH, RV_MULHSU, RV_MULHU,
                              RV_DIV, RV_DIVU, RV_REM, RV_REMU};
          return mtab[f3];
        end
        if (f7 == 7'h00) begin
          rv_mn_e btab[8] = '{RV_ADD, RV_SLL, RV_SLT, RV_SLTU,
                              RV_XOR, RV_SRL, RV_OR, RV_AND};
          return btab[f3];
        end
        if (f7 == 7'h20 && f3 == 3'b000) return RV_SUB;
        if (f7 == 7'h20 && f3 == 3'b101) return RV_SRA;
        return RV_ILLEGAL;
      end
      7'b0001111: return (f3 == 0) ? RV_FENCE : RV_ILLEGAL;
      7'b1110011: begin
        if (insn == 32'h0000_0073) return RV_ECALL;
        if (insn == 32'h0010_0073) return RV_EBREAK;
        return RV_ILLEGAL;
      end
      default: return RV_ILLEGAL;
    endcase
    return RV_ILLEGAL;
  endfunction

  // Sign-extended immediate of an instruction according to its format
  function automatic int imm_of(bit [31:0] insn);
    rv_mn_e mn = decode(insn);
    case (fmt_of(mn))
      FMT_I: return is_shift_imm(mn) ? int'(insn[24:20])
                                     : int'({{20{insn[31]}}, insn[31:20]});
      FMT_S: return int'({{20{insn[31]}}, insn[31:25], insn[11:7]});
      FMT_B: return int'({{19{insn[31]}}, insn[31], insn[7], insn[30:25], insn[11:8], 1'b0});
      FMT_U: return int'({insn[31:12], 12'b0});
      FMT_J: return int'({{11{insn[31]}}, insn[31], insn[19:12], insn[20], insn[30:21], 1'b0});
      default: return 0;
    endcase
  endfunction

endpackage
