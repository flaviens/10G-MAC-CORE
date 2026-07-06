# Engineering Devlog: 10G Ethernet MAC Core

**Developer:** R Naga Arjun\
**Core Objective:** Full Custom RTL-to-GDSII Implementation of a 10G MAC
for high-bandwidth accelerator pipelines.

This document tracks the raw, step-by-step architectural decisions, math
roadblocks, and exact scripts used to build a 10G MAC from scratch and
force it through an open-source ASIC physical design flow (SkyWater
130nm).

------------------------------------------------------------------------

## Phase 1: The AXI4-Stream Handshake

**The Goal:** Build a cycle-accurate pipeline to swallow data from the
host NPU/CPU.\
**The Reality:** Backpressure is the enemy of throughput.

-   **Issue:** Handshaking logic (`tvalid` and `tready`) gets
    exponentially more complicated when you need to stall a 64-bit wide
    pipeline without dropping the data currently in flight.
-   **Solution:** Implemented a skid buffer architecture for the
    AXI-Stream interface. Wrote a Python (Cocotb) testbench to assert
    and de-assert `tready` randomly on every single clock cycle.
    Verified zero data loss and perfect pipeline stalling under extreme
    backpressure.

------------------------------------------------------------------------

## Phase 2: The TX Datapath (Framing & Real-Time CRC-32)

**The Goal:** Append the IEEE 802.3 Preamble, SFD, and calculate the FCS
(Frame Check Sequence) at wire speed.\
**The Reality:** A standard serial LFSR takes 64 clock cycles for a
64-bit word. At 10G, that completely breaks throughput.

-   **Architecture Decision:** Unrolled the serial LFSR into a massive
    combinatorial XOR tree. This computes the entire 32-bit CRC state
    for a parallel data word in a single clock cycle.
-   **Note to self:** Moving from spatial computing architectures to
    this requires a completely different mindset. This is entirely about
    minimizing combinatorial depth in a massive parallel logic network
    to meet strict clock periods without violating setup times.

------------------------------------------------------------------------

## Phase 3: The RX Datapath (Parsing & Validation)

**The Goal:** Catch the continuous XGMII stream from the PHY, strip the
Preamble, and validate the incoming CRC.\
**The Reality:** The receiver doesn't know when a packet starts until it
sees the Start Frame Delimiter (SFD).

-   **Architecture Decision:** Built a shift-register based state
    machine that hunts for the `0xD5` byte. Once locked, it streams the
    payload while calculating its own internal CRC-32 on the fly.
-   **Validation Logic:** At the `tlast` signal, the MAC compares the
    received FCS against the internally calculated FCS. If they don't
    match, it immediately asserts an error flag to tell the Host NPU to
    drop the corrupted frame.

------------------------------------------------------------------------

## Phase 4: Clock Domain Crossing (The Asynchronous FIFO)

**The Goal:** Cross the 200MHz Host NPU domain to the 156.25MHz PHY
domain.\
**The Reality:** High-speed asynchronous FIFOs are unforgiving.

-   **Issue:** Initial attempts at binary pointer crossing resulted in
    glitchy data at the PHY interface because multiple bits toggle at
    once, causing metastable reads.
-   **Solution:** Designed dual-clock asynchronous FIFOs using Gray Code
    pointers for read/write synchronization. Wrote aggressive Cocotb
    testbenches to verify pointer safety across isolated clock trees.

------------------------------------------------------------------------

## Phase 5: Full Duplex Loopback Verification

**The Goal:** Prove the logic works as a complete system before physical
design.

-   **Setup:** Wired the TX output directly into the RX input in a
    closed-loop Cocotb simulation.
-   **Test:** Sent 10,000 randomized AXI-Stream packets through the
    pipeline and verified perfect end-to-end packet integrity, including
    IPG handling and preamble stripping.

------------------------------------------------------------------------

## Phase 6: Physical Design (RTL-to-GDSII)

**The Goal:** Convert verified RTL into a routed Sky130 GDSII layout.

### Battle 1: Magic Version Mismatch

-   Custom `def2gds.tcl` failed because Ubuntu's Magic v8.3.105 was
    incompatible with the Sky130 technology file requiring v8.3.411+.

### Battle 2: KLayout Headless Import

-   A custom `def2gds_klayout.py` script failed because the technology
    LEF and macro LEFs were not loaded in the required sequence.

### Breakthrough

Pulled the technology files manually:

``` bash
cp /home/arjun/.ciel/ciel/sky130/.../techlef/sky130_fd_sc_hd__nom.tlef ./01_tech.lef
cp /home/arjun/.ciel/ciel/sky130/.../lef/sky130_fd_sc_hd.lef ./02_macros.lef
```

Opened the routed DEF:

``` bash
klayout mac_top_routed.def
```

Configured KLayout to allow missing macros and automatically load local
LEFs.

**Result:** Successfully visualized the routed design including
Metal2--Metal5 routing and 13,000+ vias.

------------------------------------------------------------------------

## Phase 7: Static Timing Analysis (STA)

Created `timing_signoff.tcl`:

``` tcl
set pdk_base "/home/arjun/.ciel/ciel/sky130/.../sky130_fd_sc_hd"

read_lef $pdk_base/techlef/sky130_fd_sc_hd__nom.tlef
read_lef $pdk_base/lef/sky130_fd_sc_hd.lef
read_liberty $pdk_base/lib/sky130_fd_sc_hd__tt_025C_1v80.lib

read_def mac_top_routed.def
read_sdc mac_top.sdc

report_checks -path_delay max -format full_clock_expanded -endpoint_count 5
report_checks -path_delay min -format full_clock_expanded -endpoint_count 5
report_wns
report_tns
```

Run using:

``` bash
openroad -no_init timing_signoff.tcl
```

### Signoff Results

  Metric                     Result
  -------------------------- ----------
  Setup Slack (250 MHz)      +1.18 ns
  Setup Slack (156.25 MHz)   +2.69 ns
  Hold Slack                 +0.34 ns
  WNS                        0.00 ns
  TNS                        0.00 ns

**Conclusion:** The routed design passed timing signoff with zero setup
or hold violations and is ready for tape-out.
