// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_coverage.sv
// Description    : Functional coverage collector, sampled on every retired
//                  instruction. Covergroups:
//                    cg_instr   - mnemonic, format, opcode x funct3,
//                                 OP-REG funct3 x funct7
//                    cg_branch  - branch type x outcome, branch direction,
//                                 jump type x link register
//                    cg_operand - rs1 corner x rs2 corner, per R-type class
//                    cg_imm     - immediate sign per format, I-type extremes,
//                                 shift-amount corners
//                    cg_mem     - load/store size x byte offset, load sign bit
//                    cg_regs    - rd / rs1 / rs2 indices, x0-write attempts
// Ports          : None (UVM subscriber of rv_commit_item)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_coverage extends uvm_subscriber #(rv_commit_item);
  `uvm_component_utils(rv_coverage)

  // Sampled fields
  rv_mn_e    mn;
  rv_fmt_e   fmt;
  bit [6:0]  opcode, f7;
  bit [2:0]  f3;
  bit [4:0]  rd, rs1, rs2;
  bit        taken, is_br, is_jmp, is_rtype, is_ld, is_st, ld_msb;
  int        imm;
  bit [31:0] a, b;
  bit [1:0]  ofs;
  int        x0_class;    // 0 none, 1 alu-reg, 2 alu-imm, 3 load, 4 upper-imm, 5 jump, 6 muldiv

  covergroup cg_instr;
    option.per_instance = 1;
    cp_mnemonic: coverpoint mn {
      bins insn[] = {[RV_LUI:RV_REMU]};
      ignore_bins ill = {RV_ILLEGAL};
    }
    cp_format: coverpoint fmt;
    cp_opcode: coverpoint opcode {
      bins lui    = {7'b0110111};
      bins auipc  = {7'b0010111};
      bins jal    = {7'b1101111};
      bins jalr   = {7'b1100111};
      bins branch = {7'b1100011};
      bins load   = {7'b0000011};
      bins store  = {7'b0100011};
      bins op_imm = {7'b0010011};
      bins op_reg = {7'b0110011};
      bins fence  = {7'b0001111};
      bins system = {7'b1110011};
    }
    cp_funct3: coverpoint f3;
    x_opcode_funct3: cross cp_opcode, cp_funct3 {
      ignore_bins no_f3   = binsof(cp_opcode) intersect {7'b0110111, 7'b0010111, 7'b1101111};
      ignore_bins jalr    = binsof(cp_opcode) intersect {7'b1100111} && binsof(cp_funct3) intersect {[1:7]};
      ignore_bins branch  = binsof(cp_opcode) intersect {7'b1100011} && binsof(cp_funct3) intersect {2, 3};
      ignore_bins load    = binsof(cp_opcode) intersect {7'b0000011} && binsof(cp_funct3) intersect {3, 6, 7};
      ignore_bins store   = binsof(cp_opcode) intersect {7'b0100011} && binsof(cp_funct3) intersect {[3:7]};
      ignore_bins sys     = binsof(cp_opcode) intersect {7'b0001111, 7'b1110011} && binsof(cp_funct3) intersect {[1:7]};
    }
    cp_reg_funct3: coverpoint f3 iff (opcode == 7'b0110011);
    cp_reg_funct7: coverpoint f7 iff (opcode == 7'b0110011) {
      bins base   = {7'h00};
      bins alt    = {7'h20};
      bins muldiv = {7'h01};
    }
    x_reg_funct3_funct7: cross cp_reg_funct3, cp_reg_funct7 {
      ignore_bins alt_unused = binsof(cp_reg_funct7.alt) && binsof(cp_reg_funct3) intersect {1, 2, 3, 4, 6, 7};
    }
    cp_shift_imm_funct7: coverpoint f7 iff (opcode == 7'b0010011 && f3 == 3'b101) {
      bins srli = {7'h00};
      bins srai = {7'h20};
    }
  endgroup

  covergroup cg_branch;
    option.per_instance = 1;
    cp_type: coverpoint mn iff (is_br) {
      bins beq  = {RV_BEQ};
      bins bne  = {RV_BNE};
      bins blt  = {RV_BLT};
      bins bge  = {RV_BGE};
      bins bltu = {RV_BLTU};
      bins bgeu = {RV_BGEU};
    }
    cp_taken: coverpoint taken iff (is_br) {
      bins not_taken = {0};
      bins taken     = {1};
    }
    x_type_outcome: cross cp_type, cp_taken;
    cp_direction: coverpoint (imm < 0) iff (is_br && taken) {
      bins forward  = {0};
      bins backward = {1};
    }
    cp_jump: coverpoint mn iff (is_jmp) {
      bins jal  = {RV_JAL};
      bins jalr = {RV_JALR};
    }
    cp_link: coverpoint (rd != 0) iff (is_jmp) {
      bins no_link = {0};
      bins link    = {1};
    }
    x_jump_link: cross cp_jump, cp_link;
  endgroup

  covergroup cg_operand;
    option.per_instance = 1;
    cp_class: coverpoint is_mext(mn) {
      bins base_alu = {0};
      bins muldiv   = {1};
    }
    cp_rs1_val: coverpoint a {
      bins zero    = {32'h0000_0000};
      bins one     = {32'h0000_0001};
      bins neg_one = {32'hFFFF_FFFF};
      bins int_min = {32'h8000_0000};
      bins int_max = {32'h7FFF_FFFF};
      bins pos     = {[32'h0000_0002 : 32'h7FFF_FFFE]};
      bins neg     = {[32'h8000_0001 : 32'hFFFF_FFFE]};
    }
    cp_rs2_val: coverpoint b {
      bins zero    = {32'h0000_0000};
      bins one     = {32'h0000_0001};
      bins neg_one = {32'hFFFF_FFFF};
      bins int_min = {32'h8000_0000};
      bins int_max = {32'h7FFF_FFFF};
      bins pos     = {[32'h0000_0002 : 32'h7FFF_FFFE]};
      bins neg     = {[32'h8000_0001 : 32'hFFFF_FFFE]};
    }
    x_class_rs1_rs2: cross cp_class, cp_rs1_val, cp_rs2_val;
  endgroup

  covergroup cg_imm;
    option.per_instance = 1;
    cp_fmt: coverpoint fmt {
      bins i_type = {FMT_I};
      bins s_type = {FMT_S};
      bins b_type = {FMT_B};
      bins u_type = {FMT_U};
      bins j_type = {FMT_J};
    }
    cp_sign: coverpoint imm {
      bins negative = {[$:-1]};
      bins zero     = {0};
      bins positive = {[1:$]};
    }
    x_fmt_sign: cross cp_fmt, cp_sign {
      ignore_bins b_zero = binsof(cp_fmt.b_type) && binsof(cp_sign.zero);
    }
    cp_i_extreme: coverpoint imm iff (is_alu_imm(mn) && !is_shift_imm(mn)) {
      bins min     = {-2048};
      bins neg_one = {-1};
      bins zero    = {0};
      bins one     = {1};
      bins max     = {2047};
    }
    cp_shamt: coverpoint imm iff (is_shift_imm(mn)) {
      bins zero = {0};
      bins mid  = {[1:30]};
      bins max  = {31};
    }
  endgroup

  covergroup cg_mem;
    option.per_instance = 1;
    cp_load: coverpoint mn iff (is_ld) {
      bins lb  = {RV_LB};
      bins lh  = {RV_LH};
      bins lw  = {RV_LW};
      bins lbu = {RV_LBU};
      bins lhu = {RV_LHU};
    }
    cp_store: coverpoint mn iff (is_st) {
      bins sb = {RV_SB};
      bins sh = {RV_SH};
      bins sw = {RV_SW};
    }
    cp_ofs: coverpoint ofs;
    x_load_ofs: cross cp_load, cp_ofs {
      ignore_bins half_odd  = binsof(cp_load) intersect {RV_LH, RV_LHU} && binsof(cp_ofs) intersect {1, 3};
      ignore_bins word_ofs  = binsof(cp_load) intersect {RV_LW} && binsof(cp_ofs) intersect {[1:3]};
    }
    x_store_ofs: cross cp_store, cp_ofs {
      ignore_bins half_odd  = binsof(cp_store) intersect {RV_SH} && binsof(cp_ofs) intersect {1, 3};
      ignore_bins word_ofs  = binsof(cp_store) intersect {RV_SW} && binsof(cp_ofs) intersect {[1:3]};
    }
    cp_signed_load: coverpoint mn iff (is_ld && rd != 0) {
      bins lb = {RV_LB};
      bins lh = {RV_LH};
    }
    cp_load_msb: coverpoint ld_msb iff (is_ld && rd != 0);
    x_load_sign: cross cp_signed_load, cp_load_msb;
  endgroup

  covergroup cg_regs;
    option.per_instance = 1;
    cp_rd:  coverpoint rd  iff (writes_rd(mn)) { bins r[] = {[0:31]}; }
    cp_rs1: coverpoint rs1 iff (uses_rs1(mn))  { bins r[] = {[0:31]}; }
    cp_rs2: coverpoint rs2 iff (uses_rs2(mn))  { bins r[] = {[0:31]}; }
    cp_x0_write: coverpoint x0_class {
      bins alu_reg   = {1};
      bins alu_imm   = {2};
      bins load      = {3};
      bins upper_imm = {4};
      bins jump      = {5};
      bins muldiv    = {6};
    }
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg_instr   = new();
    cg_branch  = new();
    cg_operand = new();
    cg_imm     = new();
    cg_mem     = new();
    cg_regs    = new();
  endfunction

  function void write(rv_commit_item t);
    mn       = decode(t.insn);
    fmt      = fmt_of(mn);
    opcode   = t.insn[6:0];
    f3       = t.insn[14:12];
    f7       = t.insn[31:25];
    rd       = t.insn[11:7];
    rs1      = t.insn[19:15];
    rs2      = t.insn[24:20];
    imm      = imm_of(t.insn);
    a        = t.rs1_rdata;
    b        = t.rs2_rdata;
    is_br    = is_branch(mn);
    is_jmp   = (mn == RV_JAL || mn == RV_JALR);
    is_ld    = is_load(mn);
    is_st    = is_store(mn);
    is_rtype = is_alu_reg(mn) || is_mext(mn);
    taken    = (t.next_pc != t.pc + 4);
    ofs      = t.mem_addr[1:0];
    ld_msb   = (mn == RV_LB) ? t.rd_wdata[7] : t.rd_wdata[15];

    x0_class = 0;
    if (writes_rd(mn) && rd == 0) begin
      if (is_alu_reg(mn))                      x0_class = 1;
      else if (is_alu_imm(mn))                 x0_class = 2;
      else if (is_ld)                          x0_class = 3;
      else if (mn inside {RV_LUI, RV_AUIPC})   x0_class = 4;
      else if (is_jmp)                         x0_class = 5;
      else if (is_mext(mn))                    x0_class = 6;
    end

    cg_instr.sample();
    cg_branch.sample();
    if (is_rtype) cg_operand.sample();
    if (mn != RV_ILLEGAL && fmt != FMT_R && !(mn inside {RV_FENCE, RV_ECALL, RV_EBREAK}))
      cg_imm.sample();
    cg_mem.sample();
    cg_regs.sample();
  endfunction

  function real total();
    return (cg_instr.get_inst_coverage() + cg_branch.get_inst_coverage() +
            cg_operand.get_inst_coverage() + cg_imm.get_inst_coverage() +
            cg_mem.get_inst_coverage() + cg_regs.get_inst_coverage()) / 6.0;
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("\n---------------- Functional coverage ----------------\n  cg_instr   : %6.2f %%\n  cg_branch  : %6.2f %%\n  cg_operand : %6.2f %%\n  cg_imm     : %6.2f %%\n  cg_mem     : %6.2f %%\n  cg_regs    : %6.2f %%\n  TOTAL      : %6.2f %%\n-----------------------------------------------------",
      cg_instr.get_inst_coverage(), cg_branch.get_inst_coverage(),
      cg_operand.get_inst_coverage(), cg_imm.get_inst_coverage(),
      cg_mem.get_inst_coverage(), cg_regs.get_inst_coverage(), total()), UVM_NONE)
  endfunction
endclass
