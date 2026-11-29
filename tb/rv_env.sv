// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_env.sv
// Description    : Environment: agent, scoreboard and coverage collector.
//                  Monitor commits feed the scoreboard and coverage; driver
//                  start/done events frame each program for the scoreboard.
// Ports          : None (UVM component)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
class rv_env extends uvm_env;
  `uvm_component_utils(rv_env)

  rv_agent      agent;
  rv_scoreboard sb;
  rv_coverage   cov;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    agent = rv_agent::type_id::create("agent", this);
    sb    = rv_scoreboard::type_id::create("sb", this);
    cov   = rv_coverage::type_id::create("cov", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    agent.mon.ap.connect(sb.commit_imp);
    agent.mon.ap.connect(cov.analysis_export);
    agent.drv.start_ap.connect(sb.start_imp);
    agent.drv.done_ap.connect(sb.done_imp);
  endfunction
endclass
