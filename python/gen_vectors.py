"""
Generate hex test vector files for Verilog testbenches.
Writes vectors to sim/vectors/ for unit and core tests.
"""

import os
import random
from ecc_ref import P, GX, GY, mod_add, mod_sub, mod_mul, mod_inv, point_double, point_add, scalar_mult, NIST_KAT_VECTORS

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "sim", "vectors")


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    rng = random.Random(42)

    # 1. MALU vectors: a, b, a+b mod p, a-b mod p
    with open(os.path.join(OUT_DIR, "malu_vectors.hex"), "w") as f:
        pairs = [
            (0, 0),
            (P - 1, 1),
            (P - 1, P - 1),
            (1, 2),
            (GX, GY),
        ]
        for _ in range(15):
            pairs.append((rng.randrange(0, P), rng.randrange(0, P)))
        for a, b in pairs:
            f.write(f"{a:064x} {b:064x} {mod_add(a, b):064x} {mod_sub(a, b):064x}\n")

    # 2. Modular Multiplier vectors: a, b, (a*b) mod p
    with open(os.path.join(OUT_DIR, "mod_mult_vectors.hex"), "w") as f:
        pairs = [
            (0, 0),
            (1, GX),
            (P - 1, P - 1),
            (GX, GY),
        ]
        for _ in range(16):
            pairs.append((rng.randrange(0, P), rng.randrange(0, P)))
        for a, b in pairs:
            f.write(f"{a:064x} {b:064x} {mod_mul(a, b):064x}\n")

    # 3. Modular Inverter vectors: a, a^(-1) mod p
    with open(os.path.join(OUT_DIR, "mod_inv_vectors.hex"), "w") as f:
        vals = [1, 2, 3, P - 1, GX, GY]
        for _ in range(10):
            vals.append(rng.randrange(1, P))
        for a in vals:
            f.write(f"{a:064x} {mod_inv(a):064x}\n")

    # 4. Core scalar_mult vectors: k, px, py, qx, qy
    with open(os.path.join(OUT_DIR, "ecc_core_vectors.hex"), "w") as f:
        for vec in NIST_KAT_VECTORS:
            f.write(f"{vec['k']:064x} {GX:064x} {GY:064x} {vec['qx']:064x} {vec['qy']:064x}\n")
        # Add 3 randomized vectors
        for _ in range(3):
            k = rng.randrange(1, P - 1)
            qx, qy = scalar_mult(k, (GX, GY))
            f.write(f"{k:064x} {GX:064x} {GY:064x} {qx:064x} {qy:064x}\n")

    print(f"Generated test vectors in {OUT_DIR}")


if __name__ == "__main__":
    main()
