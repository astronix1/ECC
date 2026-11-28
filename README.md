# ECC Hardware Accelerator (NIST P-256)

A complete, modular, synthesizable Verilog RTL-to-GDSII project implementing Elliptic Curve Cryptography (ECC) scalar point multiplication ($Q = k \cdot P$) over the NIST P-256 prime field $GF(p)$.

## Project Structure

- `python/ecc_ref.py` — Pure-Python NIST P-256 reference model and Known-Answer Test (KAT) vectors.
- `python/gen_vectors.py` — Generates hex test vectors in `sim/vectors/` for unit and core verification.
- `rtl/ecc_malu.v` — 256-bit Modular ALU (modular addition & subtraction mod $p$).
- `rtl/ecc_mod_mult.v` — 256-bit Sequential Radix-2 Interleaved Modular Multiplier (256 cycles).
- `rtl/ecc_mod_inv.v` — 256-bit Sequential Modular Inverter (Binary Extended GCD).
- `rtl/ecc_regfile.v` — Register file for base point $(P_x, P_y)$ and Jacobian point $(X_1, Y_1, Z_1)$.
- `rtl/ecc_pau.v` — Point Arithmetic Unit (Jacobian Point Doubling, Mixed Point Addition, Jacobian-to-Affine).
- `rtl/ecc_top.v` — Top-level ECC Main Controller executing Double-and-Add scalar multiplication.
- `tb/` — Unit and core Verilog testbenches (`tb_malu.v`, `tb_mod_mult.v`, `tb_mod_inv.v`, `tb_ecc_top.v`, `tb_single_run.v`).
- `constraints/ecc_top.xdc` — Timing constraints for Xilinx Vivado (50 MHz).
- `scripts/vivado_synth.tcl` — Batch Vivado synthesis & implementation script (Artix-7 `xc7a100tcsg324-1`).
- `openlane/config.json` & `scripts/run_openlane.sh` — OpenLane ASIC RTL-to-GDSII flow targeting SkyWater `sky130A`.
- `scripts/dashboard.py` — Interactive visual web dashboard for live panel demonstration.

## 1. Run Python Reference & Generate Test Vectors

```bash
python3 python/ecc_ref.py
python3 python/gen_vectors.py
```

## 2. Run Verilog Simulations (Icarus Verilog)

```bash
# Unit tests
iverilog -o sim/tb_malu.vvp rtl/ecc_malu.v tb/tb_malu.v && vvp sim/tb_malu.vvp
iverilog -o sim/tb_mod_mult.vvp rtl/ecc_mod_mult.v tb/tb_mod_mult.v && vvp sim/tb_mod_mult.vvp
iverilog -o sim/tb_mod_inv.vvp rtl/ecc_mod_inv.v tb/tb_mod_inv.v && vvp sim/tb_mod_inv.vvp

# Full ECC core test (NIST KAT + random vectors)
iverilog -o sim/tb_ecc_top.vvp rtl/ecc_malu.v rtl/ecc_mod_mult.v rtl/ecc_mod_inv.v rtl/ecc_regfile.v rtl/ecc_pau.v rtl/ecc_top.v tb/tb_ecc_top.v && vvp sim/tb_ecc_top.vvp
```

## 3. Launch Visual Panel Demo

```bash
python3 scripts/dashboard.py
```
Opens an interactive web UI at `http://localhost:8088` where you can run live Verilog simulations for any scalar $k$, inspect the hardware block diagram, view FSM execution traces, and verify outputs against the Python NIST P-256 reference.

## 4. Vivado Synthesis & Implementation

```bash
vivado -mode batch -source scripts/vivado_synth.tcl
```
Generates utilization, timing, and power reports in `reports/` and a post-synthesis netlist in `sim/ecc_top_postsynth.v`.

## 5. ASIC RTL-to-GDSII Flow (OpenLane)

```bash
chmod +x scripts/run_openlane.sh
./scripts/run_openlane.sh
```
Produces the routed GDSII layout at `openlane/runs/ecc_run/results/final/gds/ecc_top.gds`.
