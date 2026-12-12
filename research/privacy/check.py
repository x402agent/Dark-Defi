"""Compare public source evidence and the four-input withdrawal verifier."""
import json
import hashlib
import re
from pathlib import Path

root = Path(__file__).resolve().parents[2]
program = root / "dark-protocol/programs/dark-protocol"
evidence = root / "proofs"


def require(ok, label):
    if not ok:
        raise ValueError(label)


def check(base, rows):
    for row in rows:
        digest, name = row.split("  ", 1)
        require(hashlib.sha256((base / name).read_bytes()).hexdigest() == digest, name)
    print(base.name, len(rows), "file hashes match")


for name in ["amount-to-field", "p4-deposit-binding"]:
    folder = evidence / name
    check(folder, (folder / "BUNDLE.sha256").read_text().splitlines())

manifest = evidence / "p4-deposit-binding/source/MANIFEST.sha256"
lines = manifest.read_text().splitlines()
sources = [line for line in lines if re.fullmatch(r"[0-9a-f]{64}  (Cargo.toml|src/\w+\.rs)", line)]
require(len(sources) == 8, "source count")
# The evidence bundle is historical. All seven Rust files must still be
# byte-identical. Accept only the two exact build-metadata edits from PR #8
# in the current Cargo.toml; never rewrite historical evidence to match.
historical_manifest, = [row for row in sources if row.endswith("  Cargo.toml")]
expected_digest, _ = historical_manifest.split("  ", 1)
current = (program / "Cargo.toml").read_bytes()
msrv = b'edition = "2021"\nrust-version = "1.84"\n'
anchor_pin = b'anchor-lang = "=0.32.1"\n'
require(current.count(msrv) == 1 and current.count(anchor_pin) == 1,
        "expected exact SBF toolchain metadata")
historical = current.replace(msrv, b'edition = "2021"\n', 1)
historical = historical.replace(anchor_pin, b'anchor-lang = "0.32.1"\n', 1)
require(hashlib.sha256(historical).hexdigest() == expected_digest,
        "Cargo.toml differs beyond the two locked-build changes")
check(program, [row for row in sources if row != historical_manifest])
print("Cargo.toml matches historical evidence after reversing two known metadata edits")

vk = json.loads((root / "dark-protocol/zk/withdraw.vkey.json").read_text())
rust = (program / "src/vk.rs").read_text()
require(vk["nPublic"] == 4 and len(vk["IC"]) == 5, "input count")
coords = vk["vk_alpha_1"][:2]
for key in ("vk_beta_2", "vk_gamma_2", "vk_delta_2"):
    for pair in vk[key][:2]:
        coords.extend(reversed(pair))
for point in vk["IC"]:
    coords.extend(point[:2])
expected = b"".join(int(value).to_bytes(32, "big") for value in coords)
actual = bytearray()
for label in ("ALPHA_G1", "BETA_G2", "GAMMA_G2", "DELTA_G2", "IC"):
    array = rust.split("pub const VK_" + label + ":")[1].split(" = ")[1].split("];")[0]
    actual.extend(map(int, re.findall(r"\d+", array)))
require(expected == actual and len(actual) == 768, "verification key mismatch")
print("All 768 verification key bytes agree")
