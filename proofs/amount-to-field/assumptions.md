# Assumptions and coverage limits

Quoted or condensed from Aristotle's own summary (SUMMARY.verbatim.md). If any of these fails, the result says nothing about that case.

## Assumed

- **owner approval:** u64::to_be_bytes returns the 8 big-endian bytes of its input and does not panic.
- **owner approval:** <[u8; 32] as IndexMut<RangeFrom<usize>>>::index_mut: for start <= 32, it returns a &mut [u8] of length 32 - start that borrows arr[start..], and does not panic. When the borrow ends, the array holds its first start bytes followed by whatever was written through the slice.
- **owner approval:** <[u8]>::copy_from_slice: for slices of equal length, it copies src into dst, returns (), does not panic, and leaves src unchanged.
- **Aristotle:** The program's statics (the Location records passed to the #[track_caller] calls index_mut and copy_from_slice) sit at valid, aligned addresses.
- **Aristotle (standard):** Every Rust object is smaller than 2^56 bytes (the objects here are at most 32 bytes).
- **Aristotle (scope):** Release profile, x86-64, debug assertions off.

## Not verified

- The bodies of the three standard-library functions above.
- Termination: amount_to_field.totality is unresolved (FAILED / INCOMPLETE in the API). It is not a refutation and no counterexample is claimed.
