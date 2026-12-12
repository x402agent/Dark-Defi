# Assumptions and coverage limits

Quoted or condensed from Aristotle's own summary (SUMMARY.verbatim.md). If any of these fails, the result says nothing about that case.

## Assumed

- **spec:** A1, A2, R1, R2, C1 (C1-CR only in clause (f)), L1, L2 and L3, as stated in spec/dark-protocol_spec.md. INV is not needed.
- **owner approval:** The AccountInfo, CpiContext and transfer-Err values that anchor-lang returns are valid Rust values.
- **owner approval:** The documented behaviour of each std function listed in the property's comments is treated as a stated assumption (u64::to_be_bytes, <[u8; 32] as IndexMut<RangeFrom<usize>>>::index_mut, <[u8]>::copy_from_slice, and the Frontier::insert helpers named in the question).
- **owner approval:** Call-history parts of (b)-(d) and (f) ("exactly once", "in this order", the compared leaf is the one passed to Frontier::insert) are accepted at the level of the calls deposit makes to its callees' stated contracts, each contract call recorded once, in order. There is no theorem tying one execution to its sequence of machine-level calls.
- **Aristotle (standard):** Every Rust object is smaller than 2^56 bytes.
- **Aristotle (scope):** Release build for x86-64 Linux. Results describe calls that return; a panic is an allowed outcome.

## Not verified

- The target_os = "solana" build. Its target-dependent dependency code is covered only by C1, L3 and R2.
- The bodies of anchor-lang, solana-poseidon, ark-ff/ark-bn254, groth16-solana and the Rust std functions deposit uses.
- Termination, compute units and stack size.
- The deployed on-chain binary (the verdict is about the Rust source).
