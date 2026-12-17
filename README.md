# ![AXI4-Lite to APB4 SoC subsystem · 16 / 16 byte masks tested](docs/overview.svg)

[![CI status](https://github.com/Nitishkumar-eng/AXI4-Lite-to-APB4-SoC-Subsystem/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/Nitishkumar-eng/AXI4-Lite-to-APB4-SoC-Subsystem/actions/workflows/verify.yml) [![MIT](https://img.shields.io/badge/license-MIT-087f70)](LICENSE)

**[Follow a transfer through APB wait states](docs/waveforms.md)**  
[Register map](#register-map) · [Run locally](#run-locally) · [Engineering portfolio](https://github.com/Nitishkumar-eng)

A 32-bit SystemVerilog peripheral subsystem for a single synchronous clock domain. An AXI4-Lite initiator can drive GPIO, schedule interrupts and access 256 bytes of scratch RAM through one APB4 bus.

[Architecture](#architecture) · [Register map](#register-map) · [Waveforms](docs/waveforms.md) · [Releases](https://github.com/Nitishkumar-eng/AXI4-Lite-to-APB4-SoC-Subsystem/releases)

| Verification | Details |
|---|---|
| [Run locally](#run-locally) | `make figures synth xc7` after setup |
| Regression | 337 writes, 332 reads, all 16 byte masks and 1,294 APB wait cycles. |
| Scope | The bridge and peripherals share one clock and use a 32-bit data path. |

## Architecture

![Request channels, arbitration, APB peripherals and return path](docs/architecture.svg)

[Six annotated waveforms](docs/waveforms.md) · [Xilinx 7-series report](docs/xc7.txt) · [GitHub Actions](https://github.com/Nitishkumar-eng/AXI4-Lite-to-APB4-SoC-Subsystem/actions)

| Controller state | Bus behavior | Next state |
|---|---|---|
| IDLE | Collect request slots and arbitrate eligible transfers | SETUP when a request wins |
| SETUP | PSEL high, PENABLE low, address and control valid | ACCESS after one cycle |
| ACCESS | Hold payload and PENABLE high | Wait for PREADY, then capture the response and return to IDLE |

With an empty bridge, the last required AXI request handshake occurs at edge N. Setup starts at N+1. A GPIO or timer response becomes valid just after N+3 and a RAM response just after N+5. Arbitration and response backpressure can add latency.

## Run locally

Install GNU Make, Icarus Verilog and Yosys. Run from the repository root.

```sh
make test                  # Self-checking simulation and VCD
make synth                 # Generic synthesis, structural check and JSON netlist
gtkwave build/soc.vcd      # Optional interactive inspection
make figures               # Simulate and regenerate all six SVGs using Python 3
make xc7                   # Xilinx 7-series synthesis without I/O pads
```

[Bridge RTL](rtl/bridge.sv) · [Integration RTL](rtl/soc_top.sv) · [Testbench](tb/tb.sv) · [Synthesis statistics](docs/synthesis.txt)

## Timing example

![Simulated W-first RAM write with two APB wait cycles and B-channel backpressure](docs/write.svg)

The first write captures data at 45 ns and the address at 65 ns. APB setup starts at 75 ns. PREADY stays low for two access cycles. RAM commits once at 115 ns and BVALID remains high until the response handshake at 165 ns.

![Masked write and readback](docs/read.svg)

With byte enables 0101, the RAM merges 0xAABBCCDD into 0x11223344 and returns **0x11BB33DD**. See the [waveform gallery](docs/waveforms.md) for GPIO concurrency, errors, timer expiry and reset recovery.

## Integration contract

Instantiate `soc_top` with a common rising-edge clock and active-low asynchronous reset. Release reset synchronously. Supply synchronous GPIO inputs and map GPIO_OE to pad enables externally. Reset clears registers and discards pending transfers. RAM retains its contents across reset and has undefined power-up data.

The [bridge](rtl/bridge.sv) buffers one read and one write independently. AW and W may arrive in either order. A partial write cannot block a read. When both requests are eligible, the previous winner yields priority, with writes winning the first tie. A stalled response blocks only its own direction. Wait for B before issuing a dependent read. No bursts, clock crossing or APB timeout are implemented.

PPROT forwards the captured AxPROT attributes. The integrated peripherals do not enforce access policy. PSTRB follows WSTRB on writes and is zero on reads. Lane 0 updates bits 7–0. A zero mask leaves writable registers unchanged. The return mux provides DECERR (11) outside the three 4 KiB windows and SLVERR (10) for unaligned addresses, reserved offsets or writes to read-only registers. Error reads return zero. Successful transfers return OKAY (00).

## Register map

All addresses are byte addresses. Use aligned 32-bit accesses with byte enables.

| Address | Register | Access | Behavior |
|---|---|---|---|
| 0x4000_0000 | OUT | RW | GPIO output latch |
| 0x4000_0004 | OE | RW | One enables output for that pin |
| 0x4000_0008 | IN | RO | Current GPIO input |
| 0x4000_1000 | RELOAD | RW | Interval in clocks, zero acts as one |
| 0x4000_1004 | COUNT | RO | Remaining clocks |
| 0x4000_1008 | CTRL | RW | Bit 0 run, bit 1 periodic, bit 2 IRQ enable |
| 0x4000_100C | STATUS | RW1C | Bit 0 pending, write one to clear |
| 0x4000_2000–0x4000_20FC | RAM | RW | 64 words, two wait cycles per transfer |

A low-byte CTRL write starts from RELOAD or stops and clears COUNT. It takes precedence over a tick. Changing RELOAD alone affects the next reload. One-shot expiry clears run. Periodic expiry reloads automatically. IRQ equals pending AND IRQ enable. Expiry wins over a simultaneous STATUS clear. For a 1 ms periodic interrupt at 50 MHz, write 50000 to RELOAD, clear STATUS with 1 and write 7 to CTRL. Acknowledge each interrupt with a 1 at STATUS.

## Verification evidence

Icarus Verilog 12.0 completed 337 writes and 332 reads with 669 APB completions and 1,294 wait cycles. The deterministic testbench compares randomized writes against a byte-wise RAM model across all 16 strobe masks and reads back every word. It checks split channels, concurrent requests, response stalls, GPIO, timer modes, errors and reset during an unfinished write. A cycle monitor checks APB phases and payload stability.

Yosys 0.71 reported zero structural problems and 7,114 generic cells including the mapped RAM. This count depends on tool version and memory mapping. FPGA utilization, timing closure, power and hardware operation remain unmeasured.


### Xilinx 7-series mapping

The separate [XC7 synthesis run](docs/xc7.txt) excludes I/O pads and maps the scratch RAM to distributed memory.

| Resource | Count |
|---|---:|
| LUT2 through LUT6 | 403 |
| Flip-flops (FDCE + FDRE) | 317 |
| RAM64X1S | 32 |
| CARRY4 | 10 |
| Estimated logic cells | 344 |

The estimate accounts for logic packing and is not an additional resource. To inspect the full output, download the simulation-and-synthesis artifact from a successful workflow run.
