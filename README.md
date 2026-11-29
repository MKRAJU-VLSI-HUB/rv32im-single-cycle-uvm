<!--
Author         : Magupalli Kamaraju
File Name      : README.md
Description    : Project overview, verification approach, test list and coverage results
Ports          : None (documentation)
Testbench Name : tb_top
Simulator      : Questa
-->

# RV32IM Single-Cycle RISC-V Core with a UVM Verification Environment

A clean, readable **single-cycle RV32IM** core in SystemVerilog, verified with a complete **UVM**
testbench. A SystemVerilog golden reference model checks every retired instruction. The
testbench adds constrained-random and directed stimulus, functional coverage closed to
**100 %**, and **SVA** checkers attached through a bind file.

Simulation only. There is no synthesis or physical-design flow in this repo.

| | |
|---|---|
| ISA | RV32I base integer + M extension (MUL/MULH/MULHSU/MULHU/DIV/DIVU/REM/REMU) |
| Micro-architecture | single-cycle, Harvard (separate instruction / data memory ports) |
| Verification | UVM 1.2: driver, monitor, sequencer, agent, scoreboard + reference model, coverage |
| Assertions | SVA in separate checker modules, attached with `bind` (RTL untouched) |
| Regression | 11 tests, all passing; 8,212 instructions checked one by one in the full regression |
| Functional coverage | **100 %** across 6 covergroups |

---

## 1. The core

![block diagram](docs/single_cycle_block.svg)

Every instruction is fetched, decoded, executed, accesses memory and writes back in one clock cycle.

| File | Purpose |
|---|---|
| `rtl/rv32im_pkg.sv` | opcodes, ALU op / immediate / write-back enums |
| `rtl/rv32im_decoder.sv` | main control decoder; flags unsupported encodings as illegal |
| `rtl/rv32im_imm_gen.sv` | I / S / B / U / J immediate extraction and sign extension |
| `rtl/rv32im_regfile.sv` | 32 x 32 register file, 2 read / 1 write, x0 hard-wired to 0 |
| `rtl/rv32im_alu.sv` | RV32I ALU + M-extension multiply / divide with spec-defined div-by-zero and overflow |
| `rtl/rv32im_branch_unit.sv` | BEQ / BNE / BLT / BGE / BLTU / BGEU comparator |
| `rtl/rv32im_lsu.sv` | store byte-lane placement + strobes, load byte/half select and sign/zero extension |
| `rtl/rv32im_core.sv` | top level: datapath, next-PC logic, commit (retirement) port |

Design decisions (kept deliberately simple):
* **Memories** are outside the core: combinational read, byte-strobed synchronous write.
* **FENCE, ECALL and EBREAK** retire as no-ops, because there is no trap or CSR unit. Unsupported encodings
  are decoded as *illegal* and also retire without changing any state.
* **Misaligned loads and stores** are not supported, since the spec allows them to trap. Stimulus only
  generates naturally aligned accesses, and an assertion checks that this always holds.
* The **commit port** (pc, instruction, next pc, rd write, operands, memory access) gives the testbench
  a clean, cycle-accurate view of every retired instruction.

---

## 2. Verification approach

![testbench architecture](docs/single_cycle_tb.svg)

* **Sequence item = one program.** A sequence builds a complete program (instruction image + random
  initial data memory). The **driver** holds reset, loads both memories through the interface, releases
  reset and runs until the halt instruction (`jal x0, 0`) retires.
* **Monitor** samples the commit port through a clocking block and publishes one transaction per
  retired instruction.
* **Scoreboard + golden reference model.** `rv_ref_model` is a plain SystemVerilog ISS written from the
  ISA spec, independently of the RTL. For **every retired instruction**, the scoreboard steps the model
  once and compares:
  * PC, instruction and next PC
  * rd write enable, register number and value
  * the rs1 / rs2 operand values the instruction actually uses
  * memory access type, address, strobes and the enabled store bytes

  When a program ends, it also compares the **whole register file and the whole 16 KB data memory**.
