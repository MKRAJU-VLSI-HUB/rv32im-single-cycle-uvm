// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_program_item.sv
// Description    : Sequence item = one complete test program: the instruction
//                  image, the initial data-memory image, optional known-answer
//                  register expectations (used by directed tests to check the
//                  reference model itself) and a cycle budget.
// Ports          : None (UVM sequence item)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_program_item extends uvm_sequence_item;
  `uvm_object_utils(rv_program_item)

  string       tag;                       // human-readable program name
  bit [31:0]   prog[$];                   // instruction words from address 0
  bit [31:0]   dmem_init[MEM_WORDS];      // initial data memory
  int unsigned max_cycles = 20000;        // timeout budget

  // Known-answer checks: register exp_reg_idx[i] must equal exp_reg_val[i]
  int unsigned exp_reg_idx[$];
  bit [31:0]   exp_reg_val[$];

  function new(string name = "rv_program_item");
    super.new(name);
  endfunction

  function void add_expect(int unsigned r, bit [31:0] v);
    exp_reg_idx.push_back(r);
    exp_reg_val.push_back(v);
  endfunction

  virtual function string convert2string();
    return $sformatf("%s: %0d instructions, %0d known-answer checks",
                     tag, prog.size(), exp_reg_idx.size());
  endfunction
endclass
