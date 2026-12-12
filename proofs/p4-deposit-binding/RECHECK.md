# How to re-check

Project: https://aristotle.harmonic.fun/projects/2180d381-18d6-4ca8-a1d8-6053aa24aae7
Verdict-bearing task: `1da23066-b7d3-4566-b10e-2ae7218a901d` (status `COMPLETE`)

## 1. Read Aristotle's record (read-only)

```sh
aristotle properties 2180d381-18d6-4ca8-a1d8-6053aa24aae7 --json   # compare with properties.json
aristotle show 2180d381-18d6-4ca8-a1d8-6053aa24aae7 --task 1da23066-b7d3-4566-b10e-2ae7218a901d --json
aristotle questions 2180d381-18d6-4ca8-a1d8-6053aa24aae7 --json
```

Viewing the project page needs the owner's Aristotle login.

## 2. Check the source hashes

```sh
sha256sum -c source/MANIFEST.sha256   # where a manifest is present
```

Source provenance: https://github.com/Solizardking/Dark-Protocol @ 975b1e1f69ef518da8d57913c15e76975e9867ef, dark-protocol/programs/dark-protocol/src/. The seven submitted .rs files and Cargo.toml are byte-identical to the files in this public repo at that commit (sha256 in source/MANIFEST.sha256). Not copied again here.

## 3. Local Lean check

Environment: Lean 4.34.0 (elan), Mathlib and iris-lean as in amount-to-field

Result (run 2026-12-07): PARTIAL: only the SepLogic vocabulary is in the download (byte-identical to the SepLogic files in amount-to-field, which compiled in that build). There is no Lean statement or proof of deposit binding in the download, so nothing about the verdict itself can be re-checked locally.

```sh
cd lean
lake build
```

## What a local check does and does not show

Compiling the public Lean files shows that the property statements are well-formed Lean. The proofs of the implementation are produced and held by Aristotle (Harmonic). A verdict in this bundle means "Aristotle returned this verdict under the stated assumptions", not "you have re-run the proof". The download contains only the public SepLogic vocabulary (Iris-based). The deposit-binding proof itself and its Lean statement are held by Aristotle and are NOT in the download, so they cannot be re-checked locally.
