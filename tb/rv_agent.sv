// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_agent.sv
// Description    : Active agent bundling the sequencer, driver and monitor.
// Ports          : None (UVM component)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_agent extends uvm_agent;
  `uvm_component_utils(rv_agent)

  rv_sequencer sqr;
  rv_driver    drv;
  rv_monitor   mon;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    sqr = rv_sequencer::type_id::create("sqr", this);
    drv = rv_driver::type_id::create("drv", this);
    mon = rv_monitor::type_id::create("mon", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(sqr.seq_item_export);
  endfunction
endclass
