// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_if.sv
// Description    : DUT interface. Carries the reset, the instruction/data
//                  memory buses and the commit port, and holds the testbench
//                  memory models: a 16 KB instruction memory and a 16 KB data
//                  memory (word index = addr[13:2], combinational read,
//                  byte-strobed synchronous write). The driver loads both
//                  memories; the monitor samples the commit port through a
//                  clocking block. rf[] mirrors the DUT register file for the
//                  end-of-program state check.
// Ports          : clk (in) testbench clock
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
interface rv_if (input logic clk);

  logic        rst_n;

  // Instruction memory bus
  logic [31:0] imem_addr;
  logic [31:0] imem_rdata;

  // Data memory bus
  logic [31:0] dmem_addr;
  logic [31:0] dmem_wdata;
  logic [3:0]  dmem_wstrb;
  logic        dmem_we;
  logic        dmem_re;
  logic [31:0] dmem_rdata;

  // Commit port
  logic        commit_valid;
  logic [31:0] commit_pc;
  logic [31:0] commit_insn;
  logic [31:0] commit_next_pc;
  logic        commit_rd_we;
  logic [4:0]  commit_rd;
  logic [31:0] commit_rd_wdata;
  logic [31:0] commit_rs1_rdata;
  logic [31:0] commit_rs2_rdata;
  logic        commit_mem_we;
  logic        commit_mem_re;
  logic [31:0] commit_mem_addr;
  logic [31:0] commit_mem_wdata;
  logic [3:0]  commit_mem_wstrb;

  // Mirror of the DUT register file (driven in tb_top)
  logic [31:0] rf [0:31];

  // ---------------------------------------------------------------------------
  // Memory models
  // ---------------------------------------------------------------------------
  logic [31:0] imem [0:4095];
  logic [31:0] dmem [0:4095];

  assign imem_rdata = imem[imem_addr[13:2]];
  assign dmem_rdata = dmem[dmem_addr[13:2]];

  always @(posedge clk) begin
    if (dmem_we) begin
      for (int i = 0; i < 4; i++)
        if (dmem_wstrb[i]) dmem[dmem_addr[13:2]][8*i +: 8] <= dmem_wdata[8*i +: 8];
    end
  end

  // ---------------------------------------------------------------------------
  // Monitor clocking block: samples values just before the clock edge
  // ---------------------------------------------------------------------------
  clocking mon_cb @(posedge clk);
    default input #1step;
    input rst_n;
    input commit_valid, commit_pc, commit_insn, commit_next_pc;
    input commit_rd_we, commit_rd, commit_rd_wdata;
    input commit_rs1_rdata, commit_rs2_rdata;
    input commit_mem_we, commit_mem_re, commit_mem_addr;
    input commit_mem_wdata, commit_mem_wstrb;
  endclocking

endinterface
