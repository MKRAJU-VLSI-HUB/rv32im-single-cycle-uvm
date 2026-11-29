// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_sequencer.sv
// Description    : Sequencer for rv_program_item (one item = one program).
// Ports          : None (UVM component)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_sequencer extends uvm_sequencer #(rv_program_item);
  `uvm_component_utils(rv_sequencer)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass
