# 10G Ethernet MAC Core

![10G MAC Core Architecture](img/architecture.png)

**Status:** Tape-Out Ready (Sky130 GDSII)  
**Language:** SystemVerilog  
**Verification:** Cocotb (Python)  
**Physical Design:** OpenROAD, Magic, KLayout, SkyWater 130nm PDK  
**Goal:** Build a cycle-accurate, ultra-low latency 10G Ethernet MAC from scratch, mastering Clock Domain Crossing (CDC), IEEE 802.3 framing, and high-speed AXI-Stream data pipelines—and prove it works in physical silicon.

## Why This Project?
After successfully taping out an 8x8 INT4 AI Systolic Array, I am solving the "Feed the Beast" problem. High-performance accelerators require high-bandwidth data pipelines. This project is a deep dive into the physical and logical layers of network interconnects, building the hardware that bridges a host NPU/CPU to a 10Gbps fiber-optic physical layer (PHY). 

Taking this from abstract Verilog all the way through a rigid physical design flow ensures the logic isn't just cycle-accurate, but physically viable under extreme timing constraints.

## Development Roadmap & Curriculum

- [x] **Level 1: The AXI4-Stream Handshake**
  - [x] Design cycle-accurate AXI-Stream pipeline register.
  - [x] Verify zero-data-loss under extreme backpressure (Cocotb).
- [x] **Level 2: The TX Datapath (Framing & CRC)**
  - [x] Implement IEEE 802.3 Preamble & SFD generation State Machine.
  - [x] Design hardware combinatorial LFSR for real-time CRC-32 (FCS) calculation.
  - [x] Append FCS and handle Inter-Packet Gap (IPG).
- [x] **Level 3: The RX Datapath (Parsing & Validation)**
  - [x] Detect SFD and strip Preamble from continuous XGMII stream.
  - [x] Calculate incoming CRC-32 and validate against received FCS.
  - [x] Assert error flags for corrupted frames and drop packets safely.
- [x] **Level 4: Clock Domain Crossing (The Asynchronous FIFO)**
  - [x] Design a dual-clock Asynchronous FIFO using Gray Code pointers.
  - [x] Safely cross data from 200MHz Host domain to 156.25MHz Network domain.
- [x] **Level 5: Full Duplex Loopback Verification**
  - [x] Wire TX directly to RX in a closed-loop system.
  - [x] Blast 10,000 randomized AXI-Stream packets through the pipeline and verify 100% integrity.

## Physical Design & Silicon Signoff (RTL-to-GDSII)

![Routed Silicon Layout](img/layout.png)

- [x] **Automated OpenROAD pipeline** (Floorplan, Place, CTS, Route).
- [x] **Pin placement and track generation** bound to external boundaries.
- [x] **Clock Tree Synthesis (CTS)** with legalized high-drive buffers to avoid `li1` access point congestion.
- [x] **Detailed routing (TritonRoute)** executing 12,000+ vias across Local Interconnect (`li1`) to Metal 5 (`met5`).
- [x] **Static Timing Analysis (STA) Signoff:** Achieved WNS 0.00ns and TNS 0.00ns across 250MHz and 156.25MHz domains.
- [x] **GDSII Streaming** via headless Magic and KLayout visualization.

## Engineering Devlog
I am documenting every bug, timing violation, and architectural decision I make while building this core, from initial data staggering to debugging segmentation faults in the EDA toolchain. You can read my raw engineering notes here: [Read the Devlog](devlog.md)

---
*Full Custom RTL & Physical Design by R Naga Arjun*
