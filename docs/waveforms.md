# Simulation waveforms

These plots come from the same Icarus Verilog run. The clock period is 10 ns. The time axis uses nanoseconds. Data and addresses use hexadecimal, PSTRB uses binary and X indicates unknown data. Sample AXI payloads only on a rising edge with VALID and READY high. APB completes on a rising edge with PSEL, PENABLE and PREADY high.

## 1. RAM write and response stall

![Write data buffered before the address](write.svg)

W handshakes at 45 ns and AW at 65 ns. Setup begins at 75 ns. PREADY is low at 95 and 105 ns. The write commits at 115 ns, after which BVALID remains asserted until the handshake at 165 ns.

## 2. Byte enables and readback

![Two enabled bytes and the merged read result](read.svg)

The old word is 0x11223344. Writing 0xAABBCCDD with PSTRB = 0101 replaces bytes 2 and 0. At 345 ns RDATA becomes 0x11BB33DD. PRDATA is irrelevant during writes, including its brief unknown value.

## 3. Independent read and write responses

![GPIO read finishes despite write response stall](gpio.svg)

The write changes GPIO OUT to 0x7B at 455 ns. The read of IN returns 0xFA57CAFE at 485 ns. R completes at 505 ns while B remains stalled until 595 ns.

## 4. Error propagation

![Read-only register and unmapped window errors](errors.svg)

A write to COUNT raises PSLVERR. BRESP is SLVERR at 1305 ns. The unmapped write and read return DECERR at 1375 and 1445 ns respectively. Error reads return zero. Response codes can retain a prior value when VALID is low.

## 5. Timer expiry

![One-shot timer counts from six to zero](timer.svg)

CTRL starts the one-shot at 1605 ns. Six clocks later COUNT reaches zero, RUNNING clears and PENDING asserts. IRQ follows because IRQ_EN is set. Subsequent checks exercise write-one-to-clear, periodic reload and masking.

## 6. Reset during a stalled transfer

![Reset cancels the write before PREADY](reset.svg)

RESETN falls at 73480 ns before RAM can commit. No B response survives the reset. At 73615 ns the testbench checks the recovered word against its pre-reset model.

## Inspect the complete run

Run `make figures` and open `build/soc.vcd` in GTKWave. Expand `tb.dut` for the plotted signals or `tb.dut.bus` for the bridge state and request slots. The GitHub Actions artifact also includes the VCD and mapped netlists. The plot windows in `scripts/trace.py` correspond to this test sequence. Adjust their times if you change stimulus timing.
