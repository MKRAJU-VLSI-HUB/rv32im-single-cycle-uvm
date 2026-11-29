// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_commit_item.sv
// Description    : One retired instruction as seen on the commit port (from
//                  the monitor) or as predicted by the reference model.
// Ports          : None (UVM sequence item)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_commit_item extends uvm_sequence_item;
  `uvm_object_utils(rv_commit_item)

  bit [31:0] pc;
  bit [31:0] insn;
  bit [31:0] next_pc;
  bit        rd_we;
  bit [4:0]  rd;
  bit [31:0] rd_wdata;
  bit [31:0] rs1_rdata;
  bit [31:0] rs2_rdata;
  bit        mem_we;
  bit        mem_re;
  bit [31:0] mem_addr;
  bit [31:0] mem_wdata;
  bit [3:0]  mem_wstrb;

  function new(string name = "rv_commit_item");
    super.new(name);
  endfunction

  // Store data restricted to the enabled byte lanes
  function bit [31:0] masked_wdata();
    bit [31:0] m;
    for (int i = 0; i < 4; i++) m[8*i +: 8] = mem_wstrb[i] ? 8'hFF : 8'h00;
    return mem_wdata & m;
  endfunction

  virtual function string convert2string();
    string s;
    s = $sformatf("pc=%08h insn=%08h (%s) next_pc=%08h", pc, insn,
                  decode(insn).name(), next_pc);
    if (rd_we)  s = {s, $sformatf(" x%0d<=%08h", rd, rd_wdata)};
    if (mem_we) s = {s, $sformatf(" ST[%08h] strb=%b data=%08h", mem_addr, mem_wstrb, mem_wdata)};
    if (mem_re) s = {s, $sformatf(" LD[%08h]", mem_addr)};
    return s;
  endfunction
endclass
