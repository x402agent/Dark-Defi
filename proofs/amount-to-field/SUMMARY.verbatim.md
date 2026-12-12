`amount_to_field` in `src/lib.rs` was checked exactly as submitted, with no source changes. All three numbered clauses of `amount_to_field.encoding` are **proved** for every `amount: u64`, along with the no-panic guarantee, under the assumptions below. Totality, meaning that every call actually returns, is **unresolved**, because the available verification only covers calls that return.

**Verdict per clause** (for every `a, b: u64`)
- **Never panics: proved.** The call never unwinds and has no undefined behaviour.
- **Returned value: proved.** Whenever the call returns, it returns exactly the 32 bytes `amountBytes a`: 24 zero bytes followed by `a.to_be_bytes()`.
- **Clause 1, zero prefix: proved.** `amount_to_field(a)[i] == 0` for every `i < 24`.
- **Clause 2, value: proved.** `value(amount_to_field(a)) == a`, so the value is below \(2^{64}\), which is below the BN254 modulus `r`. The output is a canonical field element.
- **Clause 3, injectivity: proved.** `amount_to_field(a) == amount_to_field(b)` implies `a == b`.
- **Totality: unresolved.** The verification only describes calls that return, so it does not show that every call finishes. `amount_to_field` itself has no loops or recursion, but termination also depends on the three standard-library functions it calls, and their assumed contracts say nothing about terminating. The Properties table tracks this as `amount_to_field.totality`, still open.

The statement is `amount_to_field_encoding` in `Spec/AmountToField/Contract.lean`, with its model in `Spec/AmountToField/Model.lean`. `Spec/BUILD.md` explains how to compile the public specification on its own.

**Verified:** the body of `amount_to_field`, built with the release profile on x86-64 with debug assertions off. This covers:
- creating `[0u8; 32]`
- the `&mut out` and `out[24..]` borrows
- borrowing the temporary returned by `to_be_bytes()` as an 8-byte `&[u8]`
- every reference retag
- ending every borrow
- moving `out` into the return value

**Assumed (your approved policy; not proved from their bodies):**
- `u64::to_be_bytes` returns the 8 big-endian bytes of its input and does not panic.
- `<[u8; 32] as IndexMut<RangeFrom<usize>>>::index_mut`: for `start <= 32`, it returns a `&mut [u8]` of length `32 - start` that borrows `arr[start..]`, and does not panic. When the borrow ends, the array holds its first `start` bytes followed by whatever was written through the slice.
- `<[u8]>::copy_from_slice`: for slices of equal length, it copies `src` into `dst`, returns `()`, does not panic, and leaves `src` unchanged.

If any of these does not behave as documented, the result says nothing about `amount_to_field`. The property also assumes that the program's statics (the `Location` records passed to the `#[track_caller]` calls `index_mut` and `copy_from_slice`) sit at valid, aligned addresses. As a standard environment assumption, every Rust object is smaller than \(2^{56}\) bytes; the objects here are at most 32 bytes.

**Coverage gaps:** the bodies of the three standard-library functions above, and termination (the totality item).

**Published:** `src/lib.rs`, `Cargo.toml`, `Cargo.lock` and `amount_to_field_spec.md`, unchanged, plus the public specification files and `Spec/BUILD.md`.