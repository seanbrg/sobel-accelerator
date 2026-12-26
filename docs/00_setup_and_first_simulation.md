# Milestone 0: Setup and First Simulation

**Goal:** run the complete loop of compile, simulate and view waveforms on a
design small enough to understand at a glance.

## The three steps

| Step | Tool | Input → output |
|---|---|---|
| Compile | `iverilog` | `.sv` files → `build/counter_test.vvp` |
| Simulate | `vvp` | `.vvp` → printed results and `build/counter_test.fst` |
| View | `gtkwave` | `.fst` → waveforms on screen |

`make unit` does the first two and `make waves` does all three. `make lint`
runs Verilator, which does not simulate here; it reads the design and warns
about likely mistakes such as mismatched widths.

## The design: `examples/counter.sv`

- `always_ff @(posedge clock)` describes registers: storage that updates only
  on a rising clock edge.
- `<=` is a **nonblocking** assignment. All registers read their old values
  first and then update together, as real flip-flops do. Use `<=` in
  `always_ff` and `=` in `always_comb`.
- The reset is **synchronous**: it takes effect at the next rising edge.

## The test: `tb/unit/counter_test.sv`

A testbench is a module with no ports. It creates the clock, drives the
inputs of the *design under test* and checks its outputs. Three habits here
will carry through the whole project:

1. **It checks itself.** It prints PASS or FAIL, and a failure gives a nonzero
   exit code so that `make` stops.
2. **It drives and checks on the falling edge.** The design samples on the
   rising edge, so its inputs are always steady at that moment.
3. **It compares with `!==`.** Registers start as `X` (unknown) until reset.
   `!==` reports an `X` as an error, while `!=` could let it slip through.

## What to look for in GTKWave

Run `make waves TEST=counter_test`, then press the "Zoom Fit" button.

1. `count_value` is red (`X`) until the first rising edge with `reset` high.
2. It changes on **rising** edges, while `reset` and `count_enable` change on
   **falling** edges.
3. It holds at 5 while `count_enable` is low.
4. It goes from 15 to 0: the wrap.

## Exercise

1. In `examples/counter.sv`, change `+ 1'b1` to `+ 2'd2`. **Before** running,
   predict which of the six checks will fail and what values they will show.
2. Run `make unit` and compare with your prediction.
3. Open the waveform and find the first clock edge where the behavior is wrong.
4. Undo the change and confirm that `make unit` passes again.

<details>
<summary>Answer</summary>

Three checks fail:

- "counts once per enabled cycle": expected 5, got 10.
- "holds its value when disabled": expected 5, got 10. The hold itself works;
  it is holding a value that was already wrong.
- "reaches its maximum value": expected 15, got 14 (10 + 20 = 30, which wraps
  to 14 in 4 bits).

"Wraps from maximum to zero" still **passes**, because 14 + 2 also wraps to 0.
So a passing check does not prove that the design is right, which is why we
use many different checks.

The first wrong edge is the first one after `reset` goes low, at 25 ns: the
count goes from 0 to 2. That is well before the first reported error at 70 ns.
Tracing back from where an error is *reported* to where it *started* is the
core skill of waveform debugging.

</details>
