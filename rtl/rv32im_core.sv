// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_core.sv
// Description    : Single-cycle RV32IM core (Harvard). Every instruction is
//                  fetched, decoded, executed, accesses memory and writes back
//                  in one clock cycle. Instruction and data memories are
//                  external with combinational read and synchronous write.
//                  A commit (retirement) port reports every executed
//                  instruction for verification.
// Ports          : clk              (in)  clock
//                  rst_n            (in)  active-low asynchronous reset
//                  imem_addr        (out) instruction fetch address (= PC)
//                  imem_rdata       (in)  fetched instruction
//                  dmem_addr        (out) data memory byte address
//                  dmem_wdata       (out) store data (lane aligned)
//                  dmem_wstrb       (out) store byte strobes
//                  dmem_we          (out) store enable
//                  dmem_re          (out) load enable
//                  dmem_rdata       (in)  load data word
//                  commit_valid     (out) an instruction retires this cycle
//                  commit_pc        (out) PC of retiring instruction
//                  commit_insn      (out) retiring instruction word
//                  commit_next_pc   (out) PC of the next instruction
//                  commit_rd_we     (out) rd written (never for x0)
//                  commit_rd        (out) destination register
//                  commit_rd_wdata  (out) value written to rd
//                  commit_rs1_rdata (out) rs1 operand value
//                  commit_rs2_rdata (out) rs2 operand value
//                  commit_mem_we    (out) store performed
//                  commit_mem_re    (out) load performed
//                  commit_mem_addr  (out) memory byte address
//                  commit_mem_wdata (out) store data
//                  commit_mem_wstrb (out) store strobes
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_core
  import rv32im_pkg::*;
