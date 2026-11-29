// =============================================================================
// Author         : Magupalli Kamaraju
// File Name      : rv_scoreboard.sv
// Description    : Scoreboard. On every DUT commit it steps the golden
//                  reference model once and compares PC, instruction, next
//                  PC, register write (rd / data), source operands that the
//                  instruction uses, and the memory access (address, strobes,
//                  enabled store bytes). When a program ends it compares the
//                  full register file and data memory with the model and
//                  checks the directed known-answer registers.
// Ports          : None (UVM component; reads the rv_if register mirror and
//                  data memory for the end-of-program check)
// Testbench Name : tb_top
// Simulator      : Questa
// =============================================================================
`uvm_analysis_imp_decl(_commit)
`uvm_analysis_imp_decl(_start)
`uvm_analysis_imp_decl(_done)

class rv_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(rv_scoreboard)

  uvm_analysis_imp_commit #(rv_commit_item,  rv_scoreboard) commit_imp;
  uvm_analysis_imp_start  #(rv_program_item, rv_scoreboard) start_imp;
  uvm_analysis_imp_done   #(rv_program_item, rv_scoreboard) done_imp;

  virtual rv_if vif;
  rv_ref_model  ref_m;

  bit          running;            // a program is active
  bit          halted;             // halt retired, ignore the self-loop
  int unsigned n_commits, n_mismatch, n_programs, n_known_answers;
  int unsigned prog_commits;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    commit_imp = new("commit_imp", this);
    start_imp  = new("start_imp", this);
    done_imp   = new("done_imp", this);
    ref_m      = new();
    if (!uvm_config_db#(virtual rv_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual interface rv_if not set")
  endfunction

  function void write_start(rv_program_item it);
    ref_m.load(it);
    running      = 1;
    halted       = 0;
    prog_commits = 0;
  endfunction

  function void mismatch(string what, rv_commit_item act, rv_commit_item exp);
    n_mismatch++;
    `uvm_error("SB_MISMATCH", $sformatf("%s\n  DUT: %s\n  REF: %s",
                                        what, act.convert2string(), exp.convert2string()))
  endfunction

  function void write_commit(rv_commit_item act);
    rv_commit_item exp;
    rv_mn_e        mn;
    if (!running || halted) return;

    exp = ref_m.step();
    n_commits++;
    prog_commits++;
    mn = decode(exp.insn);

    if (act.pc !== exp.pc)           mismatch("PC",               act, exp);
    else if (act.insn !== exp.insn)  mismatch("instruction",      act, exp);
    else begin
      if (act.next_pc !== exp.next_pc) mismatch("next PC",        act, exp);
      if (act.rd_we !== exp.rd_we)     mismatch("rd write enable", act, exp);
      else if (exp.rd_we && (act.rd !== exp.rd || act.rd_wdata !== exp.rd_wdata))
                                       mismatch("rd write data",   act, exp);
      if (uses_rs1(mn) && act.rs1_rdata !== exp.rs1_rdata) mismatch("rs1 operand", act, exp);
      if (uses_rs2(mn) && act.rs2_rdata !== exp.rs2_rdata) mismatch("rs2 operand", act, exp);
      if (act.mem_we !== exp.mem_we || act.mem_re !== exp.mem_re)
                                       mismatch("memory access type", act, exp);
      else if ((exp.mem_we || exp.mem_re) && act.mem_addr !== exp.mem_addr)
                                       mismatch("memory address", act, exp);
      else if (exp.mem_we && (act.mem_wstrb !== exp.mem_wstrb ||
                              act.masked_wdata() !== exp.masked_wdata()))
                                       mismatch("store data/strobe", act, exp);
    end

    `uvm_info("SB", act.convert2string(), UVM_HIGH)
    if (exp.insn == HALT_INSN) halted = 1;
  endfunction

  // End of program: full architectural state check
  function void write_done(rv_program_item it);
    int unsigned errs = 0;
    n_programs++;
    if (!halted) begin
      `uvm_error("SB_HALT", $sformatf("%s: halt never retired", it.tag))
      errs++;
    end
    for (int r = 0; r < 32; r++) begin
      if (vif.rf[r] !== ref_m.regs[r]) begin
        `uvm_error("SB_RF", $sformatf("%s: x%0d DUT=%08h REF=%08h", it.tag, r, vif.rf[r], ref_m.regs[r]))
        errs++;
      end
    end
    for (int i = 0; i < MEM_WORDS; i++) begin
      if (vif.dmem[i] !== ref_m.dmem[i]) begin
        `uvm_error("SB_MEM", $sformatf("%s: dmem[%08h] DUT=%08h REF=%08h", it.tag, i*4, vif.dmem[i], ref_m.dmem[i]))
        errs++;
      end
    end
    foreach (it.exp_reg_idx[k]) begin
      n_known_answers++;
      if (ref_m.regs[it.exp_reg_idx[k]] !== it.exp_reg_val[k] ||
          vif.rf[it.exp_reg_idx[k]]     !== it.exp_reg_val[k]) begin
        `uvm_error("SB_KAT", $sformatf("%s: x%0d expected %08h, REF=%08h DUT=%08h", it.tag,
                   it.exp_reg_idx[k], it.exp_reg_val[k], ref_m.regs[it.exp_reg_idx[k]],
                   vif.rf[it.exp_reg_idx[k]]))
        errs++;
      end
    end
    n_mismatch += errs;
    `uvm_info("SB", $sformatf("%-28s %5d commits  final-state %s", it.tag, prog_commits,
                              errs == 0 ? "MATCH" : "MISMATCH"), UVM_LOW)
    running = 0;
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf("programs=%0d commits checked=%0d known-answer checks=%0d mismatches=%0d",
                              n_programs, n_commits, n_known_answers, n_mismatch), UVM_NONE)
  endfunction
endclass
