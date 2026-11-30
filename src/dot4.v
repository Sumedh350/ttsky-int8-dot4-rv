/*
 * Copyright (c) 2026 Sumedh K
 * SPDX-License-Identifier: Apache-2.0
 *
 * DOT4 multiply-accumulate step (one signed 8x8 multiplier).
 *
 *   DOT4: rd = a0*b0 + a1*b1 + a2*b2 + a3*b3
 *   with rs1 = {a3,a2,a1,a0}, rs2 = {b3,b2,b1,b0}, all lanes signed 8-bit.
 *
 * To fit one Tiny Tapeout tile, the four lane products are computed one per
 * step with a single multiplier: acc_out = acc_in + a*b. The wrapper applies
 * one step per b byte, so after four steps acc holds the full DOT4 result.
 * Max magnitude is 4*128*128 = 65536, so an 18-bit signed accumulator
 * (range -131072..131071) never overflows.
 */

`default_nettype none

module dot4 (
    input  wire signed [7:0]  a,
    input  wire signed [7:0]  b,
    input  wire signed [17:0] acc_in,
    output wire signed [17:0] acc_out
);

  wire signed [15:0] p = a * b;

  assign acc_out = acc_in + {{2{p[15]}}, p};

endmodule
