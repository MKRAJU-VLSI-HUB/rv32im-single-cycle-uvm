// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_tests.sv
// Description    : UVM tests. rv_base_test builds the environment, runs the
//                  sequence returned by make_seq() and prints TEST PASSED /
//                  TEST FAILED from the UVM error count (scoreboard + SVA).
//                  One test per directed category, a random test, and
//                  rv_regression_test that runs everything in one simulation
//                  for coverage closure.
//                  Plusargs: +NUM_PROGS=<n> +BODY_BLOCKS=<n> for random tests.
// Ports          : None (UVM tests)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_base_test extends uvm_test;
  `uvm_component_utils(rv_base_test)

  rv_env env;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = rv_env::type_id::create("env", this);
  endfunction

  virtual function uvm_sequence_base make_seq();
    return null;
  endfunction

  function rv_random_seq make_random(int unsigned def_progs);
    rv_random_seq s = rv_random_seq::type_id::create("rand_seq");
    int unsigned v;
    s.num_progs = def_progs;
    if ($value$plusargs("NUM_PROGS=%d", v))   s.num_progs   = v;
    if ($value$plusargs("BODY_BLOCKS=%d", v)) s.body_blocks = v;
    return s;
  endfunction

  task run_phase(uvm_phase phase);
    uvm_sequence_base seq;
    phase.raise_objection(this);
    seq = make_seq();
    if (seq == null) `uvm_fatal("TEST", "no sequence for this test")
    seq.start(env.agent.sqr);
    phase.drop_objection(this);
  endtask

  function void report_phase(uvm_phase phase);
    uvm_report_server rs = uvm_report_server::get_server();
    int errs = rs.get_severity_count(UVM_ERROR) + rs.get_severity_count(UVM_FATAL);
    if (errs == 0 && env.sb.n_commits > 0)
      `uvm_info("RESULT", $sformatf("*** TEST PASSED *** %s", get_type_name()), UVM_NONE)
    else
      `uvm_info("RESULT", $sformatf("*** TEST FAILED *** %s (%0d errors)", get_type_name(), errs), UVM_NONE)
  endfunction
endclass

// Directed tests --------------------------------------------------------------
class rv_x0_test extends rv_base_test;
  `uvm_component_utils(rv_x0_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_x0_seq::type_id::create("seq"); endfunction
endclass

class rv_signed_boundary_test extends rv_base_test;
  `uvm_component_utils(rv_signed_boundary_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_signed_boundary_seq::type_id::create("seq"); endfunction
endclass

class rv_overflow_test extends rv_base_test;
  `uvm_component_utils(rv_overflow_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_overflow_seq::type_id::create("seq"); endfunction
endclass

class rv_branch_test extends rv_base_test;
  `uvm_component_utils(rv_branch_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_branch_seq::type_id::create("seq"); endfunction
endclass

class rv_jump_test extends rv_base_test;
  `uvm_component_utils(rv_jump_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_jump_seq::type_id::create("seq"); endfunction
endclass

class rv_ldst_align_test extends rv_base_test;
  `uvm_component_utils(rv_ldst_align_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_ldst_align_seq::type_id::create("seq"); endfunction
endclass

class rv_imm_sext_test extends rv_base_test;
  `uvm_component_utils(rv_imm_sext_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_imm_sext_seq::type_id::create("seq"); endfunction
endclass

class rv_operand_corner_test extends rv_base_test;
  `uvm_component_utils(rv_operand_corner_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_operand_corner_seq::type_id::create("seq"); endfunction
endclass

class rv_system_test extends rv_base_test;
  `uvm_component_utils(rv_system_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return rv_system_seq::type_id::create("seq"); endfunction
endclass

// Random test -----------------------------------------------------------------
class rv_random_test extends rv_base_test;
  `uvm_component_utils(rv_random_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq(); return make_random(20); endfunction
endclass

// Full regression in one simulation (coverage closure) ------------------------
class rv_regression_seq extends rv_base_seq;
  `uvm_object_utils(rv_regression_seq)
  rv_random_seq rnd;
  function new(string name = "rv_regression_seq"); super.new(name); endfunction
  virtual task body();
    rv_directed_all_seq dir = rv_directed_all_seq::type_id::create("dir");
    dir.start(m_sequencer, this);
    rnd.start(m_sequencer, this);
  endtask
endclass

class rv_regression_test extends rv_base_test;
  `uvm_component_utils(rv_regression_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function uvm_sequence_base make_seq();
    rv_regression_seq s = rv_regression_seq::type_id::create("seq");
    s.rnd = make_random(40);
    return s;
  endfunction
endclass
