module

public import Mathlib

/-!
# Mathematical model of `amount_to_field`

Vocabulary for the property `amount_to_field.encoding` about

```rust
pub fn amount_to_field(amount: u64) -> [u8; 32]
```

in `src/lib.rs`. Byte strings are lists of `u8` values (`UInt8`), first byte first.
-/

@[expose] public section

namespace Spec.AmountToField

/-- The BN254 scalar field modulus `r`. -/
def bn254R : ℕ :=
  21888242871839275222246405745257275088548364400416034343698204186575808495617

/-- The big-endian value of a 32-byte string `out`:
`value(out) = ∑_{i<32} out[i] * 256^(31-i)`. -/
def beValue (out : List UInt8) : ℕ :=
  ∑ i ∈ Finset.range 32, (out.getD i 0).toNat * 256 ^ (31 - i)

/-- The documented result of `u64::to_be_bytes(amount)`: the 8 bytes of `amount`, most
significant first, so byte `k` (for `k < 8`) is `(amount / 256^(7-k)) % 256`. -/
def toBeBytes (amount : ℕ) : List UInt8 :=
  (List.range 8).map fun k => UInt8.ofNat ((amount / 256 ^ (7 - k)) % 256)

/-- The 32 bytes `amount_to_field(amount)` is meant to produce: 24 zero bytes followed by
`amount.to_be_bytes()`. -/
def amountBytes (amount : ℕ) : List UInt8 :=
  List.replicate 24 0 ++ toBeBytes amount

end Spec.AmountToField