* **Known answers.** Directed programs carry hand-computed expected register values. These are checked
  against *both* the DUT and the reference model, so a bug in the model cannot hide a bug in the RTL.
  The full regression has 123 such checks.
* **SVA** (`sva/`, attached by `sva/rv32im_bind.sv`). Every failure is raised as a UVM error, so it fails the test.
  * `rv32im_core_sva`: PC always known and word aligned, equal to RESET_PC during reset, always takes the previous
    `next_pc`; `next_pc` is pc+4 / pc+imm / JALR target according to the instruction; no X on
    committed state; commit never reports an x0 write; memory accesses aligned; legal store strobes.
  * `rv32im_regfile_sva`: x0 is always 0, a write to x0 is ignored, every other write lands, reads of x0 return 0, no X.
  * `rv32im_alu_sva`: one property per ALU operation, written as an arithmetic relation where possible
    (e.g. `y + b == a` for SUB; `q*b <= a < q*b + b` for DIVU; |r| < |b| with the sign of the dividend for REM),
    plus the divide-by-zero and signed-overflow rules.

### Proving the checkers catch bugs (mutation check)
Five bugs were injected, one at a time, into a **scratch copy** of the RTL. The repo RTL was not changed.
The full regression was then re-run against each mutant:

| Injected bug | Scoreboard errors | SVA errors | Detected |
|---|---:|---:|:---:|
| SUB computes `a + ~b` (off by one) | 239 | 135 | yes |
| BLTU compares signed | 906 | 0 | yes |
| register file lets x0 be written | 50 | 3,924 | yes |
| JALR does not clear target bit 0 | 19 | 13 | yes |
| SRAI decoded as SRLI | 75 | 0 | yes |

### Waveform
![waveform](docs/wave_branch.svg)

`rv_branch_test`: each taken branch sets `next pc` to pc + 8, so the poisoned ADDI after it never
executes and never writes rd. A not-taken branch falls through to pc + 4.

---

## 3. Test list

| Test | What it does | Result |
|---|---|:---:|
| `rv_x0_test` | writes to x0 from every instruction class (ALU, LUI, AUIPC, load, JAL, MUL, DIVU); x0 as a source | PASS |
| `rv_signed_boundary_test` | SLT/SLTU/SLTI/SLTIU and BLT/BLTU/BGE/BGEU at INT_MIN, INT_MAX, -1, 0, 1 | PASS |
| `rv_overflow_test` | ADD/SUB wrap-around, MUL/MULH/MULHSU/MULHU extremes, DIV/REM by zero, INT_MIN / -1 | PASS |
| `rv_branch_test` | all 6 branch types taken and not taken, equal operands, backward loops | PASS |
| `rv_jump_test` | JAL/JALR link values, odd JALR offset (bit 0 cleared), rd == rs1, negative offsets, JALR from x0 | PASS |
| `rv_ldst_align_test` | LB/LBU/SB at all 4 byte offsets, LH/LHU/SH at both halves, LW/SW, negative offsets, x0 base | PASS |
| `rv_imm_sext_test` | immediates -2048 / 2047 / -1, LUI 0xFFFFF / 0x80000, AUIPC negative, shamt 0 / 31, rs2[4:0]-only shifts | PASS |
| `rv_operand_corner_test` | every R-type and M op x every pair of 7 operand corners (882 instructions) | PASS |
| `rv_system_test` | FENCE / ECALL / EBREAK retire as no-ops | PASS |
| `rv_random_test` | 20 constrained-random programs (about 180 instructions each) over every opcode | PASS |
| `rv_regression_test` | all directed programs + 40 random programs in one simulation (coverage closure) | PASS |

Constrained-random generation (`tb/rv_instr.sv`, `tb/rv_sequences.sv`):
* any legal mnemonic, with FENCE / ECALL / EBREAK kept rare
* register choice biased to x0-x7, which creates dependencies and x0 writes
* immediates biased to -2048 / -1 / 0 / 1 / 2047, and shift amounts to 0 / 31
* every register starts with a corner-biased value (0, 1, -1, INT_MIN, INT_MAX, small, random)
* each load / store is preceded by an aligned base set-up, so every access is naturally aligned
* branches and jumps always jump *forward* to the start of an instruction block, so every program
  terminates and never lands between a set-up instruction and the access it prepares

