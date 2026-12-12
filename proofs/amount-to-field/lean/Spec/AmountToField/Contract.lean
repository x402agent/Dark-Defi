module

public import Spec.Rust
public import SepLogic.Public
public import Spec.AmountToField.Model

/-!
# Public contract of `amount_to_field`

```rust
pub fn amount_to_field(amount: u64) -> [u8; 32] {
    let mut out = [0u8; 32];
    out[24..].copy_from_slice(&amount.to_be_bytes());
    out
}
```

The property `amount_to_field.encoding` for every `amount : u64`, stated over the
model in `Spec.AmountToField.Model`, under the stated documented behaviour of the
standard-library functions it calls: `u64::to_be_bytes`,
`<[u8; 32] as IndexMut<RangeFrom<usize>>>::index_mut` and `<[u8]>::copy_from_slice`.
-/

@[expose] public section

namespace Spec.AmountToField

open Iris Iris.BI Rust2Lean.Public MiniRust.SepLogic

/-- The Rust value of a `[u8; n]` array holding the bytes `bs`, first byte first. -/
def byteArrayVal {PROP : Type} [BI PROP] (S : Vocab PROP) (bs : List UInt8) : S.Value :=
  S.tupleVal (bs.map fun b => S.intVal b.toNat)

/-- The Rust type `[u8; n]`. -/
def byteArrayTy {PROP : Type} [BI PROP] (S : Vocab PROP) (n : Nat) : S.Ty :=
  S.arrayTy (S.intTy false 1) n

/-- The handle of `<[u8]>::copy_from_slice`. -/
abbrev copyFromSliceFn : RustFn := Mir.Fn.«core::slice::<impl [u8]>::copy_from_slice»

/-- The handle of `u64::to_be_bytes`. -/
abbrev toBeBytesFn : RustFn := Mir.Fn.«core::num::<impl u64>::to_be_bytes»

/-- The handle of `<[u8; 32] as IndexMut<RangeFrom<usize>>>::index_mut`, which `out[24..]`
calls. -/
abbrev indexMutFn : RustFn :=
  Mir.Fn.«core::array::<impl core::ops::index::IndexMut<core::ops::range::RangeFrom<usize>> for [u8; 32]>::index_mut»

/--
The documented behaviour of `u64::to_be_bytes(self) -> [u8; 8]`, taken as an assumption: it
returns the 8 bytes of `self` in big-endian order and does not panic.
-/
def toBeBytesContract {PROP : Type} [BI PROP] (S : Vocab PROP) : Prop :=
  -- For every `amount : u64`,
  ∀ amount : ℕ, amount < 2 ^ 64 →
    -- `amount.to_be_bytes()` does not unwind; on normal return,
    ⊢ S.call toBeBytesFn [(S.intVal amount, S.intTy false 8)]
      (S.returns fun v => iprop(
        -- POSTCONDITIONS
        -- it returns the array of the bytes `toBeBytes amount`.
        ⌊v = byteArrayVal S (toBeBytes amount)⌋))

/--
The documented behaviour of `IndexMut::index_mut(&mut self, start..)` on a `[u8; 32]` for
`start <= 32`, taken as an assumption: it returns a mutable slice reference to the
`32 - start` bytes from index `start` on, which borrows them from `self`, and does not panic.
When that borrow ends, the array holds its first `start` bytes followed by whatever bytes
were written through the slice.
-/
def indexMutContract {PROP : Type} [BI PROP] (S : Vocab PROP) : Prop :=
  -- For any array pointer `p`, caller location `loc`, index
  -- `start` and current array bytes `bs`,
  ∀ (p loc : S.Ptr) (start : ℕ) (bs : List UInt8),
    -- PRECONDITIONS
    -- if `start <= 32` and the array holds 32 bytes,
    start ≤ 32 → bs.length = 32 →
    -- and `loc` is a valid `&Location` (the caller location a
    -- `#[track_caller]` function receives),
    S.loadable (S.ptrVal loc) (S.argTy indexMutFn 2) →
    -- and we own the array `*p` holding `bs`,
    S.pointsTo p (byteArrayTy S 32) (byteArrayVal S bs) ⊢
      -- then `(&mut *p)[start..]` does not unwind; on normal
      -- return,
      S.call indexMutFn
        [(S.ptrVal p, S.argTy indexMutFn 0),
          (S.tupleVal [S.intVal start], S.argTy indexMutFn 1),
          (S.ptrVal loc, S.argTy indexMutFn 2)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- there is a pointer `r` such that
          ∃ r : S.Ptr,
            -- it returns the slice reference to `32 - start` bytes
            -- at `r`,
            ⌊v = S.slicePtrVal r (32 - start)⌋ ∗
            -- through which we own the bytes `bs[start..]`,
            S.pointsTo r (byteArrayTy S (32 - start))
              (byteArrayVal S (bs.drop start)) ∗
            -- and, once the borrow ends with the slice holding
            -- any `32 - start` bytes `new`, we own `*p` again,
            -- holding `bs[..start]` followed by `new`.
            (∀ new : List UInt8, ⌊new.length = 32 - start⌋ -∗
              S.pointsTo r (byteArrayTy S (32 - start)) (byteArrayVal S new) -∗
              S.upd (S.pointsTo p (byteArrayTy S 32)
                (byteArrayVal S (bs.take start ++ new))))))

