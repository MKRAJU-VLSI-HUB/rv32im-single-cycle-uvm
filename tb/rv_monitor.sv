// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_monitor.sv
// Description    : Monitor. Samples the commit port through the clocking block
//                  and publishes one rv_commit_item per retired instruction.
// Ports          : None (UVM component; uses virtual interface rv_if)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_monitor extends uvm_monitor;
  `uvm_component_utils(rv_monitor)

  virtual rv_if vif;
  uvm_analysis_port #(rv_commit_item) ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db#(virtual rv_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual interface rv_if not set")
  endfunction

  task run_phase(uvm_phase phase);
    rv_commit_item t;
    forever begin
      @(vif.mon_cb);
      if (vif.mon_cb.rst_n === 1'b1 && vif.mon_cb.commit_valid === 1'b1) begin
        t = rv_commit_item::type_id::create("t");
        t.pc        = vif.mon_cb.commit_pc;
        t.insn      = vif.mon_cb.commit_insn;
        t.next_pc   = vif.mon_cb.commit_next_pc;
        t.rd_we     = vif.mon_cb.commit_rd_we;
        t.rd        = vif.mon_cb.commit_rd;
        t.rd_wdata  = vif.mon_cb.commit_rd_wdata;
        t.rs1_rdata = vif.mon_cb.commit_rs1_rdata;
        t.rs2_rdata = vif.mon_cb.commit_rs2_rdata;
        t.mem_we    = vif.mon_cb.commit_mem_we;
        t.mem_re    = vif.mon_cb.commit_mem_re;
        t.mem_addr  = vif.mon_cb.commit_mem_addr;
        t.mem_wdata = vif.mon_cb.commit_mem_wdata;
        t.mem_wstrb = vif.mon_cb.commit_mem_wstrb;
        ap.write(t);
      end
    end
  endtask
endclass