---

## 4. Functional coverage — closed at 100 %

From `reports/logs/rv_regression_test.log`:

```
---------------- Functional coverage ----------------
  cg_instr   : 100.00 %
  cg_branch  : 100.00 %
  cg_operand : 100.00 %
  cg_imm     : 100.00 %
  cg_mem     : 100.00 %
  cg_regs    : 100.00 %
  TOTAL      : 100.00 %
```

| Covergroup | Coverpoints / crosses |
|---|---|
| `cg_instr` | all 48 mnemonics; 6 formats; 11 opcodes; opcode x funct3 (33 legal combinations); OP-REG funct3 x funct7 (18 legal: 10 base + 8 M); SRLI/SRAI funct7 |
| `cg_branch` | branch type x {taken, not taken} (12); taken forward / backward; {JAL, JALR} x {link, no link} |
| `cg_operand` | {base ALU, M ext} x rs1 corner x rs2 corner (2 x 7 x 7 = 98); corners: 0, 1, -1, INT_MIN, INT_MAX, other positive, other negative |
| `cg_imm` | immediate sign {neg, 0, pos} x format; I-type -2048 / -1 / 0 / 1 / 2047; shift amount 0 / mid / 31 |
| `cg_mem` | load type x byte offset, store type x byte offset (legal alignments only); LB/LH x loaded sign bit |
| `cg_regs` | rd / rs1 / rs2 = x0..x31; x0-write attempted from ALU-reg, ALU-imm, load, LUI/AUIPC, jump, M ext |

**Holes / exclusions.** No hole is left after the regression. The bins below are *excluded by
design* (`ignore_bins`), because the core does not implement them, or the combination does not exist
in the ISA:
* illegal encodings (for example opcode BRANCH with funct3 = 010/011, or OP-REG with funct7 = 0x20 and funct3 not ADD/SRL)
* misaligned load/store offsets (LH at offset 1/3, LW at offset 1-3), which this core does not support
* B-type immediate equal to 0: the ISA allows it, but the stimulus never generates it on purpose,
  because it would be an infinite loop

---

## 5. Running it

### Questa (primary)
```sh
make -f sim/questa/Makefile regress                            # all tests
make -f sim/questa/Makefile run TEST=rv_branch_test SEED=7     # one test
vsim -do "set TEST rv_jump_test; do sim/questa/run.do"         # GUI with waves
```

### Vivado XSim (alternate)
```bat
sim\xsim\run_xsim.bat                     :: all tests
sim\xsim\run_xsim.bat rv_random_test 7    :: one test, seed 7
```

> The regression logs in `reports/logs/` were produced with **Vivado XSim 2024.2** (UVM 1.2), which
> is what I had available on my machine. The code is plain IEEE-1800 SystemVerilog/UVM, and the Questa
> Makefile and `run.do` use the standard `vlog` / `vsim` flow.

Plusargs: `+UVM_TESTNAME=<test>`, `+NUM_PROGS=<n>`, `+BODY_BLOCKS=<n>`, `+WAVES` (VCD dump).

---

## 6. Repository layout

```
rtl/        core RTL (8 files)
tb/         UVM testbench: interface, items, sequences, driver, monitor, agent,
            reference model, scoreboard, coverage, env, tests, tb_top
sva/        SVA checkers + bind file
sim/        file list, Questa Makefile / run.do, XSim script
reports/    regression logs and coverage summary
docs/       diagrams, waveform / coverage figures, project summary PDF
```

---

## Author

**Magupalli Kamaraju**
* GitHub: [MKRAJU-VLSI-HUB](https://github.com/MKRAJU-VLSI-HUB)
* LinkedIn: [magupallikamaraju](https://www.linkedin.com/in/magupallikamaraju/)

## License

MIT, see [LICENSE](LICENSE). If you use this work, please credit the author.
