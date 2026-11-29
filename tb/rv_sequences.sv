// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_sequences.sv
// Description    : Stimulus. rv_base_seq provides a small assembler API
//                  (emit / li / expect_reg / end_prog). rv_random_seq builds
//                  constrained-random programs over every implemented opcode.
//                  The directed sequences target corner cases: x0 writes,
//                  signed/unsigned boundaries, overflow and M-extension special
//                  cases, branch taken/not-taken, jump-and-link, load/store
//                  alignment, immediate sign-extension and operand corners.
//                  Directed programs also carry hand-computed known answers.
// Ports          : None (UVM sequences)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================

// -----------------------------------------------------------------------------
// Base sequence with assembler helpers
// -----------------------------------------------------------------------------
class rv_base_seq extends uvm_sequence #(rv_program_item);
  `uvm_object_utils(rv_base_seq)

  rv_program_item it;

  function new(string name = "rv_base_seq");
    super.new(name);
  endfunction

  function void begin_prog(string tag);
    it     = rv_program_item::type_id::create(tag);
    it.tag = tag;
    foreach (it.dmem_init[i]) it.dmem_init[i] = $urandom;
  endfunction

  // Byte address of the next instruction to be emitted
  function int unsigned pc_now();
    return it.prog.size() * 4;
  endfunction

  function void emit(rv_mn_e mn, int rd = 0, int rs1 = 0, int rs2 = 0, int imm = 0);
    it.prog.push_back(encode(mn, rd, rs1, rs2, imm));
  endfunction

  // Load a 32-bit constant (LUI + ADDI, or a single ADDI)
  function void li(int rd, bit [31:0] val);
    bit [31:0] upper;
    int        lower;
    upper = (val + 32'h800) >> 12;
    lower = int'(val) - int'(upper << 12);
    if (upper != 0) begin
      emit(RV_LUI, rd, 0, 0, upper);
      if (lower != 0) emit(RV_ADDI, rd, rd, 0, lower);
    end else begin
      emit(RV_ADDI, rd, 0, 0, lower);
    end
  endfunction

  function void expect_reg(int r, bit [31:0] v);
    it.add_expect(r, v);
  endfunction

  // Append the halt instruction and send the program to the driver
  task end_prog();
    it.prog.push_back(HALT_INSN);
    start_item(it);
    finish_item(it);
  endtask

  virtual task body();
  endtask
endclass

// -----------------------------------------------------------------------------
// Constrained-random programs
// -----------------------------------------------------------------------------
class rv_random_seq extends rv_base_seq;
  `uvm_object_utils(rv_random_seq)

  int unsigned num_progs   = 10;
  int unsigned body_blocks = 150;
  bit          narrow_regs = 1;

  typedef struct {
    int     word_idx;      // instruction to patch
    int     anchor_idx;    // PC the offset is relative to (AUIPC for JALR)
    int     blk;           // block number of the control instruction
    int     skip;          // target = blk + skip
    rv_mn_e mn;
    int     rd, rs1, rs2;
  } fix_t;

  function new(string name = "rv_random_seq");
    super.new(name);
  endfunction

  function bit [31:0] corner_value();
    case ($urandom_range(0, 9))
      0: return 32'h0000_0000;
      1: return 32'h0000_0001;
      2: return 32'hFFFF_FFFF;
      3: return 32'h8000_0000;
      4: return 32'h7FFF_FFFF;
      5: return $urandom_range(0, 31);
      6: return -$urandom_range(1, 64);
      default: return $urandom;
    endcase
  endfunction

  function void gen_program(string tag);
    rv_instr ins;
    int      blk_start[$];
    fix_t    fixes[$];
    int      tgt, off;

    begin_prog(tag);

    // Prologue: every register gets a corner-biased value
    for (int r = 1; r < 32; r++) li(r, corner_value());

    ins = rv_instr::type_id::create("ins");
    ins.narrow_regs = narrow_regs;

    for (int b = 0; b < body_blocks; b++) begin
      if (!ins.randomize()) `uvm_fatal("RAND", "rv_instr randomization failed")
      blk_start.push_back(it.prog.size());

      if (is_load(ins.mn) || is_store(ins.mn)) begin
        // Aligned base + aligned offset => naturally aligned access
        if (ins.rs1 != 0) emit(RV_ADDI, ins.rs1, 0, 0, ins.base);
        emit(ins.mn, ins.rd, ins.rs1, ins.rs2, ins.imm);
      end else if (ins.mn == RV_JALR) begin
        // AUIPC rs1,0 ; JALR rd, rs1, offset  (position independent)
        fixes.push_back('{it.prog.size() + 1, it.prog.size(), b, ins.skip,
                          ins.mn, ins.rd, ins.rs1, 0});
        emit(RV_AUIPC, ins.rs1, 0, 0, 0);
        emit(RV_JALR, ins.rd, ins.rs1, 0, 0);
      end else if (is_branch(ins.mn) || ins.mn == RV_JAL) begin
        fixes.push_back('{it.prog.size(), it.prog.size(), b, ins.skip,
                          ins.mn, ins.rd, ins.rs1, ins.rs2});
        emit(ins.mn, ins.rd, ins.rs1, ins.rs2, 0);
      end else begin
        emit(ins.mn, ins.rd, ins.rs1, ins.rs2, ins.imm);
      end
    end
    blk_start.push_back(it.prog.size());      // the halt block

    // Resolve forward branch/jump targets to block starts
    foreach (fixes[i]) begin
      tgt = fixes[i].blk + fixes[i].skip;
      if (tgt > blk_start.size() - 1) tgt = blk_start.size() - 1;
      off = (blk_start[tgt] - fixes[i].anchor_idx) * 4;
      it.prog[fixes[i].word_idx] = encode(fixes[i].mn, fixes[i].rd, fixes[i].rs1,
                                          fixes[i].rs2, off);
    end
  endfunction

  virtual task body();
    for (int p = 0; p < num_progs; p++) begin
      gen_program($sformatf("random_%0d", p));
      end_prog();
    end
  endtask
endclass

// -----------------------------------------------------------------------------
// Directed: writes to x0 are ignored, x0 always reads as zero
// -----------------------------------------------------------------------------
class rv_x0_seq extends rv_base_seq;
  `uvm_object_utils(rv_x0_seq)
  function new(string name = "rv_x0_seq"); super.new(name); endfunction

  virtual task body();
    begin_prog("x0_writes");
    li(1, 32'h1234_5678);
    emit(RV_ADDI,  0, 1, 0, 5);
    emit(RV_LUI,   0, 0, 0, 20'hABCDE);
    emit(RV_AUIPC, 0, 0, 0, 1);
    emit(RV_ADD,   0, 1, 1);
    emit(RV_MUL,   0, 1, 1);
    emit(RV_DIVU,  0, 1, 1);
    emit(RV_LW,    0, 0, 0, 0);
    emit(RV_JAL,   0, 0, 0, 8);         // link to x0, skip the next instruction
    emit(RV_ADDI,  2, 0, 0, 99);        // skipped
    emit(RV_ADD,   3, 0, 0);
    emit(RV_ADDI,  4, 0, 0, -1);
    emit(RV_SLTU,  5, 0, 1);
    emit(RV_SUB,   6, 0, 1);
    expect_reg(0, 32'h0);
    expect_reg(2, 32'h0);
    expect_reg(3, 32'h0);
    expect_reg(4, 32'hFFFF_FFFF);
    expect_reg(5, 32'h1);
    expect_reg(6, 32'hEDCB_A988);
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// Directed: signed vs unsigned comparison boundaries
// -----------------------------------------------------------------------------
class rv_signed_boundary_seq extends rv_base_seq;
  `uvm_object_utils(rv_signed_boundary_seq)
  function new(string name = "rv_signed_boundary_seq"); super.new(name); endfunction

  virtual task body();
    begin_prog("signed_unsigned_boundaries");
    li(1, 32'h8000_0000);   // INT_MIN
    li(2, 32'h7FFF_FFFF);   // INT_MAX
    li(3, 32'hFFFF_FFFF);   // -1
    li(4, 32'h1);
    emit(RV_SLT,   10, 1, 2);       expect_reg(10, 1);
    emit(RV_SLTU,  11, 1, 2);       expect_reg(11, 0);
    emit(RV_SLT,   12, 3, 0);       expect_reg(12, 1);
    emit(RV_SLTU,  13, 3, 0);       expect_reg(13, 0);
    emit(RV_SLTU,  14, 0, 3);       expect_reg(14, 1);
    emit(RV_SLT,   15, 2, 1);       expect_reg(15, 0);
    emit(RV_SLTI,  16, 1, 0, -1);   expect_reg(16, 1);
    emit(RV_SLTIU, 17, 4, 0, -1);   expect_reg(17, 1);
    emit(RV_SLTIU, 18, 3, 0, -1);   expect_reg(18, 0);
    emit(RV_SLTI,  19, 0, 0, -2048);expect_reg(19, 0);
    emit(RV_SLTIU, 20, 0, 0, 1);    expect_reg(20, 1);
    emit(RV_SLT,   21, 1, 1);       expect_reg(21, 0);
    // Branch boundaries (taken branches skip the following ADDI)
    emit(RV_BLT,  0, 1, 2, 8);  emit(RV_ADDI, 22, 0, 0, 1);  expect_reg(22, 0);
    emit(RV_BLTU, 0, 1, 2, 8);  emit(RV_ADDI, 23, 0, 0, 1);  expect_reg(23, 1);
    emit(RV_BGE,  0, 3, 0, 8);  emit(RV_ADDI, 24, 0, 0, 1);  expect_reg(24, 1);
    emit(RV_BGEU, 0, 3, 0, 8);  emit(RV_ADDI, 25, 0, 0, 1);  expect_reg(25, 0);
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// Directed: arithmetic overflow and M-extension special cases
// -----------------------------------------------------------------------------
class rv_overflow_seq extends rv_base_seq;
  `uvm_object_utils(rv_overflow_seq)
  function new(string name = "rv_overflow_seq"); super.new(name); endfunction

  virtual task body();
    begin_prog("overflow_and_muldiv");
    li(1, 32'h7FFF_FFFF);
    li(2, 32'h8000_0000);
    li(3, 32'hFFFF_FFFF);
    li(4, 32'h1);
    li(5, 32'hFFFF_FFF9);   // -7
    li(6, 32'h2);
    li(7, 32'h0);
    emit(RV_ADD,    10, 1, 4);   expect_reg(10, 32'h8000_0000);
    emit(RV_SUB,    11, 2, 4);   expect_reg(11, 32'h7FFF_FFFF);
    emit(RV_ADD,    12, 3, 4);   expect_reg(12, 32'h0000_0000);
    emit(RV_ADDI,   13, 1, 0, 1);expect_reg(13, 32'h8000_0000);
    emit(RV_MUL,    14, 1, 1);   expect_reg(14, 32'h0000_0001);
    emit(RV_MULH,   15, 1, 1);   expect_reg(15, 32'h3FFF_FFFF);
    emit(RV_MULHU,  16, 3, 3);   expect_reg(16, 32'hFFFF_FFFE);
    emit(RV_MULH,   17, 3, 3);   expect_reg(17, 32'h0000_0000);
    emit(RV_MULHSU, 18, 3, 3);   expect_reg(18, 32'hFFFF_FFFF);
    emit(RV_MULH,   19, 2, 2);   expect_reg(19, 32'h4000_0000);
    emit(RV_MULH,   20, 2, 3);   expect_reg(20, 32'h0000_0000);
    emit(RV_MUL,    21, 2, 3);   expect_reg(21, 32'h8000_0000);
    emit(RV_DIV,    22, 2, 3);   expect_reg(22, 32'h8000_0000);   // overflow
    emit(RV_REM,    23, 2, 3);   expect_reg(23, 32'h0000_0000);   // overflow
    emit(RV_DIV,    24, 1, 7);   expect_reg(24, 32'hFFFF_FFFF);   // divide by zero
    emit(RV_DIVU,   25, 1, 7);   expect_reg(25, 32'hFFFF_FFFF);
    emit(RV_REM,    26, 5, 7);   expect_reg(26, 32'hFFFF_FFF9);
    emit(RV_REMU,   27, 1, 7);   expect_reg(27, 32'h7FFF_FFFF);
    emit(RV_DIV,    28, 5, 6);   expect_reg(28, 32'hFFFF_FFFD);   // -7 / 2 = -3
    emit(RV_REM,    29, 5, 6);   expect_reg(29, 32'hFFFF_FFFF);   // -7 % 2 = -1
    emit(RV_DIVU,   30, 5, 6);   expect_reg(30, 32'h7FFF_FFFC);
    emit(RV_REMU,   31, 5, 6);   expect_reg(31, 32'h0000_0001);
    emit(RV_MULHSU,  9, 2, 3);   expect_reg( 9, 32'h8000_0000);
    emit(RV_DIV,     8, 6, 5);   expect_reg( 8, 32'h0000_0000);   // 2 / -7 = 0
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// Directed: every branch type taken and not taken, plus backward loops
// -----------------------------------------------------------------------------
class rv_branch_seq extends rv_base_seq;
  `uvm_object_utils(rv_branch_seq)
  function new(string name = "rv_branch_seq"); super.new(name); endfunction

  virtual task body();
    begin_prog("branch_taken_not_taken");
    li(1, 5);
    li(2, 32'hFFFF_FFFD);   // -3
    li(3, 5);
    // taken -> skips the poison ADDI (stays 0); not taken -> ADDI executes (1)
    emit(RV_BEQ,  0, 1, 3, 8); emit(RV_ADDI, 10, 0, 0, 1);
    emit(RV_BEQ,  0, 1, 2, 8); emit(RV_ADDI, 11, 0, 0, 1);
    emit(RV_BNE,  0, 1, 2, 8); emit(RV_ADDI, 12, 0, 0, 1);
    emit(RV_BNE,  0, 1, 3, 8); emit(RV_ADDI, 13, 0, 0, 1);
    emit(RV_BLT,  0, 2, 1, 8); emit(RV_ADDI, 14, 0, 0, 1);
    emit(RV_BLT,  0, 1, 2, 8); emit(RV_ADDI, 15, 0, 0, 1);
    emit(RV_BGE,  0, 1, 2, 8); emit(RV_ADDI, 16, 0, 0, 1);
    emit(RV_BGE,  0, 2, 1, 8); emit(RV_ADDI, 17, 0, 0, 1);
    emit(RV_BLTU, 0, 1, 2, 8); emit(RV_ADDI, 18, 0, 0, 1);
    emit(RV_BLTU, 0, 2, 1, 8); emit(RV_ADDI, 19, 0, 0, 1);
    emit(RV_BGEU, 0, 2, 1, 8); emit(RV_ADDI, 20, 0, 0, 1);
    emit(RV_BGEU, 0, 1, 2, 8); emit(RV_ADDI, 21, 0, 0, 1);
    emit(RV_BGE,  0, 1, 3, 8); emit(RV_ADDI, 22, 0, 0, 1);   // equal -> taken
    emit(RV_BGEU, 0, 1, 3, 8); emit(RV_ADDI, 23, 0, 0, 1);   // equal -> taken
    for (int r = 10; r <= 21; r++) expect_reg(r, (r % 2 == 0) ? 0 : 1);
    expect_reg(22, 0);
    expect_reg(23, 0);
    // Backward loop: count x5 up to x6 = 5
    li(5, 0);
    li(6, 5);
    emit(RV_ADDI, 5, 5, 0, 1);
    emit(RV_BNE,  0, 5, 6, -4);
    expect_reg(5, 5);
    // Backward loop: count x7 down from 3 while 0 < x7
    li(7, 3);
    emit(RV_ADDI, 7, 7, 0, -1);
    emit(RV_BLT,  0, 0, 7, -4);
    expect_reg(7, 0);
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// Directed: JAL / JALR link values and targets
// -----------------------------------------------------------------------------
class rv_jump_seq extends rv_base_seq;
  `uvm_object_utils(rv_jump_seq)
  function new(string name = "rv_jump_seq"); super.new(name); endfunction

  virtual task body();
    int unsigned p;
    begin_prog("jump_and_link");
    // JAL ra, +12 : skips two instructions
    p = pc_now();
    emit(RV_JAL, 1, 0, 0, 12);  emit(RV_ADDI, 10, 0, 0, 1);  emit(RV_ADDI, 10, 0, 0, 2);
    expect_reg(1, p + 4);
    expect_reg(10, 0);
    // JAL with a non-ra link register
    p = pc_now();
    emit(RV_JAL, 2, 0, 0, 8);   emit(RV_ADDI, 11, 0, 0, 1);
    expect_reg(2, p + 4);
    expect_reg(11, 0);
    // JALR with an odd offset: bit 0 of the target is cleared
    p = pc_now();
    emit(RV_AUIPC, 3, 0, 0, 0);
    emit(RV_JALR, 4, 3, 0, 13); emit(RV_ADDI, 12, 0, 0, 1);
    expect_reg(3, p);
    expect_reg(4, p + 8);
    expect_reg(12, 0);
    // JALR with rd == rs1: target uses the old rs1 value
    p = pc_now();
    emit(RV_AUIPC, 5, 0, 0, 0);
    emit(RV_JALR, 5, 5, 0, 12); emit(RV_ADDI, 13, 0, 0, 1);
    expect_reg(5, p + 8);
    expect_reg(13, 0);
    // JALR with a negative offset
    p = pc_now();
    emit(RV_AUIPC, 6, 0, 0, 0);
    emit(RV_ADDI, 6, 6, 0, 24);
    emit(RV_JALR, 7, 6, 0, -8); emit(RV_ADDI, 14, 0, 0, 1);
    expect_reg(6, p + 24);
    expect_reg(7, p + 12);
    expect_reg(14, 0);
    // JAL x0 forward and backward
    emit(RV_JAL, 0, 0, 0, 12);
    emit(RV_ADDI, 15, 0, 0, 7);     // reached by the backward jump
    emit(RV_JAL, 0, 0, 0, 8);
    emit(RV_JAL, 0, 0, 0, -8);
    expect_reg(15, 7);
    // JALR with rs1 = x0: absolute target
    p = pc_now();
    emit(RV_JALR, 8, 0, 0, p + 8);  emit(RV_ADDI, 16, 0, 0, 1);
    expect_reg(8, p + 4);
    expect_reg(16, 0);
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// Directed: byte / half / word loads and stores at every legal offset
// -----------------------------------------------------------------------------
class rv_ldst_align_seq extends rv_base_seq;
  `uvm_object_utils(rv_ldst_align_seq)
  function new(string name = "rv_ldst_align_seq"); super.new(name); endfunction

  virtual task body();
    begin_prog("load_store_alignment");
    li(2, 32'h8899_AABB);
    li(1, 32'h100);
    emit(RV_SW,  0, 1, 2, 0);
    emit(RV_LB,  10, 1, 0, 0);   expect_reg(10, 32'hFFFF_FFBB);
    emit(RV_LB,  11, 1, 0, 1);   expect_reg(11, 32'hFFFF_FFAA);
    emit(RV_LB,  12, 1, 0, 2);   expect_reg(12, 32'hFFFF_FF99);
    emit(RV_LB,  13, 1, 0, 3);   expect_reg(13, 32'hFFFF_FF88);
    emit(RV_LBU, 14, 1, 0, 3);   expect_reg(14, 32'h0000_0088);
    emit(RV_LBU, 15, 1, 0, 0);   expect_reg(15, 32'h0000_00BB);
    emit(RV_LH,  16, 1, 0, 0);   expect_reg(16, 32'hFFFF_AABB);
    emit(RV_LH,  17, 1, 0, 2);   expect_reg(17, 32'hFFFF_8899);
    emit(RV_LHU, 18, 1, 0, 2);   expect_reg(18, 32'h0000_8899);
    emit(RV_LHU, 19, 1, 0, 0);   expect_reg(19, 32'h0000_AABB);
    emit(RV_LW,  20, 1, 0, 0);   expect_reg(20, 32'h8899_AABB);
    // Positive values: no sign extension
    li(3, 32'h1122_3344);
    emit(RV_SW,  0, 1, 3, 4);
    emit(RV_LB,  21, 1, 0, 5);   expect_reg(21, 32'h0000_0033);
    emit(RV_LH,  22, 1, 0, 6);   expect_reg(22, 32'h0000_1122);
    emit(RV_LBU, 9,  1, 0, 6);   expect_reg(9,  32'h0000_0022);
    // Byte stores at all four lanes
    li(4, 32'h0000_00CD);
    emit(RV_SW,  0, 1, 0, 8);
    emit(RV_SB,  0, 1, 4, 9);
    emit(RV_SB,  0, 1, 4, 11);
    emit(RV_LW,  23, 1, 0, 8);   expect_reg(23, 32'hCD00_CD00);
    emit(RV_SB,  0, 1, 4, 8);
    emit(RV_SB,  0, 1, 4, 10);
    emit(RV_LW,  27, 1, 0, 8);   expect_reg(27, 32'hCDCD_CDCD);
    // Half stores at both lanes
    li(5, 32'h0000_BEEF);
    emit(RV_SW,  0, 1, 0, 12);
    emit(RV_SH,  0, 1, 5, 14);
    emit(RV_LW,  24, 1, 0, 12);  expect_reg(24, 32'hBEEF_0000);
    emit(RV_SH,  0, 1, 5, 12);
    emit(RV_LW,  25, 1, 0, 12);  expect_reg(25, 32'hBEEF_BEEF);
    emit(RV_LH,  26, 1, 0, 14);  expect_reg(26, 32'hFFFF_BEEF);
    // Negative offsets
    li(6, 32'h200);
    emit(RV_SW,  0, 6, 2, -4);
    emit(RV_LW,  28, 6, 0, -4);  expect_reg(28, 32'h8899_AABB);
    emit(RV_LB,  29, 6, 0, -1);  expect_reg(29, 32'hFFFF_FF88);
    // x0 as the base register
    emit(RV_SW,  0, 0, 3, 16);
    emit(RV_LW,  30, 0, 0, 16);  expect_reg(30, 32'h1122_3344);
    emit(RV_LHU, 31, 0, 0, 18);  expect_reg(31, 32'h0000_1122);
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// Directed: immediate sign extension and shift-amount corners
// -----------------------------------------------------------------------------
class rv_imm_sext_seq extends rv_base_seq;
  `uvm_object_utils(rv_imm_sext_seq)
  function new(string name = "rv_imm_sext_seq"); super.new(name); endfunction

  virtual task body();
    int unsigned p;
    begin_prog("immediate_sign_extension");
    emit(RV_ADDI,  10, 0, 0, -2048);   expect_reg(10, 32'hFFFF_F800);
    emit(RV_ADDI,  11, 0, 0, 2047);    expect_reg(11, 32'h0000_07FF);
    emit(RV_ADDI,  12, 0, 0, -1);      expect_reg(12, 32'hFFFF_FFFF);
    li(1, 32'h0F0F_0F0F);
    emit(RV_XORI,  13, 1, 0, -1);      expect_reg(13, 32'hF0F0_F0F0);
    emit(RV_ANDI,  14, 1, 0, -16);     expect_reg(14, 32'h0F0F_0F00);
    emit(RV_ORI,   15, 0, 0, -2048);   expect_reg(15, 32'hFFFF_F800);
    emit(RV_ORI,   16, 1, 0, 32'h7F0); expect_reg(16, 32'h0F0F_0FFF);
    emit(RV_SLTIU, 17, 1, 0, -2048);   expect_reg(17, 32'h1);
    emit(RV_LUI,   18, 0, 0, 20'hFFFFF); expect_reg(18, 32'hFFFF_F000);
    emit(RV_LUI,   19, 0, 0, 20'h80000); expect_reg(19, 32'h8000_0000);
    emit(RV_LUI,   20, 0, 0, 0);       expect_reg(20, 32'h0);
    p = pc_now();
    emit(RV_AUIPC, 21, 0, 0, 20'hFFFFF); expect_reg(21, p + 32'hFFFF_F000);
    emit(RV_SLLI,  22, 1, 0, 31);      expect_reg(22, 32'h8000_0000);
    emit(RV_SRAI,  23, 19, 0, 31);     expect_reg(23, 32'hFFFF_FFFF);
    emit(RV_SRLI,  24, 19, 0, 31);     expect_reg(24, 32'h0000_0001);
    emit(RV_SRAI,  25, 19, 0, 0);      expect_reg(25, 32'h8000_0000);
    // Register shifts use only rs2[4:0]
    li(2, 32'hFFFF_FFE4);              // low five bits = 4
    emit(RV_SLL,   26, 1, 2);          expect_reg(26, 32'hF0F0_F0F0);
    emit(RV_SRA,   27, 19, 2);         expect_reg(27, 32'hF800_0000);
    emit(RV_SRL,   28, 19, 2);         expect_reg(28, 32'h0800_0000);
    // Most-negative load/store offsets
    li(3, 32'h300);
    emit(RV_SW,    0, 3, 1, -2048);
    emit(RV_LW,    29, 3, 0, -2048);   expect_reg(29, 32'h0F0F_0F0F);
    emit(RV_SH,    0, 0, 1, 2046);
    emit(RV_LHU,   30, 0, 0, 2046);    expect_reg(30, 32'h0000_0F0F);
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// Directed: every R-type ALU / M op across all operand-corner pairs
// -----------------------------------------------------------------------------
class rv_operand_corner_seq extends rv_base_seq;
  `uvm_object_utils(rv_operand_corner_seq)
  function new(string name = "rv_operand_corner_seq"); super.new(name); endfunction

  virtual task body();
    bit [31:0] corners[7] = '{32'h0, 32'h1, 32'hFFFF_FFFF, 32'h8000_0000,
                              32'h7FFF_FFFF, 32'h5, 32'hFFFF_FFF9};
    rv_mn_e ops[$] = '{RV_ADD, RV_SUB, RV_SLL, RV_SLT, RV_SLTU, RV_XOR, RV_SRL,
                       RV_SRA, RV_OR, RV_AND, RV_MUL, RV_MULH, RV_MULHSU,
                       RV_MULHU, RV_DIV, RV_DIVU, RV_REM, RV_REMU};
    int n = 0;
    begin_prog("operand_corners");
    for (int i = 0; i < 7; i++) li(i + 1, corners[i]);
    foreach (ops[k])
      for (int i = 1; i <= 7; i++)
        for (int j = 1; j <= 7; j++) begin
          emit(ops[k], 8 + (n % 24), i, j);
          n++;
        end
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// FENCE / ECALL / EBREAK retire as no-ops
// -----------------------------------------------------------------------------
class rv_system_seq extends rv_base_seq;
  `uvm_object_utils(rv_system_seq)
  function new(string name = "rv_system_seq"); super.new(name); endfunction

  virtual task body();
    begin_prog("fence_ecall_ebreak");
    li(1, 32'hCAFE_F00D);
    emit(RV_FENCE);
    emit(RV_ECALL);
    emit(RV_EBREAK);
    emit(RV_ADDI, 2, 1, 0, 1);   expect_reg(2, 32'hCAFE_F00E);
    expect_reg(1, 32'hCAFE_F00D);
    end_prog();
  endtask
endclass

// -----------------------------------------------------------------------------
// All directed sequences back to back
// -----------------------------------------------------------------------------
class rv_directed_all_seq extends rv_base_seq;
  `uvm_object_utils(rv_directed_all_seq)
  function new(string name = "rv_directed_all_seq"); super.new(name); endfunction

  virtual task body();
    rv_x0_seq              s0 = rv_x0_seq::type_id::create("s0");
    rv_signed_boundary_seq s1 = rv_signed_boundary_seq::type_id::create("s1");
    rv_overflow_seq        s2 = rv_overflow_seq::type_id::create("s2");
    rv_branch_seq          s3 = rv_branch_seq::type_id::create("s3");
    rv_jump_seq            s4 = rv_jump_seq::type_id::create("s4");
    rv_ldst_align_seq      s5 = rv_ldst_align_seq::type_id::create("s5");
    rv_imm_sext_seq        s6 = rv_imm_sext_seq::type_id::create("s6");
    rv_operand_corner_seq  s7 = rv_operand_corner_seq::type_id::create("s7");
    rv_system_seq          s8 = rv_system_seq::type_id::create("s8");
    s0.start(m_sequencer, this);
    s1.start(m_sequencer, this);
    s2.start(m_sequencer, this);
    s3.start(m_sequencer, this);
    s4.start(m_sequencer, this);
    s5.start(m_sequencer, this);
    s6.start(m_sequencer, this);
    s7.start(m_sequencer, this);
    s8.start(m_sequencer, this);
  endtask
endclass
