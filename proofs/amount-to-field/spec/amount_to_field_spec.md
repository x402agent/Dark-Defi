# Verify `amount_to_field` (single function, no dependencies)

This crate contains exactly one function, `amount_to_field` in `src/lib.rs`. It is
copied byte-for-byte from the `dark_protocol` Solana program (`src/poseidon.rs`,
lines 97-103). Please verify the code exactly as submitted, and do not modify it.

`amount_to_field(amount: u64) -> [u8; 32]` encodes a lamport amount as a
big-endian field-element byte string: `out[24..32] = amount.to_be_bytes()`, all
other bytes zero. Treat the 32 bytes as a big-endian integer
`value(out) = sum_{i<32} out[i] * 256^(31-i)`. The BN254 scalar field modulus is
`r = 21888242871839275222246405745257275088548364400416034343698204186575808495617`.

## The property for this run (one property: `amount_to_field.encoding`)

For all `a, b : u64`:

1. Zero prefix: for every index `i < 24`, `amount_to_field(a)[i] == 0`.
2. Value: `value(amount_to_field(a)) == a`, so `value(amount_to_field(a)) < 2^64 < r`
   (the output is a canonical field element).
3. Injective: `amount_to_field(a) == amount_to_field(b)` implies `a == b`.

Parts 1 and 3 follow from part 2; prove 2 first. Pure function, total, no
panics: the slice `out[24..]` has length 8, which matches `to_be_bytes()`.

Standard library functions used: `u64::to_be_bytes`, indexing `[u8; 32]` with
`RangeFrom<usize>`, and `<[u8]>::copy_from_slice`. If any of these cannot be proved
from its body, treat its documented standard-library behaviour as a stated
assumption and list each one by name in the boundary. (The dev approved this
policy for the Dark Protocol P4 run on 2026-12-04.)

Report: verdict (proved / refuted / unresolved) per numbered clause, every
assumption used, and any coverage gap.
