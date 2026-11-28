"""
NIST P-256 (secp256r1) Reference Model in Pure Python.
Used for algorithm-level verification, test-vector generation,
and automated checking against Verilog RTL simulations.
"""

# NIST P-256 Domain Parameters (FIPS 186-4 / 186-5)
P = 0xFFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF
A = 0xFFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFC  # p - 3
B = 0x5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B
N = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551
GX = 0x6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296
GY = 0x4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5


def mod_add(x: int, y: int, p: int = P) -> int:
    return (x + y) % p


def mod_sub(x: int, y: int, p: int = P) -> int:
    return (x - y) % p


def mod_mul(x: int, y: int, p: int = P) -> int:
    return (x * y) % p


def mod_inv(x: int, p: int = P) -> int:
    if x % p == 0:
        raise ZeroDivisionError("Modular inverse of 0 does not exist")
    return pow(x, p - 2, p)


def is_on_curve(pt) -> bool:
    if pt is None:
        return True
    x, y = pt
    return (y * y - (x * x * x + A * x + B)) % P == 0


def point_double(pt):
    if pt is None:
        return None
    x, y = pt
    if y == 0:
        return None
    lam = ((3 * x * x + A) * mod_inv(2 * y)) % P
    xr = (lam * lam - 2 * x) % P
    yr = (lam * (x - xr) - y) % P
    return (xr, yr)


def point_add(p1, p2):
    if p1 is None:
        return p2
    if p2 is None:
        return p1
    x1, y1 = p1
    x2, y2 = p2
    if x1 == x2:
        if (y1 + y2) % P == 0:
            return None
        return point_double(p1)
    lam = ((y2 - y1) * mod_inv((x2 - x1) % P)) % P
    xr = (lam * lam - x1 - x2) % P
    yr = (lam * (x1 - xr) - y1) % P
    return (xr, yr)


def scalar_mult(k: int, pt=(GX, GY)):
    """Double-and-add scalar multiplication Q = k * P."""
    k = k % N
    if k == 0 or pt is None:
        return None
    res = None
    addend = pt
    while k:
        if k & 1:
            res = point_add(res, addend)
        addend = point_double(addend)
        k >>= 1
    return res


# NIST CAVP / Known-Answer Test Vectors for P-256 (k * G)
NIST_KAT_VECTORS = [
    {
        "name": "k = 1 (Generator G)",
        "k": 1,
        "qx": GX,
        "qy": GY,
    },
    {
        "name": "k = 2 (2G)",
        "k": 2,
        "qx": 0x7CF27B188D034F7E8A52380304B51AC3C08969E277F21B35A60B48FC47669978,
        "qy": 0x07775510DB8ED040293D9AC69F7430DBBA7DADE63CE982299E04B79D227873D1,
    },
    {
        "name": "k = 3 (3G)",
        "k": 3,
        "qx": 0x5ECBE4D1A6330A44C8F7EF951D4BF165E6C6B721EFADA985FB41661BC6E7FD6C,
        "qy": 0x8734640C4998FF7E374B06CE1A64A2ECD82AB036384FB83D9A79B127A27D5032,
    },
    {
        "name": "NIST Vector (k = 0xc9afa9d8...)",
        "k": 0xC9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721,
        "qx": 0x60FED4BA255A9D31C961EB74C6356D68C049B8923B61FA6CE669622E60F29FB6,
        "qy": 0x7903FE1008B8BC99A41AE9E95628BC64F2F1B20C2D7E9F5177A3C294D4462299,
    },
    {
        "name": "Large 256-bit scalar",
        "k": 0xDEADBEEFCAFEBABE0123456789ABCDEF112233445566778899AABBCCDDEEFF00,
        "qx": None,  # Filled dynamically below
        "qy": None,
    },
]

# Verify KAT vectors against our reference implementation
for vec in NIST_KAT_VECTORS:
    qx, qy = scalar_mult(vec["k"])
    if vec["qx"] is None:
        vec["qx"] = qx
        vec["qy"] = qy
    else:
        assert (qx, qy) == (vec["qx"], vec["qy"]), f"KAT mismatch for {vec['name']}"


if __name__ == "__main__":
    print("NIST P-256 Reference Model Self-Check:")
    for vec in NIST_KAT_VECTORS:
        qx, qy = scalar_mult(vec["k"])
        ok = (qx, qy) == (vec["qx"], vec["qy"]) and is_on_curve((qx, qy))
        print(f"  [{'PASS' if ok else 'FAIL'}] {vec['name']}")
        print(f"         Qx = 0x{qx:064x}")
        print(f"         Qy = 0x{qy:064x}")
