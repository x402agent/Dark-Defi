As you approved, `dark_protocol.deposit.binding` (P4) now treats the call-history parts at the level of the calls `deposit` makes to its callees' stated contracts. Under that reading the property is **proved**, and its Properties row is now marked `proved`. The results hold for the crate built in release mode for x86-64 Linux, which you approved earlier.

**Proved (no undefined behaviour for any input; a panic is an allowed outcome; results describe calls that return):**
- **(a) Error order:** `deposit` returns `ZeroAmount`, `ZeroCommitment`, `NonCanonicalFieldElement` and `TreeFull` in exactly the cases and order the spec gives. On each of these errors `pool` is unchanged, and no transfer, `Frontier::insert` call or event has happened.
- **(b)–(d) Leaf, transfer and insert:**
  - Before the transfer, `leaf = poseidon2(&cm, &amount_to_field(amount))` is computed, and under C1 it returns `Ok`.
  - `system_program::transfer` is called once, with `amount`. If it fails, `deposit` returns an `Err` and leaves `pool` unchanged. This is not claimed to be the same error value the CPI returned.
  - `Frontier::insert` is then called once with `leaf`, on the frontier as it was on entry.
  - On `Ok(())`, `pool.current_root` is the returned root and the only event is `NoteDeposited { cm, leaf, leaf_index, new_root }`.
- **How "once" and "in order" are proved:** each individual call to a callee's stated contract is recorded once, in the order it is made.
  - `poseidon2`, `system_program::transfer`, `Frontier::insert` and the `emit!` log are each called at most once, in that order.
  - `deref_mut` on `pool` is called only after `Frontier::insert` returns `Ok`, once per `pool` field write: seven times on `Ok(())` and six times on the `ArithmeticOverflow` path.
  - A separate check of the compiled control flow of `deposit`, which relies on no contract, agrees with these counts and finds no indirect calls.
  - There is no theorem tying one execution to its sequence of machine-level calls.
- **(e) `amount_to_field`:** it is injective on `u64`, bytes 0..24 are zero, and its value is below \(2^{64} < r\). This needs no cryptographic assumption.
- **(f) Equal leaves:** with C1-CR as a hypothesis, two successful `deposit` calls whose recorded `Frontier::insert` calls had equal leaves had equal `cm` and `amount`.

**Code covered:** proofs of the actual function bodies cover `deposit` and its closure, `amount_to_field`, `is_canonical_field_element`, `poseidon2`, `Frontier::insert`, `zero_chain`, `zero_chain_20`, `combine`, `RootHistory::push` and the `DarkError` → `u32` conversion.

**Not verified:**
- The `target_os = "solana"` build. Its target-dependent dependency code is covered only by C1, L3 and R2.
- The bodies of anchor-lang, solana-poseidon, ark-ff/ark-bn254, groth16-solana and the Rust std functions `deposit` uses.
- Termination, compute units and stack size are out of scope.

**Assumed:**
- From your spec: A1, A2, R1, R2, C1 (C1-CR only in (f)), L1, L2 and L3. INV is not needed.
- With your approval: the `AccountInfo`, `CpiContext` and transfer-`Err` values that anchor-lang returns are valid Rust values.
- With your approval: the documented behaviour of each std function listed in the property's comments.
- Standard environment assumption, applying to all results: every Rust object is smaller than \(2^{56}\) bytes.

If any of these fails, the result says nothing about that case.