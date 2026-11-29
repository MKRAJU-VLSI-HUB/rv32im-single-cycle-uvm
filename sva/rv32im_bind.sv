// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_bind.sv
// Description    : Bind file. Attaches the SVA checkers to the RTL without
//                  touching the RTL source: core checker and ALU checker into
//                  every rv32im_core, register-file checker into every
//                  rv32im_regfile.
// Ports          : None (bind statements)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_bind;

  bind rv32im_core rv32im_core_sva #(.RESET_PC(RESET_PC)) u_core_sva (
    .clk              (clk),
    .rst_n            (rst_n),
    .pc               (pc),
    .next_pc          (next_pc),
    .pc_plus4         (pc_plus4),
    .imm              (imm),
    .alu_y            (alu_y),
    .jal              (jal),
    .jalr             (jalr),
    .branch           (branch),
    .br_taken         (br_taken),
    .dmem_we          (dmem_we),
    .dmem_re          (dmem_re),
    .dmem_wstrb       (dmem_wstrb),
    .ls_misaligned    (ls_misaligned),
    .commit_valid     (commit_valid),
    .commit_pc        (commit_pc),
    .commit_insn      (commit_insn),
    .commit_next_pc   (commit_next_pc),
    .commit_rd_we     (commit_rd_we),
    .commit_rd        (commit_rd),
    .commit_rd_wdata  (commit_rd_wdata),
    .commit_mem_we    (commit_mem_we),
    .commit_mem_re    (commit_mem_re),
    .commit_mem_addr  (commit_mem_addr),
    .commit_mem_wdata (commit_mem_wdata),
    .commit_mem_wstrb (commit_mem_wstrb)
  );

  bind rv32im_core rv32im_alu_sva u_alu_sva (
    .clk   (clk),
    .rst_n (rst_n),
    .op    (alu_op),
    .a     (alu_a),
    .b     (alu_b),
    .y     (alu_y)
  );

  bind rv32im_regfile rv32im_regfile_sva u_rf_sva (
    .clk       (clk),
    .rst_n     (rst_n),
    .we        (we),
    .waddr     (waddr),
    .wdata     (wdata),
    .x0_value  (regs[0]),
    .raddr1    (raddr1),
    .rdata1    (rdata1),
    .raddr2    (raddr2),
    .rdata2    (rdata2),
    .regs_flat (regs)
  );

endmodule
