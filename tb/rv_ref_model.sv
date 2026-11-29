// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_ref_model.sv
// Description    : Golden reference model: a plain SystemVerilog instruction
//                  set simulator for RV32IM. It holds its own PC, register
//                  file and memories, executes one instruction per step() and
//                  returns the expected commit record. Written from the ISA
//                  spec, independently of the RTL.
// Ports          : None (class)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_ref_model;

  bit [31:0] pc;
  bit [31:0] regs[32];
  bit [31:0] imem[MEM_WORDS];
  bit [31:0] dmem[MEM_WORDS];

  // Start a new program: reset state and copy the program/data images
  function void load(rv_program_item it);
    pc = 32'h0;
    foreach (regs[i]) regs[i] = 32'h0;
    foreach (imem[i]) imem[i] = NOP_INSN;
    foreach (it.prog[i]) imem[i] = it.prog[i];
    dmem = it.dmem_init;
  endfunction

  // Execute one instruction and return the expected commit
  function rv_commit_item step();
    rv_commit_item c = new("exp");
    bit [31:0] insn, a, b, res, addr, word, data, strb_mask;
    bit [4:0]  rd, rs1, rs2;
    bit [3:0]  strb;
    bit        we;
    int        sa, sb;                    // signed views
    longint    sa64, sb64, ub64;
    bit [63:0] p;
    int        imm;
    rv_mn_e    mn;

    insn = imem[pc[13:2]];
    mn   = decode(insn);
    rd   = insn[11:7];
    rs1  = insn[19:15];
    rs2  = insn[24:20];
    a    = regs[rs1];
    b    = regs[rs2];
    sa   = a;
    sb   = b;
    imm  = imm_of(insn);

    c.pc        = pc;
    c.insn      = insn;
    c.rd        = rd;
    c.rs1_rdata = a;
    c.rs2_rdata = b;
    c.next_pc   = pc + 4;
    we          = 1'b0;
    res         = 32'h0;

    case (mn)
      RV_LUI:   begin we = 1; res = imm; end
      RV_AUIPC: begin we = 1; res = pc + imm; end
      RV_JAL:   begin we = 1; res = pc + 4; c.next_pc = pc + imm; end
      RV_JALR:  begin we = 1; res = pc + 4; c.next_pc = (a + imm) & 32'hFFFF_FFFE; end

      RV_BEQ:  if (a == b)   c.next_pc = pc + imm;
      RV_BNE:  if (a != b)   c.next_pc = pc + imm;
      RV_BLT:  if (sa <  sb) c.next_pc = pc + imm;
      RV_BGE:  if (sa >= sb) c.next_pc = pc + imm;
      RV_BLTU: if (a <  b)   c.next_pc = pc + imm;
      RV_BGEU: if (a >= b)   c.next_pc = pc + imm;

      RV_LB, RV_LH, RV_LW, RV_LBU, RV_LHU: begin
        addr = a + imm;
        word = dmem[addr[13:2]];
        data = word >> (8 * addr[1:0]);
        we   = 1;
        case (mn)
          RV_LB:  res = {{24{data[7]}},  data[7:0]};
          RV_LH:  res = {{16{data[15]}}, data[15:0]};
          RV_LBU: res = {24'h0, data[7:0]};
          RV_LHU: res = {16'h0, data[15:0]};
          default: res = word;
        endcase
        c.mem_re   = 1;
        c.mem_addr = addr;
      end

      RV_SB, RV_SH, RV_SW: begin
        addr = a + imm;
        case (mn)
          RV_SB:   begin strb = 4'b0001 << addr[1:0]; data = b << (8 * addr[1:0]); end
          RV_SH:   begin strb = 4'b0011 << addr[1:0]; data = b << (8 * addr[1:0]); end
          default: begin strb = 4'b1111;              data = b; end
        endcase
        for (int i = 0; i < 4; i++) strb_mask[8*i +: 8] = strb[i] ? 8'hFF : 8'h00;
        dmem[addr[13:2]] = (dmem[addr[13:2]] & ~strb_mask) | (data & strb_mask);
        c.mem_we    = 1;
        c.mem_addr  = addr;
        c.mem_wstrb = strb;
        c.mem_wdata = data;
      end

      RV_ADDI:  begin we = 1; res = a + imm; end
      RV_SLTI:  begin we = 1; res = (sa < imm) ? 1 : 0; end
      RV_SLTIU: begin we = 1; res = (a < unsigned'(imm)) ? 1 : 0; end
      RV_XORI:  begin we = 1; res = a ^ imm; end
      RV_ORI:   begin we = 1; res = a | imm; end
      RV_ANDI:  begin we = 1; res = a & imm; end
      RV_SLLI:  begin we = 1; res = a << imm[4:0]; end
      RV_SRLI:  begin we = 1; res = a >> imm[4:0]; end
      RV_SRAI:  begin we = 1; res = sa >>> imm[4:0]; end

      RV_ADD:   begin we = 1; res = a + b; end
      RV_SUB:   begin we = 1; res = a - b; end
      RV_SLL:   begin we = 1; res = a << b[4:0]; end
      RV_SLT:   begin we = 1; res = (sa < sb) ? 1 : 0; end
      RV_SLTU:  begin we = 1; res = (a < b) ? 1 : 0; end
      RV_XOR:   begin we = 1; res = a ^ b; end
      RV_SRL:   begin we = 1; res = a >> b[4:0]; end
      RV_SRA:   begin we = 1; res = sa >>> b[4:0]; end
      RV_OR:    begin we = 1; res = a | b; end
      RV_AND:   begin we = 1; res = a & b; end

      RV_MUL, RV_MULH, RV_MULHSU, RV_MULHU: begin
        we   = 1;
        sa64 = sa;               // sign extend
        sb64 = sb;
        ub64 = longint'({32'h0, b});
        case (mn)
          RV_MUL:    begin p = sa64 * sb64;           res = p[31:0];  end
          RV_MULH:   begin p = sa64 * sb64;           res = p[63:32]; end
          RV_MULHSU: begin p = sa64 * ub64;           res = p[63:32]; end
          default:   begin p = {32'h0, a} * {32'h0, b}; res = p[63:32]; end
        endcase
      end

      RV_DIV:  begin we = 1;
        if (b == 0)                                res = 32'hFFFF_FFFF;
        else if (a == 32'h8000_0000 && sb == -1)   res = 32'h8000_0000;
        else                                       res = sa / sb;
      end
      RV_DIVU: begin we = 1; res = (b == 0) ? 32'hFFFF_FFFF : a / b; end
      RV_REM:  begin we = 1;
        if (b == 0)                                res = a;
        else if (a == 32'h8000_0000 && sb == -1)   res = 32'h0;
        else                                       res = sa % sb;
      end
      RV_REMU: begin we = 1; res = (b == 0) ? a : a % b; end

      default: ;   // FENCE, ECALL, EBREAK, ILLEGAL: no state change
    endcase

    if (we && rd != 0) begin
      regs[rd]   = res;
      c.rd_we    = 1;
      c.rd_wdata = res;
    end
    regs[0] = 32'h0;
    pc      = c.next_pc;
    return c;
  endfunction

endclass
