/*
 * Copyright (c) 2026 Sumedh K
 * SPDX-License-Identifier: Apache-2.0
 *
 * Tiny Tapeout wrapper for the DOT4 INT8 dot-product datapath.
 *
 *   ui_in[7:0]   data byte
 *   uio_in[0]    LOAD strobe (rising edge captures ui_in as the next operand byte)
 *   uio_in[2:1]  result byte select (0 = bits 7:0 ... 3 = bits 31:24)
 *   uio_out[7]   result valid
 *   uo_out[7:0]  selected result byte
 *
 * Byte load order: a0, a1, a2, a3, b0, b1, b2, b3.
 * a bytes are stored. Each b byte is multiplied by its matching a byte as it is
 * captured and added to an accumulator (one multiplier, four steps).
 */

`default_nettype none

module tt_um_Sumedh350_dot4 (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

  // LOAD strobe: 2-flop synchroniser plus previous-value flop for edge detection
  reg  load_s1, load_s2, load_prev;
  wire load_rise = load_s2 & ~load_prev;

  reg  [2:0]  cnt;      // index of the next byte to capture
  reg  [31:0] rs1;      // {a3,a2,a1,a0}
  reg  [17:0] acc;      // running sum of a_i*b_i (18 bits holds |65536|)
  reg         pending;  // all 8 bytes loaded, set valid on next clock
  reg         valid;

  // a lane that matches the b byte being loaded (cnt = 4..7 -> lane 0..3)
  reg [7:0] a_sel;
  always @(*) begin
    case (cnt[1:0])
      2'd0:    a_sel = rs1[7:0];
      2'd1:    a_sel = rs1[15:8];
      2'd2:    a_sel = rs1[23:16];
      default: a_sel = rs1[31:24];
    endcase
  end

  wire [17:0] acc_next;

  dot4 u_dot4 (
      .a      (a_sel),
      .b      (ui_in),
      .acc_in (cnt == 3'd4 ? 18'd0 : acc),  // b0 starts a fresh sum
      .acc_out(acc_next)
  );

  always @(posedge clk) begin
    if (!rst_n) begin
      load_s1   <= 1'b0;
      load_s2   <= 1'b0;
      load_prev <= 1'b0;
      cnt       <= 3'd0;
      pending   <= 1'b0;
      valid     <= 1'b0;
      acc       <= 18'd0;
    end else begin
      load_s1   <= uio_in[0];
      load_s2   <= load_s1;
      load_prev <= load_s2;

      pending <= 1'b0;
      if (pending) valid <= 1'b1;

      if (load_rise) begin
        if (cnt == 3'd0) valid <= 1'b0;    // first byte of a new sequence clears valid
        if (cnt[2])      acc <= acc_next;  // b bytes: multiply-accumulate
        if (cnt == 3'd7) pending <= 1'b1;  // last byte: result valid on next clock
        cnt <= cnt + 3'd1;                 // wraps 7 -> 0
      end
    end
  end

  // a operand registers: no reset needed (always fully reloaded before use), saves area
  always @(posedge clk) begin
    if (rst_n && load_rise) begin
      case (cnt)
        3'd0: rs1[7:0]   <= ui_in;
        3'd1: rs1[15:8]  <= ui_in;
        3'd2: rs1[23:16] <= ui_in;
        3'd3: rs1[31:24] <= ui_in;
        default: ;
      endcase
    end
  end

  // 32-bit signed result = sign-extended accumulator
  wire [31:0] result = {{14{acc[17]}}, acc};

  reg [7:0] out_byte;
  always @(*) begin
    case (uio_in[2:1])
      2'd0:    out_byte = result[7:0];
      2'd1:    out_byte = result[15:8];
      2'd2:    out_byte = result[23:16];
      default: out_byte = result[31:24];
    endcase
  end

  assign uo_out  = out_byte;
  assign uio_out = {valid, 7'b0};
  assign uio_oe  = 8'b1000_0000;

  // List all unused inputs to prevent warnings
  wire _unused = &{ena, uio_in[7:3], 1'b0};

endmodule
