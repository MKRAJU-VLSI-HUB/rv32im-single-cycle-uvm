// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_pkg.sv
// Description    : Shared constants and enumerations for the single-cycle
//                  RV32IM core: base opcodes, ALU operation codes, immediate
//                  formats and write-back source selects.
// Ports          : None (package)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
package rv32im_pkg;

  // ---------------------------------------------------------------------------
  // Base opcodes (insn[6:0])
  // ---------------------------------------------------------------------------
  localparam logic [6:0] OP_LUI    = 7'b0110111;
  localparam logic [6:0] OP_AUIPC  = 7'b0010111;
  localparam logic [6:0] OP_JAL    = 7'b1101111;
  localparam logic [6:0] OP_JALR   = 7'b1100111;
  localparam logic [6:0] OP_BRANCH = 7'b1100011;
  localparam logic [6:0] OP_LOAD   = 7'b0000011;
  localparam logic [6:0] OP_STORE  = 7'b0100011;
  localparam logic [6:0] OP_IMM    = 7'b0010011;
  localparam logic [6:0] OP_REG    = 7'b0110011;
  localparam logic [6:0] OP_FENCE  = 7'b0001111;
  localparam logic [6:0] OP_SYSTEM = 7'b1110011;

  // funct7 values
  localparam logic [6:0] F7_BASE = 7'b0000000;
  localparam logic [6:0] F7_ALT  = 7'b0100000;   // SUB / SRA / SRAI
  localparam logic [6:0] F7_MULDIV = 7'b0000001; // M extension

  // ---------------------------------------------------------------------------
  // ALU operations (RV32I + M extension)
  // ---------------------------------------------------------------------------
  typedef enum logic [4:0] {
    ALU_ADD, ALU_SUB, ALU_SLL, ALU_SLT, ALU_SLTU,
    ALU_XOR, ALU_SRL, ALU_SRA, ALU_OR,  ALU_AND,
    ALU_PASSB,                                   // y = b (used by LUI)
    ALU_MUL, ALU_MULH, ALU_MULHSU, ALU_MULHU,
    ALU_DIV, ALU_DIVU, ALU_REM,  ALU_REMU
  } alu_op_t;

  // Immediate formats
  typedef enum logic [2:0] { IMM_I, IMM_S, IMM_B, IMM_U, IMM_J } imm_t;

  // Write-back source
  typedef enum logic [1:0] { WB_ALU, WB_MEM, WB_PC4 } wb_sel_t;

endpackage
