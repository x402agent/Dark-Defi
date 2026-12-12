module

public import SepLogic.Public

@[expose] public section

/-!
# Public vocabulary for generic library contracts

`GVocab` adds Rust const and type arguments, trait selection and associated types to `Vocab`.
A generic contract can therefore say which function is called for a particular Rust type,
while keeping type identity separate from memory layout. As in `Vocab`, the raw fields carry
no assumed laws. `SepLogic.PublicLaws` provides explicit law premises: `GenericIdentityLaws`
and `GenericReflectionLaws` relate identities and table facts; `PrimitiveRepresentationLaws`
and `GenericStorageLaws` relate type descriptions; `GenericLoadableLaws`, `NamedShapeLaws`,
`BoxLaws` and `TraitObjectLaws` state value-validity rules; and `RetagLaws`,
`NoRetagOwnershipLaws` and `GenericBorrowingLaws` supply reborrow conditions. A client can
request the needed families or the combined `GVocabLaws`; using it requires proofs of those
premises. No law equates Rust types merely because their layouts agree.

- `RTy` identifies a Rust type. Two types with the same layout can select different trait
  implementations, so equal layouts do not make types equal.
- `RConst` describes a const argument, such as the `N` of `[T; N]`.
- `represents T τ` relates the Rust type `T` to its storage and validity description `τ`.
  An unsized type such as `str` has one too. Having no such description is different from
  having size zero.
- `intConst v signed bytes N`: `N` is the integer `v` of the integer type with this signedness
  (`true` for signed) and width in bytes. On a 64-bit target, a `usize` argument uses
  `intConst v false 8`.
- `isArray E N T`: `T` is the array type `[E; N]`. The separate operation `array` describes
  ownership of consecutive cells.
- `named n cs ts T`: `T` is the named type `n` (a struct, enum or union) at the const arguments
  `cs` and the type arguments `ts`.
- `isStruct es T`, `isEnum vs T` and `isUnion es T`: `T` is a struct, an enum or a union with
  these field types at its own arguments, an enum's variants by their discriminants. The fields
  include private ones, so a contract that relies on them is specific to its toolchain. `Box` has
  none of these shapes.
- `instOf b cs ts c`: `c` is the client's callable instance of the generic body `b` at `cs` and
  `ts`.
- `resolvesTo i cs ts c`: the client records that a call of the source item `i` at `cs` and `ts`
  resolves to `c`. This does not say that the client has a function under `c`.
- `dynMethod i cs ts`: the client dispatches that call dynamically, as for a trait method called
  on a trait object. `wp_call_dyn` states such a call on the arguments the source passes.
- `fnConvention c .Rust` (inherited from `Vocab`): the resolved callable `c` exists and uses the
  Rust calling convention. State the convention needed at a call site alongside its behavioural
  contract; resolution and `wp_call` alone do not determine it.
- `assocTy i cs ts T`: the associated type `i` at `cs` and `ts` is `T` (`<I as Iterator>::Item`).
- `vtableForTrait concrete trait refTy vp`: unsizing `concrete` to a trait object of `trait`
  selects the vtable at `vp`, a vtable for that trait with the layout and `UnsafeCell` ranges
  of the pointee of the reference type `refTy`.
- `dynTrait T trait`: the vtables that pointers to `T` carry are for the trait with identity
  `trait`, the identity `vtableForTrait` takes. It can leave out auto traits that `isDyn`'s
  identity includes.
- `isVTable vp trait`: `vp` points to a vtable the compiler generated for the trait with
  identity `trait`, whatever concrete type it was made for.
- `traitBound trait cs ts holds`: the program records the compiler's answer `holds` to whether
  `cs` and `ts`, `Self` first, meet the bound of `trait`, as it does for the bounds that decide
  which impl a call reaches: `true` that the compiler proved the bound, `false` that it did not,
  which does not say the arguments fail it. Where it records no answer, neither answer holds.
- `thin T`: pointers to `T` carry no metadata.
- `constInt i cs ts n`: the constant item `i` at `cs` and `ts`, such as `<T as Trait>::CONST`
  or the constant `size_of::<T>()` reads, is the integer `n`.
