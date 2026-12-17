# COL215: Digital Logic and System Design — Lab Assignment 6 (6a–6d)
## Reliable SECDED-Protected Serial Link & Basys3 LED Controller

This repository contains the synthesizable Verilog RTL modules, self-checking testbenches, and Basys3 FPGA integration files for **Lab Assignment 6 (Parts 6a–6d)** of **COL215 (Department of Computer Science & Engineering, IIT Delhi)**.

The system implements an end-to-end synchronous serial communication link protected by Single-Error-Correction Double-Error-Detection (SECDED) coding, driven by a debounced physical push-button event generator, and deployed on a Digilent Basys3 FPGA board (100 MHz system clock).

---

## System Overview & Hierarchy

The project is structured incrementally across four lab stages:

1. **Lab 6a — Asynchronous Input Conditioning (`button_conditioner`)**
   - **`synchronizer`**: Two-flip-flop synchronizer eliminating metastability on asynchronous inputs (`btnC`, `btnU`).
   - **`debouncer`**: Parameterized time-qualification filter (`STABLE_CYCLES`) rejecting mechanical contact bounce.
   - **`edge_detector`**: Converts sustained debounced levels into single-clock-cycle `press_pulse` and `release_pulse` events.
   - **`press_counter`**: 8-bit demonstration counter verifying single-event pulse counting.

2. **Lab 6b — SECDED-Protected Serial Transmitter (`protected_transmitter`)**
   - **`tick_generator`**: Parameterized clock-enable generator (`CYCLES_PER_TICK`) producing single-cycle `bit_tick` strobes.
   - **`serial_tx8`**: 10-bit serial transmitter FSM (`IDLE`, `WAIT_TICK`, `START`, `DATA`, `STOP`) sending an idle-high frame (`0 | w[0..7] | 1`, LSB first).
   - **`protected_transmitter`**: Wraps the reused Lab 5a `secded_encoder`, XOR error-injection mask (`error_mask`), Lab 4a `hamming_distance8` monitor, and `serial_tx8`.

3. **Lab 6c — Serial Receiver, SECDED Correction & Loopback (`serial_loopback`)**
   - **`serial_rx8`**: Synchronous serial receiver FSM (`WAIT_START`, `RECEIVE_DATA`, `CHECK_STOP`) sampling bits on `bit_tick` and validating the stop bit (`word_valid` vs. `frame_error`).
   - **`protected_receiver`**: Feeds received words into the reused Lab 5a `secded_decoder`, correcting single-bit errors, flagging double-bit errors, and asserting `command_valid` only on valid, error-free/corrected frames.
   - **`serial_loopback`**: Connects `protected_transmitter` to `protected_receiver` over a single-bit serial wire clocked by a shared `tick_generator`.

4. **Lab 6d — Basys3 FPGA Top-Level Integration (`lab6d_top`)**
   - **`led_controller`**: Updates the active display mode (`OFF`, `ON`, `ALTERNATE`, `CHASE`) on valid commands (`4'h0`–`4'h3`) and steps animations on `animation_tick`.
   - **Status Capture Registers**: Latches frame classification flags (`no_error`, `single_error_corrected`, `rejected`) across completed frames.
   - **`lab6d_top`**: Top-level wrapper mapping Basys3 switches, push buttons, and LEDs with board-scale timing parameters (`STABLE_CYCLES`, `BIT_CYCLES`, `ANIM_CYCLES`).

---

## Design Conventions

- **Single Clock Domain**: All registers are triggered on the positive edge of the 100 MHz `clk`. Slow timing (serial baud rate and LED animation rate) is controlled strictly via single-cycle enable pulses (`bit_tick`, `animation_tick`).
- **Synchronous Active-High Reset**: All sequential elements reset synchronously when `reset == 1`, suppressing any spurious single-cycle event outputs immediately following reset.
- **Parameterized Bit Widths**: All internal counter widths are computed dynamically via `$clog2(...)` so the exact same RTL modules run in fast RTL simulation and on the 100 MHz Basys3 hardware without source edits.
- **Module Reuse**: Unchanged `hamming_distance8` (Lab 4a) and `secded_encoder` / `secded_decoder` (Lab 5a) modules are instantiated directly.

---

## Basys3 Hardware Pin Mapping (`lab6d_top`)

| Board Resource | Signal / Port | Function |
| :--- | :--- | :--- |
| `CLK100MHZ` | `clk` | 100 MHz system clock |
| `BTNC` | `btnC` | Send command pulse (synchronized & debounced) |
| `BTNU` | `btnU` | System reset (synchronized) |
| `SW[3:0]` | `sw[3:0]` | 4-bit command input (`0`: OFF, `1`: ON, `2`: ALTERNATE, `3`: CHASE) |
| `SW[11:4]` | `sw[11:4]` | 8-bit channel error-injection mask |
| `LED[7:0]` | `led[7:0]` | Active LED mode / animation pattern |
| `LED[9:8]` | `led[9:8]` | Unused (driven to `0`) |
| `LED[10]` | `led[10]` | Live 1-bit serial transmission line |
| `LED[11]` | `led[11]` | Transmitter busy indicator |
| `LED[12]` | `led[12]` | Receiver busy indicator |
| `LED[13]` | `led[13]` | Last frame status: No codeword error |
| `LED[14]` | `led[14]` | Last frame status: Single-bit error corrected |
| `LED[15]` | `led[15]` | Last frame status: Frame rejected (double-bit or framing error) |

---

## Verification & Simulation

Each sub-assignment includes a self-checking Verilog testbench with small timing parameters (`STABLE_CYCLES = 4`, `BIT_CYCLES = 4`, `ANIM_CYCLES = 50`) and watchdog timeouts:

- **Lab 6a Testbench**: Verifies reset behavior, $(N+2)$-cycle latency, bounce rejection ($< N$ cycles), sustained-press single-event firing, and mid-qualification reset.
- **Lab 6b Testbench**: Verifies `tick_generator` cadence, all 16 commands, LSB-first frame ordering, input latching while busy, and error-weight monitoring.
- **Lab 6c Testbench**: Verifies end-to-end loopback across all 16 error-free commands, all 8 single-bit error masks (corrected), all 28 double-bit error masks (rejected), and low stop-bit `frame_error` handling.
- **Lab 6d Integrated Testbench**: Simulates physical bouncing button presses on `btnC`/`btnU` and verifies all 6 demonstration scenarios end-to-end on `lab6d_top`.
