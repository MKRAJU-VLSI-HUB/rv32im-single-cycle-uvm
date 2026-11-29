// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_driver.sv
// Description    : Driver. For each program item it holds the core in reset,
//                  loads the instruction memory (unused words = NOP) and the
//                  data memory through the interface, announces the program
//                  to the scoreboard, releases reset and runs until the halt
//                  instruction (jal x0,0) retires or the cycle budget expires.
//                  It then tells the scoreboard to check final state.
// Ports          : None (UVM component; uses virtual interface rv_if)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_driver extends uvm_driver #(rv_program_item);
  `uvm_component_utils(rv_driver)

  virtual rv_if vif;

  uvm_analysis_port #(rv_program_item) start_ap;   // program is about to run
  uvm_analysis_port #(rv_program_item) done_ap;    // program finished

  bit timed_out;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    start_ap = new("start_ap", this);
    done_ap  = new("done_ap", this);
    if (!uvm_config_db#(virtual rv_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual interface rv_if not set")
  endfunction

  task run_phase(uvm_phase phase);
    vif.rst_n <= 1'b0;
    forever begin
      seq_item_port.get_next_item(req);
      run_program(req);
      seq_item_port.item_done();
    end
  endtask

  task run_program(rv_program_item it);
    int unsigned cycles;

    // Hold reset and load memories
    @(posedge vif.clk);
    vif.rst_n <= 1'b0;
    for (int i = 0; i < MEM_WORDS; i++) vif.imem[i] = NOP_INSN;
    foreach (it.prog[i]) vif.imem[i] = it.prog[i];
    for (int i = 0; i < MEM_WORDS; i++) vif.dmem[i] = it.dmem_init[i];
    start_ap.write(it);
    repeat (3) @(posedge vif.clk);
    vif.rst_n <= 1'b1;

    // Run until the halt instruction retires
    cycles    = 0;
    timed_out = 1'b0;
    forever begin
      @(vif.mon_cb);
      if (vif.mon_cb.rst_n && vif.mon_cb.commit_valid &&
          vif.mon_cb.commit_insn == HALT_INSN) break;
      cycles++;
      if (cycles >= it.max_cycles) begin
        timed_out = 1'b1;
        `uvm_error("TIMEOUT", $sformatf("%s did not reach halt in %0d cycles",
                                        it.tag, it.max_cycles))
        break;
      end
    end

    // Let the monitor/scoreboard consume the last commit, check final state
    // (the core keeps looping on the halt, which changes no state), then reset
    repeat (2) @(posedge vif.clk);
    done_ap.write(it);
    vif.rst_n <= 1'b0;
    `uvm_info("DRV", $sformatf("finished %s (%0d cycles)", it.convert2string(), cycles), UVM_MEDIUM)
  endtask
endclass
