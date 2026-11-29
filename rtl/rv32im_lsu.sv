// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv32im_lsu.sv
// Description    : Load/store formatting unit. For stores it places the byte /
//                  half / word on the correct byte lanes and builds the byte
//                  strobe. For loads it selects and sign/zero-extends the data
//                  from the 32-bit memory word. Only naturally aligned accesses
//                  are supported; 'misaligned' flags any other access.
// Ports          : funct3     (in)  access size/sign (insn[14:12])
//                  addr       (in)  byte address
//                  store_data (in)  rs2 value for stores
//                  mem_rdata  (in)  32-bit word read from data memory
//                  wdata      (out) lane-aligned store data
//                  wstrb      (out) byte write strobes
//                  load_data  (out) extended load result
//                  misaligned (out) access is not naturally aligned
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
module rv32im_lsu (
  input  logic [2:0]  funct3,
  input  logic [31:0] addr,
  input  logic [31:0] store_data,
  input  logic [31:0] mem_rdata,
  output logic [31:0] wdata,
  output logic [3:0]  wstrb,
  output logic [31:0] load_data,
  output logic        misaligned
);

  logic [1:0]  ofs;
  logic [31:0] shifted;

  assign ofs     = addr[1:0];
  assign shifted = mem_rdata >> {ofs, 3'b000};   // selected byte/half moves to bit 0

  // Store path
  always_comb begin
    case (funct3[1:0])
      2'b00: begin                                // SB
        wdata = {4{store_data[7:0]}};
        wstrb = 4'b0001 << ofs;
      end
      2'b01: begin                                // SH
        wdata = {2{store_data[15:0]}};
        wstrb = 4'b0011 << ofs;
      end
      default: begin                              // SW
        wdata = store_data;
        wstrb = 4'b1111;
      end
    endcase
  end

  // Load path
  always_comb begin
    case (funct3)
      3'b000:  load_data = {{24{shifted[7]}},  shifted[7:0]};    // LB
      3'b001:  load_data = {{16{shifted[15]}}, shifted[15:0]};   // LH
      3'b100:  load_data = {24'b0, shifted[7:0]};                // LBU
      3'b101:  load_data = {16'b0, shifted[15:0]};               // LHU
      default: load_data = mem_rdata;                            // LW
    endcase
  end

  assign misaligned = ((funct3[1:0] == 2'b01) && ofs[0]) ||
                      ((funct3[1:0] == 2'b10) && (ofs != 2'b00));

endmodule