#(
  parameter logic [31:0] RESET_PC = 32'h0000_0000
) (
  input  logic        clk,
  input  logic        rst_n,
  // Instruction memory
  output logic [31:0] imem_addr,
  input  logic [31:0] imem_rdata,
  // Data memory
  output logic [31:0] dmem_addr,
  output logic [31:0] dmem_wdata,
  output logic [3:0]  dmem_wstrb,
  output logic        dmem_we,
  output logic        dmem_re,
  input  logic [31:0] dmem_rdata,
  // Commit port
  output logic        commit_valid,
  output logic [31:0] commit_pc,
  output logic [31:0] commit_insn,
  output logic [31:0] commit_next_pc,
  output logic        commit_rd_we,
  output logic [4:0]  commit_rd,
  output logic [31:0] commit_rd_wdata,
  output logic [31:0] commit_rs1_rdata,
  output logic [31:0] commit_rs2_rdata,
  output logic        commit_mem_we,
  output logic        commit_mem_re,
  output logic [31:0] commit_mem_addr,
  output logic [31:0] commit_mem_wdata,
  output logic [3:0]  commit_mem_wstrb
);

  // ---------------------------------------------------------------------------
  // Signals
  // ---------------------------------------------------------------------------
  logic [31:0] pc, pc_plus4, next_pc;
  logic [31:0] insn;
  logic [4:0]  rs1, rs2, rd;
  logic [2:0]  funct3;

  alu_op_t     alu_op;
  imm_t        imm_type;
  wb_sel_t     wb_sel;
  logic        a_sel_pc, b_sel_imm, reg_write, mem_read, mem_write;
  logic        branch, jal, jalr, uses_rs1, uses_rs2, illegal;

  logic [31:0] imm, rs1_val, rs2_val;
  logic [31:0] alu_a, alu_b, alu_y;
  logic        br_taken;
  logic [31:0] load_data, st_wdata, rd_wdata;
  logic [3:0]  st_wstrb;
  logic        ls_misaligned;
  logic        rf_we;

  // ---------------------------------------------------------------------------
  // Fetch
  // ---------------------------------------------------------------------------
  assign imem_addr = pc;
  assign insn      = imem_rdata;
  assign pc_plus4  = pc + 32'd4;

  assign rs1    = insn[19:15];
  assign rs2    = insn[24:20];
  assign rd     = insn[11:7];
  assign funct3 = insn[14:12];

  // ---------------------------------------------------------------------------
  // Decode
  // ---------------------------------------------------------------------------
  rv32im_decoder u_decoder (
    .insn      (insn),
    .alu_op    (alu_op),
    .imm_type  (imm_type),
    .a_sel_pc  (a_sel_pc),
    .b_sel_imm (b_sel_imm),
    .reg_write (reg_write),
    .mem_read  (mem_read),
    .mem_write (mem_write),
    .branch    (branch),
    .jal       (jal),
    .jalr      (jalr),
    .wb_sel    (wb_sel),
    .uses_rs1  (uses_rs1),
    .uses_rs2  (uses_rs2),
    .illegal   (illegal)
  );

  rv32im_imm_gen u_imm_gen (
    .insn     (insn),
    .imm_type (imm_type),
    .imm      (imm)
  );

  rv32im_regfile u_rf (
    .clk    (clk),
    .rst_n  (rst_n),
    .raddr1 (rs1),
    .raddr2 (rs2),
    .rdata1 (rs1_val),
    .rdata2 (rs2_val),
    .we     (rf_we),
    .waddr  (rd),
    .wdata  (rd_wdata)
  );

  // ---------------------------------------------------------------------------
  // Execute
  // ---------------------------------------------------------------------------
  assign alu_a = a_sel_pc  ? pc  : rs1_val;
  assign alu_b = b_sel_imm ? imm : rs2_val;

  rv32im_alu u_alu (
    .op (alu_op),
    .a  (alu_a),
    .b  (alu_b),
    .y  (alu_y)
  );

  rv32im_branch_unit u_branch (
    .funct3 (funct3),
    .rs1    (rs1_val),
    .rs2    (rs2_val),
    .taken  (br_taken)
  );

  // Next PC
  always_comb begin
    if (jal || (branch && br_taken)) next_pc = pc + imm;
    else if (jalr)                   next_pc = alu_y & ~32'd1;
    else                             next_pc = pc_plus4;
  end

  // ---------------------------------------------------------------------------
  // Memory
  // ---------------------------------------------------------------------------
  rv32im_lsu u_lsu (
    .funct3     (funct3),
    .addr       (alu_y),
    .store_data (rs2_val),
    .mem_rdata  (dmem_rdata),
    .wdata      (st_wdata),
    .wstrb      (st_wstrb),
    .load_data  (load_data),
    .misaligned (ls_misaligned)
  );

  assign dmem_addr  = alu_y;
  assign dmem_wdata = st_wdata;
  assign dmem_wstrb = mem_write ? st_wstrb : 4'b0000;
  assign dmem_we    = mem_write & rst_n;
  assign dmem_re    = mem_read  & rst_n;

  // ---------------------------------------------------------------------------
  // Write-back
  // ---------------------------------------------------------------------------
  always_comb begin
    case (wb_sel)
      WB_MEM:  rd_wdata = load_data;
      WB_PC4:  rd_wdata = pc_plus4;
      default: rd_wdata = alu_y;
    endcase
  end

  assign rf_we = reg_write & rst_n;

  // ---------------------------------------------------------------------------
  // PC register
  // ---------------------------------------------------------------------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) pc <= RESET_PC;
    else        pc <= next_pc;
  end

  // ---------------------------------------------------------------------------
  // Commit port (one instruction retires every cycle out of reset)
  // ---------------------------------------------------------------------------
  assign commit_valid     = rst_n;
  assign commit_pc        = pc;
  assign commit_insn      = insn;
  assign commit_next_pc   = next_pc;
  assign commit_rd_we     = rf_we && (rd != 5'd0);
  assign commit_rd        = rd;
  assign commit_rd_wdata  = rd_wdata;
  assign commit_rs1_rdata = rs1_val;
  assign commit_rs2_rdata = rs2_val;
  assign commit_mem_we    = dmem_we;
  assign commit_mem_re    = dmem_re;
  assign commit_mem_addr  = dmem_addr;
  assign commit_mem_wdata = dmem_wdata;
  assign commit_mem_wstrb = dmem_wstrb;

endmodule
