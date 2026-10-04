# RSA-2048 Secure Element IP Core (FPGA DE10-Nano)
**PERURI Chip Hackathon 2026 — Kategori: IC Chip Design & FPGA Implementation**

Akselerator Kriptografi Hardware RSA-2048 berbasis arsitektur **Word-based CIOS Montgomery Multiplication** dan **Chinese Remainder Theorem (CRT)** untuk otentikasi identitas digital dan e-signature e-KTP nasional.

---

## Struktur Direktori Repository

```
RSA-FPGA/
├── docs/                 # Panduan, template proposal, dan paper ilmiah referensi
│   ├── references/       # Paper "Analyzing & Comparing Montgomery Mult" (j37b.pdf)
│   ├── panduan.pdf       # Buku Panduan PERURI Chip Hackathon 2026
│   └── template.txt      # Template resmi proposal kompetisi
├── model/                # Golden Software Models (Python)
│   ├── model_cios.py     # Bit-accurate CIOS Montgomery Multiplier (32-bit word)
│   └── model_rsa_crt.py  # End-to-end RSA-2048 CRT Digital Signature Model
├── rtl/                  # Source Code SystemVerilog
│   ├── core/             # Math Core: Montgomery Multiplier, 32x32 DSP datapath
│   ├── control/          # FSM controller (Square & Multiply, CRT sequencing)
│   ├── memory/           # Key Vault, register array, buffer memory
│   └── bus/              # Avalon-MM / AXI-Lite bus slave interface
├── sim/                  # Verifikasi & Simulasi
│   ├── tb/               # Testbench SystemVerilog
│   └── waves/            # VCD/FST waveform dumps
├── syn/                  # Script sintesis & constraint (Quartus Prime, SDC)
└── fpga/                 # Top-level integration & SoC DE10-Nano (Cyclone V)
```

---

## Standar & Referensi
* **Algoritma:** Coarsely Integrated Operand Scanning (CIOS) Montgomery Multiplication (Çetin Kaya Koç, Tolga Acar, Burton S. Kaliski Jr. - RSA Laboratories, IEEE Micro 1996).
* **Target Board:** Terasic DE10-Nano (Intel Cyclone V SoC 5CSEBA6U23I7).
* **Word Size ($w$):** 32-bit.
* **Operan:** 1024-bit per sub-core CRT ($s = 32$ words) menghasilkan tanda tangan RSA 2048-bit.