- `constValue i cs ts τ v`: the constant item `i` at `cs` and `ts` is a literal whose value is
  `v` at the type `τ`.
- `noRetag v τ` means that the borrowing step described in `Vocab` leaves both the value and
  its access permissions unchanged. This is stronger than merely preserving its bytes.
  Integers and raw pointers need no refreshed borrowing permissions. A shared reference, or a
  mutable reference or `Box` with an `Unpin` pointee, fails `noRetag` where a retag refreshes
  its permissions, and satisfies it where the retag refreshes nothing, as for a pointee of size
  zero behind a pointer without provenance. A generic contract that permits these references
  should instead state how reborrowing preserves their ownership, using `retaggable` at an
  ownership description supplied for the chosen type.

`instOf` requires an actual instance at the chosen arguments and supplies none when the client
lacks it. `resolvesTo` reads the client's record of how the call resolves, which does not
establish that the callable exists: `fnConvention` does. The named-function, source-item and
named-type operations keep those three kinds of identity separate.
-/

namespace Rust2Lean.Public
open Iris Iris.BI

/-- Rust type identities, generic arguments and call selection available to a public contract. -/
structure GVocab (PROP : Type) [BI PROP] extends Vocab PROP where
  /-- The identity of a Rust type. Types with equal layouts can be different types. -/
  RTy : Type
  /-- A const argument, such as the `N` of `[T; N]`. -/
  RConst : Type
  /-- `represents T τ`: `τ` is the storage and validity description of the Rust type `T`. An
  unsized type has one too, as `str` and a slice `[E]` have. It holds at no `τ` for a type
  without such a description; that is different from having size zero. `GenericIdentityLaws`
  supplies uniqueness, and `PrimitiveRepresentationLaws` and `GenericStorageLaws` relate
  represented type forms to their storage descriptions. -/
  represents : RTy → Ty → Prop
  /-- `intConst v signed bytes N`: the const argument `N` is the integer `v` of the integer type
  with this signedness (`true` for signed) and width in bytes. -/
  intConst : Int → Bool → Nat → RConst → Prop
  /-- `isArray E N T`: `T` is the array type `[E; N]`. This identifies the type and owns no
  cells. `GenericStorageLaws.array_repr` relates represented arrays and element storage under
  its thin-element, count and representation premises; ownership is handled separately by
  `StorageLaws`. -/
  isArray : RTy → RConst → RTy → Prop
  /-- `isBool T`: `T` is the primitive Boolean type `bool`. -/
  isBool : RTy → Prop
  /-- `isInt signed bytes T`: `T` is the fixed-width integer type with this signedness
  (`true` for signed) and width in bytes. `usize` and `isize` have distinct identities. -/
  isInt : Bool → Nat → RTy → Prop
  /-- `isUsize T`: `T` is the target-sized unsigned integer type `usize`. -/
  isUsize : RTy → Prop
  /-- `isIsize T`: `T` is the target-sized signed integer type `isize`. -/
  isIsize : RTy → Prop
  /-- `isFloat bytes T`: `T` is the floating-point type of this width in bytes. -/
  isFloat : Nat → RTy → Prop
  /-- `isChar T`: `T` is the primitive Unicode scalar type `char`. -/
  isChar : RTy → Prop
  /-- `isNever T`: `T` is the uninhabited type `!`. -/
  isNever : RTy → Prop
  /-- `isSlice E T`: `T` is the slice type `[E]`, with nominal element type `E`. -/
  isSlice : RTy → RTy → Prop
  /-- `isStr T`: `T` is the unsized string type `str`. -/
  isStr : RTy → Prop
  /-- `isRef mutable E T`: `T` is `&mut E` when `mutable` is true, and `&E` otherwise. -/
  isRef : Bool → RTy → RTy → Prop
  /-- `isRawPtr mutable E T`: `T` is `*mut E` when `mutable` is true, and `*const E`
  otherwise. This relates Rust type identities, including the pointee type. -/
  isRawPtr : Bool → RTy → RTy → Prop
  /-- `isBox E T`: `T` is `Box<E>`, that is `Box<E, Global>`, a box with the global allocator.
  `E` may be unsized, as in `Box<[u8]>`. This identifies the type only: it asserts no validity,
  ownership or allocation. A `Box` with any other allocator does not satisfy it. `BoxLaws`
  supplies validity and ownership-preserving reborrows for represented boxes with a thin pointee. -/
  isBox : RTy → RTy → Prop
  /-- `isTuple es T`: `T` is the tuple of the nominal types in `es`, in order. The empty
  list denotes `()`, and a singleton denotes a one-element tuple. `GenericLoadableLaws`
  relates validity of a represented tuple to validity of its represented fields. -/
  isTuple : List RTy → RTy → Prop
  /-- `isDyn trait cs ts T`: `T` is the trait-object type identified by `trait`, at the
  const arguments `cs` and type arguments `ts`. The identity names the complete trait-object
  bound, including auto traits; it is not necessarily the identity of its vtable trait. -/
  isDyn : Int → List RConst → List RTy → RTy → Prop
  /-- `vtableFor concrete object vp`: unsizing the concrete Rust type to this trait-object
  type selects the vtable at `vp`. It retains nominal types and generic arguments; equal
  layouts do not identify types. This does not assert pointer validity or ownership. -/
  vtableFor : RTy → RTy → Ptr → Prop
  /-- `vtableForTrait concrete trait refTy vp`: unsizing the concrete Rust type to a trait
  object of the trait with identity `trait` selects the vtable at `vp`. That vtable is for
  this trait, and its size, alignment and `UnsafeCell` byte ranges are those that the
  reference type `refTy` records for its pointee, which must be sized. A `refTy` that is not
  a reference type gives none. This does not assert pointer validity or ownership.
  `VTableLayoutLaws` relates this fact and an already-held vtable-lookup fact to a reference
  layout. It supplies no missing lookup and does not identify the representation of the
  trait-object type with the concrete storage in that vtable. -/
  vtableForTrait : RTy → Int → Ty → Ptr → Prop
  /-- `dynTrait T trait`: the vtables that pointers to `T` carry as their metadata are vtables
  for the trait with identity `trait`, the identity `vtableForTrait` takes. This holds for a
  trait object such as `dyn Tr`, and for a struct whose last field is a trait object, whose
  pointers carry that field's metadata. The identity is that of the vtables' trait, which can
  leave out auto traits that `isDyn`'s identity includes: `dyn Tr + Send` and `dyn Tr` can have
  vtables for the same trait. It holds for at most one `trait`, and for none where pointers to
  `T` carry no vtable. -/
  dynTrait : RTy → Int → Prop
  /-- `isVTable vp trait`: `vp` points to a vtable that the compiler generated for the trait
  with identity `trait`, the identity `vtableForTrait` and `dynTrait` take. It names no concrete
  type, and says nothing of the vtable's size, alignment or methods, nor of how it is laid out.
  This does not assert pointer validity or ownership. -/
  isVTable : Ptr → Int → Prop
  /-- `isFnPtr args ret abi unsafe variadic T`: `T` is the function-pointer type with
  these parameter and result types, ABI identity, safety and C-variadic flag. The ABI identity
  retains Rust type-level ABI distinctions, separately from the machine calling convention.
  A function pointer with an unspecified signature does not satisfy this relation. -/
  isFnPtr : List RTy → RTy → Int → Bool → Bool → RTy → Prop
  /-- `isErasedFnPtr T`: `T` is the placeholder for a function pointer whose signature is left
  out, as in the signature argument of a closure type. It is a type of its own: a function-pointer
  type written in Rust, such as `fn(u8)`, satisfies `isFnPtr` and never this relation. It supplies
  no parameter types, result type, ABI, safety or variadicness. -/
  isErasedFnPtr : RTy → Prop
  /-- `isFnDef item cs ts T`: `T` is the distinct, zero-sized type of the function item
  identified by `item`, at these const and type arguments. It is not a function-pointer type. -/
  isFnDef : Int → List RConst → List RTy → RTy → Prop
  /-- `isClosure item cs ts T`: `T` is the closure type with this source identity and these
  const and type arguments. Captures and their ownership are separate from this nominal identity. -/
  isClosure : Int → List RConst → List RTy → RTy → Prop
  /-- `isExtern item T`: `T` is the opaque type declared by this `extern type` identity. -/
  isExtern : Int → RTy → Prop
  /-- `isRangePattern base ranges T`: `T` restricts values of the scalar type `base` to the
  supplied inclusive ranges. The order and identities of the constant bounds are retained. -/
  isRangePattern : RTy → List (RConst × RConst) → RTy → Prop
  /-- `isNonNullPattern base T`: `T` is the type obtained by excluding null values from `base`.
  Identifying this type does not establish that a particular value satisfies its restriction. -/
  isNonNullPattern : RTy → RTy → Prop
  /-- `named n cs ts T`: `T` is the named type with identity `n`, a struct, enum or union, at
  the const arguments `cs` and the type arguments `ts`. -/
  named : Int → List RConst → List RTy → RTy → Prop
  /-- `isStruct es T`: `T` is a struct whose fields have the Rust types `es`, in declaration
  order, with `T`'s generic arguments in place of the struct's parameters: the fields of
  `Pair<u32>` for `struct Pair<T>(T, u8)` are `[u32, u8]`. Associated and opaque types among the
  type arguments are normalized before the field types are computed. The list includes private
  fields, which a library may change from one version to the next, so a contract that relies on it is
  specific to its toolchain. It says nothing of visibility or layout. It holds at no `es` for a
  type that is not a struct, or for a struct whose fields the program does not record.
  `NamedShapeLaws` relates represented fields to validity, reborrowing and aligned field access. -/
  isStruct : List RTy → RTy → Prop
  /-- `isEnum vs T`: `T` is an enum whose variants are `vs`, in increasing order of discriminant:
  each variant's Rust discriminant, as `variantVal` takes it, with the Rust types of its fields in
  declaration order, with `T`'s generic arguments in place of the enum's parameters. Associated and
  opaque types among the type arguments are normalized before the field types are computed.
  The lists include every variant, also of a `#[non_exhaustive]` enum, and private fields, such as those of
  an enum a library keeps private, so a contract that relies on them is specific to its toolchain.
  It says nothing of visibility, layout or how a value stores its variant. It holds at no `vs` for
  a type that is not an enum, or for an enum whose variants the program does not record.
  `NamedShapeLaws` supplies validity and reborrow rules for a selected represented variant. -/
  isEnum : List (Int × List RTy) → RTy → Prop
  /-- `isUnion es T`: `T` is a union whose fields have the Rust types `es`, in declaration order,
  with `T`'s generic arguments in place of the union's parameters. Associated and opaque types
  among the type arguments are normalized before the field types are computed. The list includes
  private fields, so a contract that relies on it is specific to its toolchain. It says nothing of
  visibility or layout. It holds at no `es` for a type that is not a union, or for a union whose
  fields the program does not record. `NamedShapeLaws` states the validity and no-retag rules
  for a represented union, following the Miri interpretation described there. -/
  isUnion : List RTy → RTy → Prop
  /-- `instOf b cs ts c`: the callable `c` is the client's instance of the generic body `b` at
  `cs` and `ts`. It holds only where the client has that instance, and states no call. -/
  instOf : Int → List RConst → List RTy → Int → Prop
  /-- `resolvesTo i cs ts c`: the client records that a call of the source item `i` at `cs` and
  `ts` resolves to the callable `c`, as a trait method does to the impl it selects. It states
  neither a call nor a calling convention, and the record alone does not establish that the
  client has a function under `c`: `fnConvention` states that the callable exists. -/
  resolvesTo : Int → List RConst → List RTy → Int → Prop
  /-- `dynMethod i cs ts`: the client dispatches a call of the trait method `i` at `cs` and `ts`
  dynamically, as it does `<dyn Write as Write>::write_str`: the call runs the method of the type
  the receiver's trait object was made from. A method called on a type that is not a trait object
  is resolved instead (`resolvesTo`) and does not satisfy this. It names no receiver and grants
  no call (`wp_call_dyn`). -/
  dynMethod : Int → List RConst → List RTy → Prop
  /-- `wp_call_dyn i cs ts args ret before Q`: a call of the trait method `i` at `cs` and `ts` on
  the arguments `args` of the source call, the receiver first at its own type, such as
  `&mut dyn Write`, into a result of type `ret`, is valid and meets `Q`, as `wp_call_unwind`
  describes outcomes and panic payloads. The client must dispatch the method dynamically
  (`dynMethod`). The receiver must hold a trait-object pointer: it is that pointer, or a struct
  with the pointer as its one pointer field, as in `Pin<&mut Self>`. Only the first form has a
  contract proved at it so far, so the second is untested. The call runs the method of the type
  the trait object was made from, on the object's data pointer and the other arguments
  unchanged. Each argument, the receiver included, must be a valid value of its type, so no
  argument is a reference to an uninhabited type; that method must use the Rust calling
  convention and return `ret`. This states one call and names no callable: it is a claim of its
  own, which a `wp_call` or `wp_call_unwind` of the method that runs does not stand for. It gives
  no access to the object: a contract that concludes it states what the method needs as
  premises. -/
  wp_call_dyn : Int → List RConst → List RTy → List (Value × Ty) → Ty → List Ptr →
    (CallOutcome Value → List Ptr → PROP) → PROP
  /-- `assocTy i cs ts T`: the associated type `i` at `cs` and `ts`, such as
  `<I as Iterator>::Item` at `ts = [I]`, is `T`. -/
  assocTy : Int → List RConst → List RTy → RTy → Prop
  /-- `traitBound trait cs ts holds`: the program records the compiler's answer `holds` to
  whether the arguments `cs` and `ts`, `Self` first, meet the bound of the trait with identity
  `trait`: `true` that the compiler proved the bound, `false` that it did not prove it. A `false`
  covers a bound the arguments fail and also one the compiler could not decide, as when the
  answer is ambiguous or the search passes the recursion limit, so it does not say that the
  arguments fail the bound. The program records the answer for the bounds that decide which impl
  a call reaches, such as a specialising impl's `T: Copy` or `I: TrustedLen`, at the arguments
  of the calls it makes, and for `T: Unsize<dyn Trait>` where `try_as_dyn` asks. Where it
  records no answer, the relation holds at neither `true` nor `false` and says nothing of the
  bound. A contract's case on a recorded `false` is the case where the compiler did not prove
  the bound: it states what the program does there, such as a call reaching the default impl,
  and nothing that needs the arguments to fail the bound. It states no case on the lack of a
  recorded `true`. -/
  traitBound : Int → List RConst → List RTy → Bool → Prop
  /-- `thin T`: pointers to `T` carry no metadata, as pointers to a sized type do. -/
  thin : RTy → Prop
  /-- `noRetag v τ`: a retag, the borrowing step `Vocab` describes, leaves `v` at type `τ`
  unchanged, the value and its access permissions alike, as it does an integer or a raw pointer.
  This is stronger than keeping its bytes. A retag that refreshes the permissions of a shared
  reference, or of a mutable reference or `Box` whose pointee is `Unpin`, changes it, and
  `noRetag` fails of that value. It still holds of a reference whose retag refreshes nothing,
  such as a valid one without provenance to an inhabited pointee of size zero at a non-null
  aligned address. `RetagLaws` supplies primitive producers. `NoRetagOwnershipLaws` turns a
  no-retag fact supplied by ownership into a return-capable reborrow condition; `BorrowingLaws`
  then derives ordinary ownership preservation. The converse is not asserted. -/
  noRetag : Value → Ty → Prop
  /-- `constInt i cs ts n`: the constant item `i` at the const arguments `cs` and the type
  arguments `ts`, such as `<T as Trait>::CONST` at `ts = [T]` or the constant that
  `size_of::<T>()` reads, is the integer `n`: the compiler evaluated it to `n`, at an integer
  type whose range holds `n`. It holds only at the arguments where the program records the
  constant, for at most one `n`, and never for a constant of another type, such as a Boolean,
  a struct or a pointer. It does not say which integer type, nor that `n` is the size or the
  alignment of any type: a contract that needs that states it with `represents` and `layout`. -/
  constInt : Int → List RConst → List RTy → Int → Prop
  /-- `constValue i cs ts τ v`: the constant item `i` at the const arguments `cs` and the type
  arguments `ts`, such as `<T as Trait>::CONST` at `ts = [T]`, is a literal whose value is `v`
  at the type `τ`. A literal is one of: an integer at an integer type whose range holds it; a
  Boolean at the Boolean type; an address without provenance at a pointer type, within the
  address range and not null at a function pointer type; a struct or tuple of one literal for
  each field of `τ`, at that field's type; an array of one literal for each element `τ` counts,
  at its element type; a variant of the enum `τ`, of a literal at the type of that variant's
  fields. It holds only at the arguments where the program records the constant, for at most
  one `τ` and one `v`, and never for a constant the program records with a computation, or a
  pointer to a global, a function or a vtable, in it. In Rust terms, the program records none
  of these as a literal, so it never holds for one, or for a struct, tuple, array or enum
  variant that holds one: a `char`; a float; a union, such as `MaybeUninit<u8>`; a wide
  pointer, such as a `&str`, a `&[u8]` or a `&dyn Trait`; a value of a type declared with a
  restricted range of valid values, such as `NonZero<u8>` or `NonNull<u8>`. It does not say
  that `v` is a valid value of `τ`: a contract that needs that states it with `loadable`. No
  law family states that uniqueness or relates it to other fields yet. -/
  constValue : Int → List RConst → List RTy → Ty → Value → Prop

