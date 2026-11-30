![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# DOT4: A Custom INT8 Dot-Product Instruction for RISC-V Edge-AI, Implemented for Tiny Tapeout (SKY130)

Authors: Sumedh K, Preetham V, Shylashree N, RV College of Engineering.
Shuttle: Tiny Tapeout TTSKY26e (SKY130), 1x1 tile. Top module: `tt_um_Sumedh350_dot4`.

## What DOT4 is

DOT4 computes a 4-lane signed INT8 dot product:

`rd = a0*b0 + a1*b1 + a2*b2 + a3*b3`

where `rs1 = {a3,a2,a1,a0}` and `rs2 = {b3,b2,b1,b0}` each pack four signed 8-bit values into 32 bits. The result is a signed 32-bit value. The largest possible magnitude is 4 x 128 x 128 = 65536, so it never overflows.

This kind of operation is the inner loop of quantised neural-network kernels. The intended RISC-V encoding is an R-type instruction in the custom-0 opcode space (`0001011`). That encoding is documentation only: this chip holds only the DOT4 datapath, with no RISC-V core. The host core and C kernels are a separate simulation study and are not in this repository.

## Pin interface

| Pin | Name | Direction | Function |
|-----|------|-----------|----------|
| `ui[7:0]` | DATA_IN | in | Operand byte |
| `uio[0]` | LOAD | in | Rising edge captures `ui_in` as the next operand byte |
| `uio[2:1]` | BYTE_SEL | in | Result byte select (0 = bits 7:0 ... 3 = bits 31:24) |
| `uio[6:3]` | - | in | Unused |
| `uio[7]` | VALID | out | High when a result is ready |
| `uo[7:0]` | RESULT_BYTE | out | Selected result byte |

Bytes are loaded in the order a0, a1, a2, a3, b0, b1, b2, b3. LOAD passes through a 2-flop synchroniser, so keep `ui_in` steady for about 3 clocks while LOAD is high. As each b byte arrives it is multiplied by the matching a byte and accumulated. One clock after the 8th byte, VALID goes high. The first byte of the next sequence clears VALID. The result is only meaningful while VALID is high. `rst_n` low clears the byte counter, VALID and the result.

Design clock: 10 MHz (`clock_hz` in `info.yaml`). It was chosen as a modest rate for a byte-serial interface driven by a microcontroller or the demo board. Timing at that rate is checked by the Tiny Tapeout GDS flow, not by a separate local analysis.

A full worked example (8 bytes in, 4 bytes out) is in [docs/info.md](docs/info.md).

## Source files

- `src/dot4.v`: multiply-accumulate step (one signed 8x8 multiplier and an 18-bit adder).
- `src/project.v`: Tiny Tapeout wrapper (byte loader, a-operand registers, accumulator, byte select).

- `test/`: cocotb testbench and Python golden model.

Implementation note: the first version used four parallel multipliers and an adder tree. The Tiny Tapeout GDS flow reported 157% placement utilisation for one 1x1 tile, so the design now computes one lane product per b byte with a single multiplier. The pin interface, load order and result timing are unchanged.

## How to test

In simulation (needs Icarus Verilog and Python):

```sh
python3 -m venv .venv
. .venv/bin/activate
pip install -r test/requirements.txt
cd test
make -B
```

The tests check the design against a Python golden model. They cover random vectors, corner cases (-128 x -128 in all lanes = 65536, -128 x 127, zeros), back-to-back operations, the clearing of VALID, and reset in the middle of a load sequence.

On silicon: follow "How to test" in [docs/info.md](docs/info.md). The chip is to be tested after fabrication. Chips are expected around May 2027 (estimate).

## What is and is not claimed

- Claimed: the RTL passes the cocotb tests in RTL simulation, and the design is submitted through the standard Tiny Tapeout SKY130 flow (see the GitHub Actions results).
- Not claimed: no silicon results, no measured speedup, no energy or power savings, and no area or timing numbers beyond what the Tiny Tapeout GDS flow reports. None of these have been measured. The chip is to be tested after fabrication.

## Credits

See the Credits section of [docs/info.md](docs/info.md).

## License

Apache-2.0. See [LICENSE](LICENSE). Copyright (c) 2026 Sumedh K.
