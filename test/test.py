import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

START = 1 << 0
STOP = 1 << 1
EMERGENCY = 1 << 2
PART_SENSOR = 1 << 3
LIMIT_REV = 1 << 5
AUTO_MODE = 1 << 6
CLEAR_FAULT = 1 << 7

DIR = 1 << 1
BRAKE = 1 << 2
RUN = 1 << 3
FAULT = 1 << 4
READY = 1 << 5

async def pulse(dut, mask, cycles=1):
    dut.ui_in.value = int(dut.ui_in.value) | mask
    await ClockCycles(dut.clk, cycles)
    dut.ui_in.value = int(dut.ui_in.value) & ~mask

@cocotb.test()
async def test_conveyor_manual_and_safety(dut):
    cocotb.start_soon(Clock(dut.clk, 40, unit="ns").start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 4)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    assert int(dut.uo_out.value) & READY
    assert not (int(dut.uo_out.value) & RUN)

    await pulse(dut, START)
    await ClockCycles(dut.clk, 2)
    assert int(dut.uo_out.value) & RUN
    assert int(dut.uo_out.value) & DIR

    await pulse(dut, STOP)
    await ClockCycles(dut.clk, 8)
    assert not (int(dut.uo_out.value) & RUN)
    assert int(dut.uo_out.value) & READY

    await pulse(dut, START)
    await ClockCycles(dut.clk, 2)
    await pulse(dut, EMERGENCY)
    await ClockCycles(dut.clk, 2)
    assert int(dut.uo_out.value) & FAULT
    assert int(dut.uo_out.value) & BRAKE
    assert not (int(dut.uo_out.value) & RUN)

    await pulse(dut, CLEAR_FAULT)
    await ClockCycles(dut.clk, 2)
    assert not (int(dut.uo_out.value) & FAULT)
    assert int(dut.uo_out.value) & READY

@cocotb.test()
async def test_conveyor_automatic_cycle(dut):
    cocotb.start_soon(Clock(dut.clk, 40, unit="ns").start())
    dut.ena.value = 1
    dut.ui_in.value = AUTO_MODE
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 4)
    dut.rst_n.value = 1

    await pulse(dut, START)
    await ClockCycles(dut.clk, 2)
    assert int(dut.uo_out.value) & RUN
    assert int(dut.uo_out.value) & DIR

    await pulse(dut, PART_SENSOR)
    await ClockCycles(dut.clk, 8)
    assert int(dut.uo_out.value) & RUN
    assert not (int(dut.uo_out.value) & DIR)

    await pulse(dut, LIMIT_REV)
    await ClockCycles(dut.clk, 8)
    assert int(dut.uo_out.value) & READY
    assert not (int(dut.uo_out.value) & RUN)
