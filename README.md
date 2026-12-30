# Parameterized Synchronous FIFO (Verilog)

A single-clock FIFO whose width and depth are set by parameters, verified with a
self-checking testbench that uses a reference model, cycle-by-cycle checks,
directed corner-case tests, random traffic, and coverage counters.

## Design

**Module:** `rtl/sync_fifo.v`

| Parameter | Default | Meaning |
|-----------|---------|---------|
| `WIDTH`   | 8       | data width in bits |
| `DEPTH`   | 16      | number of entries (power of 2) |

| Port    | Dir | Width          | Description |
|---------|-----|----------------|-------------|
| `clk`   | in  | 1              | clock |
| `rst`   | in  | 1              | synchronous, active-high reset |
| `wr_en` | in  | 1              | write request |
| `wdata` | in  | WIDTH          | write data |
| `rd_en` | in  | 1              | read request |
| `rdata` | out | WIDTH          | read data, valid one cycle after an accepted read |
| `full`  | out | 1              | FIFO is full |
| `empty` | out | 1              | FIFO is empty |
| `count` | out | log2(DEPTH)+1  | number of stored entries |

**Key design points**
- **Full/empty with an extra pointer bit.** Read and write pointers are one bit
  wider than the address. Equal pointers mean *empty*; equal address bits with
  different MSBs mean the write pointer is one lap ahead, so the FIFO is *full*.
  No separate counter register is needed.
- **Overflow/underflow safe.** A write when full and a read when empty are
  ignored; pointers and stored data are untouched.
- **Simultaneous read and write** in the same cycle are supported.
- **Parameterized.** Address width is derived with `$clog2(DEPTH)`; a
  simulation-time check rejects a `DEPTH` that is not a power of 2.

## Verification

**Testbench:** `tb/tb_sync_fifo.v` (plain Verilog-2005, runs on Icarus Verilog)

| Feature | What it does |
|---|---|
| Reference model | Circular buffer (array + head/tail/count) that predicts every output |
| Checker | Compares `rdata`, `full`, `empty` and `count` with the model every cycle |
| Directed tests | Reset, fill to full, overflow attempts, drain in order, underflow attempts, reset with data inside |
| Random traffic | 2,000 cycles of random, simultaneous reads and writes |
| Coverage | Full reached, empty again, overflow, underflow, simultaneous read+write, pointer wrap-around: each must be hit or the test fails |
| Invariant | `full` and `empty` must never be high together |
| Bug injection | Removing the MSB comparison from the `full` logic is caught on the first wrong cycle |

**Results:** the same testbench passes for several parameter sets.

| WIDTH | DEPTH | Checks | Errors | Result |
|------:|------:|-------:|-------:|--------|
| 8     | 8     | 2,035  | 0      | PASSED |
| 8     | 16    | 2,055  | 0      | PASSED |
| 16    | 4     | 2,025  | 0      | PASSED |
| 32    | 2     | 2,020  | 0      | PASSED |

## Waveform

![Waveform](docs/waveform.png)

## How to run

**EDA Playground:** paste `rtl/sync_fifo.v` into the Design pane and
`tb/tb_sync_fifo.v` into the Testbench pane, select *Icarus Verilog*, tick
*Open EPWave after run*, and click **Run**.

**Locally (Icarus Verilog):**
```bash
iverilog -g2005 -Wall -o sim rtl/sync_fifo.v tb/tb_sync_fifo.v
vvp sim

# Different parameters, same testbench:
iverilog -g2005 -Ptb_sync_fifo.WIDTH=16 -Ptb_sync_fifo.DEPTH=4 -o sim rtl/sync_fifo.v tb/tb_sync_fifo.v
vvp sim
```

## Next step
Re-verify this FIFO in SystemVerilog with a queue-based scoreboard,
constrained-random stimulus, covergroups and assertions.