/--
The documented behaviour of `<[u8]>::copy_from_slice(&mut self, src: &[u8])` when both
slices have the same length, taken as an assumption: it copies all bytes of `src` into
`self`, returns `()`, does not panic, and leaves `src` unchanged.
-/
def copyFromSliceContract {PROP : Type} [BI PROP] (S : Vocab PROP) : Prop :=
  -- For any destination `dst`, source `src`, caller location
  -- `loc`, share `q` of the source, current destination bytes
  -- `old` and source bytes `new`,
  ∀ (dst src loc : S.Ptr) (q : Qp) (old new : List UInt8),
    -- PRECONDITIONS
    -- if both slices have the same length,
    old.length = new.length →
    -- and `loc` is a valid `&Location` (the caller location a
    -- `#[track_caller]` function receives),
    S.loadable (S.ptrVal loc) (S.argTy copyFromSliceFn 2) →
    -- and we own the destination's bytes `old`
    iprop(S.pointsTo dst (byteArrayTy S old.length) (byteArrayVal S old) ∗
      -- and a share of the source's bytes `new`,
      S.pointsToF src q (byteArrayTy S new.length) (byteArrayVal S new)) ⊢
      -- then `dst.copy_from_slice(src)` on the slices `dst` and
      -- `src` does not unwind; on normal return,
      S.call copyFromSliceFn
        [(S.slicePtrVal dst old.length, S.argTy copyFromSliceFn 0),
          (S.slicePtrVal src new.length, S.argTy copyFromSliceFn 1),
          (S.ptrVal loc, S.argTy copyFromSliceFn 2)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- it returns `()`,
          ⌊v = S.unitVal⌋ ∗
          -- we own the destination, which now holds `new`,
          S.pointsTo dst (byteArrayTy S old.length) (byteArrayVal S new) ∗
          -- and we get the share of the unchanged source back.
          S.pointsToF src q (byteArrayTy S new.length) (byteArrayVal S new)))

/--
`amount_to_field.encoding`: for every `amount : u64`, `amount_to_field(amount)` does not
panic and, whenever it returns, returns exactly the 32 bytes `amountBytes amount` (this is
a statement about returning calls; it does not by itself say that the call terminates);
these bytes (1) start with 24
zero bytes, (2) have big-endian value `amount` (so below `2^64`, itself below the BN254
modulus `r`), and (3) differ for different amounts.
-/
def amount_to_field_encoding : Property := fun S =>
  -- PRECONDITIONS
  -- If the program's statics (such as the `Location` records
  -- passed to `#[track_caller]` functions) are placed at valid
  -- addresses,
  S.globalsPlaced →
  -- and the standard-library functions `u64::to_be_bytes`,
  -- `IndexMut<RangeFrom<usize>>::index_mut` on `[u8; 32]` and
  -- `<[u8]>::copy_from_slice` behave as documented (above),
  toBeBytesContract S → indexMutContract S → copyFromSliceContract S →
  -- then for every `amount : u64`,
  ∀ amount : ℕ, amount < 2 ^ 64 →
    -- `amount_to_field(amount)` does not unwind; on normal return,
    (⊢ S.call Mir.Fn.«amount_to_field::amount_to_field»
        [(S.intVal amount, S.intTy false 8)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- the returned `[u8; 32]` holds exactly `amountBytes amount`.
          ⌊v = byteArrayVal S (amountBytes amount)⌋))) ∧
    -- These are 32 bytes,
    (amountBytes amount).length = 32 ∧
    -- (1) every byte at an index `i < 24` is zero,
    (∀ i < 24, (amountBytes amount).getD i 0 = 0) ∧
    -- (2) their big-endian value is `amount`,
    beValue (amountBytes amount) = amount ∧
    -- which is below `2^64`, itself below the BN254 modulus `r`,
    beValue (amountBytes amount) < 2 ^ 64 ∧ 2 ^ 64 < bn254R ∧
    -- (3) and a different `amount'` gives different bytes.
    (∀ amount' : ℕ, amount' < 2 ^ 64 →
      amountBytes amount = amountBytes amount' → amount = amount')

end Spec.AmountToField
