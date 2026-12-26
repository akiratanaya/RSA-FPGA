# RSA-2048 Hardware Cryptography Accelerator (FPGA DE10-Nano)

Akselerator perangkat keras RSA-2048 berbasis arsitektur **Word-Level CIOS Montgomery Multiplication** dan **Chinese Remainder Theorem (CRT)** pada FPGA Cyclone V (DE10-Nano).

---

## Arsitektur

```mermaid
flowchart LR
    Host["Host (Avalon-MM)"] <--> Regs["Register file<br/>key, pesan, signature"]
    Host --> CSR["Control / status"]
    CSR --> FSM["Sequencer RSA-CRT"]
    FSM --> NR["Newton-Raphson<br/>inverse"]
    FSM --> EXP["Modular exponentiation<br/>(Montgomery CIOS)"]
    FSM --> CRT["Garner CRT<br/>recombiner"]
    Regs --> EXP
    NR --> EXP
    EXP --> CRT
    CRT --> Regs
```

---

## Latar Belakang & Motivasi Desain
Infrastruktur identitas digital dan Public Key Infrastructure (PKI) nasional di Indonesia (e-KTP, sertifikat digital X.509, e-meterai, dan sistem tanda tangan digital) masih sangat bergantung pada standar **RSA-2048**. 

Menjalankan komputasi eksponensial modular 2048-bit secara murni pada CPU/perangkat lunak menimbulkan beban komputasi yang tinggi, latensi lambat, serta pemborosan daya. Proyek ini merancang **Hardware Cryptography Accelerator mandiri** pada fabric FPGA yang bertindak sebagai *coprocessor offloader*:
* Menghilangkan beban komputasi kriptografi dari CPU utama (HPS ARM).
* Memangkas waktu komputasi penandatanganan digital secara signifikan menggunakan akselerasi perangkat keras berbasis DSP dan algoritma RSA-CRT.
* Menyediakan kompatibilitas penuh (*backward compatibility*) dengan ekosistem identitas dan tanda tangan digital nasional.

---

## Struktur Direktori Repository

```
RSA-FPGA/
├── docs/                 # Paper ilmiah referensi
│   ├── references/       # Paper j37b.pdf (Koç, Acar, Kaliski - RSA Laboratories)
├── model/                # Golden Software Models (Python)
│   ├── montgomery.py     # Model CIOS Montgomery Multiplier 32-bit word
│   ├── rsa_crt.py        # Modular Exponentiation & RSA-CRT Signature Generator
│   └── verify.py         # Self-checking automated test suite
├── rtl/                  # Source Code SystemVerilog
│   ├── core/             # Math Unit: Montgomery CIOS Datapath, FSM, Exponentiation
│   ├── control/          # System controller & sequencing
│   ├── memory/           # Register array, buffer memory
│   └── bus/              # Avalon-MM Slave Interface (ARM HPS interconnect)
├── sim/                  # Verifikasi & Simulasi
│   ├── tb/               # Testbench SystemVerilog
│   └── waves/            # VCD/FST waveform dumps
├── syn/                  # Script sintesis & constraint (Intel Quartus Prime)
└── fpga/                 # Top-level integration board DE10-Nano (Cyclone V)
```

---

## Spesifikasi Teknis
* **Target Board:** Terasic DE10-Nano (Intel Cyclone V SoC 5CSEBA6U23I7)
* **Algoritma Aritmatika:** Coarsely Integrated Operand Scanning (CIOS) Montgomery Multiplier (IEEE Micro 1996)
* **Skema Reduksi:** Chinese Remainder Theorem (CRT) Garner's Algorithm (2x 1024-bit core)
* **Word Size ($W$):** 32-bit (kompatibel dengan bus internal Avalon-MM dan blok DSP FPGA)
* **Operan:** Modulus 2048-bit (2x 1024-bit prime factors $p, q$)
