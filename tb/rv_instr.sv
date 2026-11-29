// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_instr.sv
// Description    : Constrained-random instruction. Picks any legal RV32IM
//                  mnemonic with register and immediate constraints:
//                  register choice biased toward x0..x7 (creates dependencies
//                  and x0 writes), immediates biased toward corner values,
//                  memory offsets kept naturally aligned, and branch/jump
//                  targets expressed as a forward distance in blocks so that
//                  every program terminates.
// Ports          : None (UVM object)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_instr extends uvm_object;
  `uvm_object_utils(rv_instr)

  rand rv_mn_e      mn;
  rand bit [4:0]    rd, rs1, rs2;
  rand int          imm;
  rand int          base;        // base address loaded into rs1 for loads/stores
  rand int unsigned skip;        // branch/jump target = this many blocks ahead
  rand bit          same_src;    // branch compares a register with itself

  bit narrow_regs = 1;           // knob: bias registers toward x0..x7

  constraint c_legal { mn != RV_ILLEGAL; }

  // FENCE/ECALL/EBREAK are simple no-ops: keep them rare
  constraint c_mix {
    mn dist { [RV_LUI:RV_AND] :/ 85, [RV_FENCE:RV_EBREAK] :/ 3, [RV_MUL:RV_REMU] :/ 12 };
  }

  constraint c_regs {
    if (narrow_regs) {
      rd  dist { [0:7] :/ 80, [8:31] :/ 20 };
      rs1 dist { [0:7] :/ 80, [8:31] :/ 20 };
      rs2 dist { [0:7] :/ 80, [8:31] :/ 20 };
    }
  }

  constraint c_same_src { same_src dist { 1 := 1, 0 := 3 }; }

  constraint c_branch {
    mn inside {RV_BEQ, RV_BNE, RV_BLT, RV_BGE, RV_BLTU, RV_BGEU} && same_src -> rs2 == rs1;
    mn == RV_JALR -> rs1 != 0;
    skip inside {[2:6]};
  }

  constraint c_imm {
    if (mn inside {RV_ADDI, RV_SLTI, RV_SLTIU, RV_XORI, RV_ORI, RV_ANDI})
      imm dist { -2048 :/ 4, -1 :/ 4, 0 :/ 4, 1 :/ 4, 2047 :/ 4, [-2048:2047] :/ 80 };
    else if (mn inside {RV_SLLI, RV_SRLI, RV_SRAI})
      imm dist { 0 :/ 10, 31 :/ 10, [0:31] :/ 80 };
    else if (mn inside {RV_LUI, RV_AUIPC})
      imm dist { 0 :/ 5, 20'hFFFFF :/ 5, [0:20'hFFFFF] :/ 90 };
    else if (mn inside {RV_LW, RV_SW})
      { imm inside {[-2048:2047]}; (imm & 3) == 0; }
    else if (mn inside {RV_LH, RV_LHU, RV_SH})
      { imm inside {[-2048:2047]}; (imm & 1) == 0; }
    else if (mn inside {RV_LB, RV_LBU, RV_SB})
      imm inside {[-2048:2047]};
    else
      imm == 0;     // R-type, no-ops; branch/jump offsets are filled in later
  }

  constraint c_base { base inside {[-2048:2044]}; (base & 3) == 0; }

  function new(string name = "rv_instr");
    super.new(name);
  endfunction
endclass