/-- `c` is the client's instance of the generic body `b` at the const arguments `cs` and the type
arguments `ts`. -/
abbrev GVocab.inst {PROP : Type} [BI PROP] (S : GVocab PROP) (b : RustBody) (cs : List S.RConst)
    (ts : List S.RTy) (c : Int) : Prop :=
  S.instOf b.id cs ts c

/-- The client resolves a call of the source item `i` at `cs` and `ts` to the callable `c`. -/
abbrev GVocab.resolves {PROP : Type} [BI PROP] (S : GVocab PROP) (i : RustItem)
    (cs : List S.RConst) (ts : List S.RTy) (c : Int) : Prop :=
  S.resolvesTo i.id cs ts c

/-- `T` is the named type `n` at the arguments `cs` and `ts`. -/
abbrev GVocab.isNamed {PROP : Type} [BI PROP] (S : GVocab PROP) (n : RustTypeName)
    (cs : List S.RConst) (ts : List S.RTy) (T : S.RTy) : Prop :=
  S.named n.id cs ts T

/-- The associated type `i` at `cs` and `ts` is `T`. -/
abbrev GVocab.assoc {PROP : Type} [BI PROP] (S : GVocab PROP) (i : RustItem)
    (cs : List S.RConst) (ts : List S.RTy) (T : S.RTy) : Prop :=
  S.assocTy i.id cs ts T

