# How to re-check

Project: https://aristotle.harmonic.fun/projects/ecab0dea-b83b-48ca-84b6-f76b0237efe7
Verdict-bearing task: `2abcf799-2eb9-4910-ad98-c76b2d59ec1d` (status `COMPLETE_WITH_ERRORS`)

## 1. Read Aristotle's record (read-only)

```sh
aristotle properties ecab0dea-b83b-48ca-84b6-f76b0237efe7 --json   # compare with properties.json
aristotle show ecab0dea-b83b-48ca-84b6-f76b0237efe7 --task 2abcf799-2eb9-4910-ad98-c76b2d59ec1d --json
aristotle questions ecab0dea-b83b-48ca-84b6-f76b0237efe7 --json
```

Viewing the project page needs the owner's Aristotle login.

## 2. Check the source hashes

```sh
sha256sum -c source/MANIFEST.sha256   # where a manifest is present
```

Source provenance: https://github.com/Solizardking/Dark-Protocol @ 975b1e1f69ef518da8d57913c15e76975e9867ef, dark-protocol/programs/dark-protocol/src/poseidon.rs lines 97-103. source/src/lib.rs is byte-identical to those 7 lines (verified with cmp). sha256 443e231b584199e0f6eca29d65dbecf2bde54f813908fa55e8c25e3d50d21aa2.

## 3. Local Lean check

Environment: Lean 4.34.0 (elan), Mathlib rev 5ed2965, iris-lean rev 391b22c; `lake update && lake exe cache get && lake build` on a Linux x86-64 box

Result (run 2026-12-07): PASSED: "Build completed successfully (9033 jobs)", no errors, 1m06s with the Mathlib cache. This checks that the public spec files (Spec/, SepLogic/) compile. It does not re-run the implementation proofs.

```sh
cd lean
lake build
```

## What a local check does and does not show

Compiling the public Lean files shows that the property statements are well-formed Lean. The proofs of the implementation are produced and held by Aristotle (Harmonic). A verdict in this bundle means "Aristotle returned this verdict under the stated assumptions", not "you have re-run the proof". Spec/AmountToField/{Model,Contract}.lean state the property; Spec/BUILD.md says building them checks that the public specification compiles and does not rerun the implementation proofs.
