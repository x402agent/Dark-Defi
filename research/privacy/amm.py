"""Constant-product FHE quote for a public reserve snapshot and private lot count."""
from concrete import fhe


def compile_quote(x, y, fee_bps=30):
    if any(type(v) is not int for v in (x, y, fee_bps)):
        raise TypeError("integer lots and basis points required")
    if not (0 < x < 256 and 0 < y < 256 and 0 <= fee_bps < 10000):
        raise ValueError("invalid reserve or fee")

    def quote(lots):
        net = lots * (10000 - fee_bps)
        return y * net // (10000 * x + net)

    table = fhe.LookupTable([quote(i) for i in range(16)])

    @fhe.compiler({"lots": "encrypted"})
    def evaluate(lots):
        return table[lots]

    return evaluate.compile(range(16))


if __name__ == "__main__":
    circuit = compile_quote(40, 90)
    circuit.keygen()
    for lots in range(16):
        encrypted = circuit.encrypt(lots)
        result = circuit.run(encrypted)
        out = circuit.decrypt(result)
        assert out == 90 * lots * 997 // (40000 + lots * 997)
        assert (40 + lots) * (90 - out) >= 3600
    print("16 encrypted quotes passed")