/-- The client dispatches a call of the trait method `i` at `cs` and `ts` dynamically. -/
abbrev GVocab.isDynMethod {PROP : Type} [BI PROP] (S : GVocab PROP) (i : RustItem)
    (cs : List S.RConst) (ts : List S.RTy) : Prop :=
  S.dynMethod i.id cs ts

/-- A call of the trait method `i` at `cs` and `ts` on a trait object, on the arguments `args` of
the source call, into a result of type `ret`, meets `Q`. -/
abbrev GVocab.callDyn {PROP : Type} [BI PROP] (S : GVocab PROP) (i : RustItem)
    (cs : List S.RConst) (ts : List S.RTy) (args : List (S.Value × S.Ty)) (ret : S.Ty)
    (before : List S.Ptr) (Q : CallOutcome S.Value → List S.Ptr → PROP) : PROP :=
  S.wp_call_dyn i.id cs ts args ret before Q

/-- A generic Rust contract stated using public type identities, calls and ownership claims. -/
abbrev GProperty := ∀ {PROP : Type} [BI PROP], GVocab PROP → Prop

/-- Use a contract that needs no generic arguments as a contract for a generic program. -/
abbrev Property.toGeneric (P : Property) : GProperty := fun S => P S.toVocab

end Rust2Lean.Public
