/*
 * Copyright (c) 2026 Sumedh K
 * SPDX-License-Identifier: Apache-2.0
 *
 * DOT4: combinational INT8 dot product.
 *   rd = a0*b0 + a1*b1 + a2*b2 + a3*b3
 *   rs1 = {a3,a2,a1,a0}, rs2 = {b3,b2,b1,b0}, all lanes signed 8-bit.
 *   Max magnitude is 4*128*128 = 65536, so a 32-bit result never overflows.
 */

`default_nettype none

module dot4 (
    input  wire [31:0] rs1,
    input  wire [31:0] rs2,
    output wire [31:0] rd
);

  wire signed [7:0] a0 = rs1[7:0];
  wire signed [7:0] a1 = rs1[15:8];
  wire signed [7:0] a2 = rs1[23:16];
  wire signed [7:0] a3 = rs1[31:24];
  wire signed [7:0] b0 = rs2[7:0];
  wire signed [7:0] b1 = rs2[15:8];
  wire signed [7:0] b2 = rs2[23:16];
  wire signed [7:0] b3 = rs2[31:24];

  // Signed 8x8 -> 16-bit products
  wire signed [15:0] p0 = a0 * b0;
  wire signed [15:0] p1 = a1 * b1;
  wire signed [15:0] p2 = a2 * b2;
  wire signed [15:0] p3 = a3 * b3;

  // Adder tree. 17 bits holds each pair sum, 18 bits holds the total (|max| = 65536).
  wire signed [16:0] s01 = p0 + p1;
  wire signed [16:0] s23 = p2 + p3;
  wire signed [17:0] sum = s01 + s23;

  // Sign-extend to 32 bits
  assign rd = {{14{sum[17]}}, sum};

endmodule
