// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_regfile.sv
// Description    : 32 x 32-bit register file, two asynchronous read ports and
//                  one synchronous write port. x0 is hard-wired to zero:
//                  writes to x0 are ignored and reads of x0 return 0.
//                  All registers clear on reset.
// Ports          : clk    (in)  clock
//                  rst_n  (in)  active-low asynchronous reset
//                  raddr1 (in)  read address 1
//                  raddr2 (in)  read address 2
//                  rdata1 (out) read data 1
//                  rdata2 (out) read data 2
//                  we     (in)  write enable
//                  waddr  (in)  write address
//                  wdata  (in)  write data
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_regfile (
  input  logic        clk,
  input  logic        rst_n,
  input  logic [4:0]  raddr1,
  input  logic [4:0]  raddr2,
  output logic [31:0] rdata1,
  output logic [31:0] rdata2,
  input  logic        we,
  input  logic [4:0]  waddr,
  input  logic [31:0] wdata
);

  logic [31:0] regs [0:31];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < 32; i++) regs[i] <= 32'b0;
    end else if (we && (waddr != 5'd0)) begin
      regs[waddr] <= wdata;
    end
  end

  assign rdata1 = (raddr1 == 5'd0) ? 32'b0 : regs[raddr1];
  assign rdata2 = (raddr2 == 5'd0) ? 32'b0 : regs[raddr2];

endmodule
