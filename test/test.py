# SPDX-FileCopyrightText: © 2026 Sumedh K
# SPDX-License-Identifier: Apache-2.0

import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

LOAD = 1 << 0  # uio_in[0]


def golden_dot4(a, b):
    """Python golden model: signed 32-bit result of sum(a[i]*b[i])."""
    return sum(x * y for x, y in zip(a, b))


def to_u8(v):
    return v & 0xFF


def to_s32(v):
    v &= 0xFFFFFFFF
    return v - (1 << 32) if v & 0x80000000 else v


async def setup(dut):
    clock = Clock(dut.clk, 100, unit="ns")  # 10 MHz
    cocotb.start_soon(clock.start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)


async def load_byte(dut, value):
    """Drive one byte: present data, pulse LOAD high, hold, then release."""
    dut.ui_in.value = to_u8(value)
    await ClockCycles(dut.clk, 1)
    dut.uio_in.value = LOAD
    await ClockCycles(dut.clk, 4)  # synchroniser latency + capture
    dut.uio_in.value = 0
    await ClockCycles(dut.clk, 2)


def valid(dut):
    return (int(dut.uio_out.value) >> 7) & 1


async def read_result(dut):
    result = 0
    for sel in range(4):
        dut.uio_in.value = sel << 1
        await ClockCycles(dut.clk, 1)
        result |= int(dut.uo_out.value) << (8 * sel)
    dut.uio_in.value = 0
    return to_s32(result)


async def run_dot4(dut, a, b):
    for v in list(a) + list(b):
        await load_byte(dut, v)
    await ClockCycles(dut.clk, 2)
    assert valid(dut) == 1, "valid not set after 8 bytes"
    got = await read_result(dut)
    exp = golden_dot4(a, b)
    assert got == exp, f"a={a} b={b}: got {got}, expected {exp}"
    dut._log.info(f"a={a} b={b} -> {got}")


@cocotb.test()
async def test_reset_state(dut):
    await setup(dut)
    assert int(dut.uio_oe.value) == 0x80
    assert valid(dut) == 0
    assert await read_result(dut) == 0


@cocotb.test()
async def test_corner_cases(dut):
    await setup(dut)
    cases = [
        ([-128] * 4, [-128] * 4),           # 65536, largest magnitude
        ([-128] * 4, [127] * 4),            # -65024
        ([127] * 4, [127] * 4),             # 64516
        ([0] * 4, [0] * 4),
        ([0] * 4, [-128, 127, -1, 55]),
        ([1, 2, 3, 4], [5, 6, 7, 8]),       # 70
        ([-1] * 4, [1] * 4),                # -4
        ([-128, 127, -128, 127], [127, -128, 127, -128]),
    ]
    for a, b in cases:
        await run_dot4(dut, a, b)


@cocotb.test()
async def test_random(dut):
    await setup(dut)
    rng = random.Random(0xD074)
    for _ in range(40):
        a = [rng.randint(-128, 127) for _ in range(4)]
        b = [rng.randint(-128, 127) for _ in range(4)]
        await run_dot4(dut, a, b)


@cocotb.test()
async def test_back_to_back_and_valid_clear(dut):
    await setup(dut)
    await run_dot4(dut, [10, -20, 30, -40], [1, 2, 3, 4])
    # First byte of a new sequence clears valid
    await load_byte(dut, 5)
    assert valid(dut) == 0, "valid not cleared by first load of new sequence"
    for v in [6, 7, 8, -1, -2, -3, -4]:
        await load_byte(dut, v)
    await ClockCycles(dut.clk, 2)
    assert valid(dut) == 1
    assert await read_result(dut) == golden_dot4([5, 6, 7, 8], [-1, -2, -3, -4])
    await run_dot4(dut, [-128] * 4, [-128] * 4)


@cocotb.test()
async def test_reset_mid_sequence(dut):
    await setup(dut)
    await run_dot4(dut, [3, 3, 3, 3], [2, 2, 2, 2])
    # Load 3 bytes of a new sequence, then reset
    for v in [100, 100, 100]:
        await load_byte(dut, v)
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)
    assert valid(dut) == 0, "valid not cleared by reset"
    assert await read_result(dut) == 0, "result not cleared by reset"
    # Counter restarted: a full new sequence must give the right answer
    await run_dot4(dut, [-7, 8, -9, 10], [11, -12, 13, -14])
