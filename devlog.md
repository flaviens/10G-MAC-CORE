
# Engineering Devlog: 10G Ethernet MAC Core

**Developer:** R Naga Arjun  
**Core Objective:** Full Custom RTL-to-GDSII Implementation of a 10G MAC for high-bandwidth accelerator pipelines.

This document tracks the raw, step-by-step architectural decisions, math roadblocks, and exact scripts used to build a 10G MAC from scratch and force it through an open-source ASIC physical design flow (SkyWater 130nm).

---

## Phase 1: The AXI4-Stream Handshake
**The Goal:** Build a cycle-accurate pipeline to swallow data from the host NPU/CPU.  
**The Reality:** Backpressure is the enemy of throughput.

* **Issue:** Handshaking logic (`tvalid` and `tready`) gets exponentially more complicated when you need to stall a 64-bit wide pipeline without dropping the data currently in flight.
* **Solution:** Implemented a skid buffer architecture for the AXI-Stream interface. Wrote a Python (Cocotb) testbench to assert and de-assert `tready` randomly on every single clock cycle. Verified zero data loss and perfect pipeline stalling under extreme backpressure.

---

## Phase 2: The TX Datapath (Framing & Real-Time CRC-32)
**The Goal:** Append the IEEE 802.3 Preamble, SFD, and calculate the FCS (Frame Check Sequence) at wire speed.  
**The Reality:** A standard serial LFSR takes 64 clock cycles for a 64-bit word. At 10G, that completely breaks throughput.

* **Architecture Decision:** Unrolled the serial LFSR into a massive combinatorial XOR tree. This computes the entire 32-bit CRC state for a parallel data word in a single clock cycle.
* **Note to self:** Moving from spatial computing architectures to this requires a completely different mindset. This is entirely about minimizing combinatorial depth in a massive parallel logic network to meet strict clock periods without violating setup times.

---

## Phase 3: The RX Datapath (Parsing & Validation)
**The Goal:** Catch the continuous XGMII stream from the PHY, strip the Preamble, and validate the incoming CRC.  
**The Reality:** The receiver doesn't know when a packet starts until it sees the Start Frame Delimiter (SFD). 

* **Architecture Decision:** Built a shift-register based state machine that hunts for the `0xD5` byte. Once locked, it streams the payload while calculating its own internal CRC-32 on the fly.
* **Validation Logic:** At the `tlast` signal, the MAC compares the received FCS against the internally calculated FCS. If they don't match, it immediately asserts an error flag to tell the Host NPU to drop the corrupted frame.

---

## Phase 4: Clock Domain Crossing (The Asynchronous FIFO)
**The Goal:** Cross the 200MHz Host NPU domain to the 156.25MHz PHY domain.  
**The Reality:** High-speed asynchronous FIFOs are unforgiving. 

* **Issue:** Initial attempts at binary pointer crossing resulted in glitchy data at the PHY interface because multiple bits toggle at once, causing metastable reads.
* **Solution:** Designed dual-clock Asynchronous FIFOs using standard Gray Code pointers for read/write synchronization. Wrote brutally aggressive Cocotb testbenches to verify pointer safety across the isolated clock trees.

---

## Phase 5: Full Duplex Loopback Verification
**The Goal:** Prove the logic works as a complete system before hitting the physical design tools.  
**The Reality:** Unit tests aren't enough; the TX and RX need to talk to each other.

* **The Setup:** Wired the TX output directly into the RX input in a closed-loop system inside Cocotb. 
* **The Test:** Blasted 10,000 completely randomized AXI-Stream packets through the pipeline. Verified that the data injected into the TX AXI interface perfectly matched the data extracted from the RX AXI interface, with all IPG (Inter-Packet Gap) and preamble stripping handled flawlessly. 

---

## Phase 6: Physical Design (The RTL-to-GDS Flow & TCL Gauntlet)
**The Goal:** Take the verified SystemVerilog, floorplan it, route it, and generate a Sky130 GDSII layout completely from scratch.  
**The Reality:** Synthesizing the Verilog was the easy part. Streaming the physical polygons out of the open-source EDA toolchain was a multi-hour boss fight against broken tool dependencies.

### Battle 1: The Magic Version Mismatch
* **Attempt:** Wrote a custom TCL script (`def2gds.tcl`) to run Magic in headless mode and merge my routed `.def` with the Sky130 `.lef` geometries.
* **Failure:** Immediate core dump. The Ubuntu `apt` repository installed Magic v8.3.105, but the highly customized Sky130 `.tech` file mandates v8.3.411+. The old parser choked on modern extraction syntax and threw a Signal 11 Segmentation Fault.

### Battle 2: The Headless Python Script
* **Attempt:** Pivoted to KLayout. Wrote a Python script (`def2gds_klayout.py`) using the internal API to silently merge the layout in memory and bypass the GUI entirely.
* **Failure:** KLayout threw a `RuntimeError` complaining about missing macros (e.g., `sky130_fd_sc_hd__clkinv_1`). It was trying to place clock buffers but didn't know what the physical foundry layers (`li1`, `met1`) were because the `.tlef` (Technology LEF) wasn't loaded in the exact correct sequence.

### The Breakthrough: Brute-Forcing the Visualizer
Instead of fighting broken headless plugins, I attacked the GUI's strict reader rules by bringing the files directly to the tool:

**1. Pulled the required geometries out of the hidden PDK folders:**
```bash
cp /home/arjun/.ciel/ciel/sky130/.../techlef/sky130_fd_sc_hd__nom.tlef ./01_tech.lef
cp /home/arjun/.ciel/ciel/sky130/.../lef/sky130_fd_sc_hd.lef ./02_macros.lef
