# Building the public specification of `amount_to_field`

These files state the property `amount_to_field.encoding` about
`pub fn amount_to_field(amount: u64) -> [u8; 32]` in `src/lib.rs`:

- `Spec/AmountToField/Model.lean`: the mathematical model (`bn254R`, `beValue`,
  `toBeBytes`, `amountBytes`).
- `Spec/AmountToField/Contract.lean`: the property `amount_to_field_encoding` and the
  documented standard-library behaviour it assumes (`toBeBytesContract`,
  `indexMutContract`, `copyFromSliceContract`).
- `Spec/Rust.lean`: the generated names of the program's functions.
- `SepLogic/Public.lean`, `SepLogic/Pure.lean`, `SepLogic/PublicGeneric.lean`: the public
  vocabulary the contracts are written in.

Building them checks that the public specifications compile. It does not rerun the
implementation proofs.

The second property, `amount_to_field.totality` (every call finishes), is not stated in these
files: the public vocabulary describes calls only up to their return and has no form for a call
that must finish. That property and the termination-extended standard-library assumptions it
rests on are described in prose in the Properties table.

## Steps

1. Install `elan` (the Lean toolchain manager):

   ```sh
   curl https://elan.lean-lang.org/elan-init.sh -sSf | sh
   ```

2. Put the published `Spec/` and `SepLogic/` directories in a fresh directory, and add
   these two files next to them.

   `lean-toolchain`:

   ```
   leanprover/lean4:v4.34.0
   ```

   `lakefile.toml`:

   ```toml
   name = "amount_to_field_spec"
   defaultTargets = ["Spec", "SepLogic"]

   [[require]]
   name = "mathlib"
   git = "https://github.com/leanprover-community/mathlib4.git"
   rev = "5ed2965256430c3649e86755f9576b54eca72435"

   [[require]]
   name = "iris"
   git.url = "https://github.com/leanprover-community/iris-lean"
   git.subDir = "Iris"
   rev = "391b22c69f63169c3b1c9dbb0ff736ebeef6514f"

   [[lean_lib]]
   name = "Spec"
   globs = ["Spec.+"]

   [[lean_lib]]
   name = "SepLogic"
   globs = ["SepLogic.+"]
   ```

3. From that directory, run:

   ```sh
   lake update
   lake exe cache get   # optional: downloads prebuilt Mathlib
   lake build
   ```
