# Proof-backed SPL settlement canary

This is a separate, deliberately non-deployable fixture crate, not an
instruction in either Dark Protocol program. It exercises classic SPL transfers with genesis-seeded disposable vaults.
It uses a seeded one-root state, one spend marker, one output commitment and
a fixed fee-free CPMM with synthetic test assets. The pool and adapter have
distinct program addresses and run through SBF and a real CPI. The sole
transaction signer is a disposable relayer. No external RPC is used; Agave runs on loopback only.

The SBF program reconstructs the seven public signals from the instruction
and pinned fixture context and verifies the real Groth16 proof via Solana
BN254 syscalls. The failed-fill case first writes the marker and all four SPL balances through token CPIs, then returns the post-CPI delta error. Both accounts must be
byte-identical afterward. A market reset changes only the test reserve
fixture; a fresh transaction with the same proof succeeds. Replay and an
altered expiry are rejected.

## Replay

1. Install the composition test dependencies as documented one level up and
   install solders==0.29.0 in a dedicated Python environment.
2. Use a fresh disposable build directory. Generate the WASM, R1CS, key and
   VK with the commands in ../check-local-swap.sh (preserve the directory for
   this replay rather than letting that script delete it). Run
   DARK_WRITE_TEST_FIXTURE=1 node research/composition/local-swap.test.cjs
   with the absolute build directory as its argument.
3. From repo root run:
   ```sh
   python research/composition/svm/prepare_vk.py "$BUILD/local-swap.vkey.json" "$BUILD/vk.rs"
   export DARK_TEST_VK_RS="$BUILD/vk.rs"
   cargo build-sbf --manifest-path research/composition/svm/Cargo.toml -- --locked
   python research/composition/svm/replay.py /path/to/dark_composition_svm_fixture.so "$BUILD/svm-proof.json"
   ```
   This run used platform-tools v1.48 Cargo/Rust 1.84 targeting
   sbpf-solana-solana directly with the bundled LLVM tools on PATH.

Never publish fixture setup material or use this verifier key for custody.
Each throwaway setup changes the ELF hash. Production still needs initialized asset-aware note and token vault accounts,
a canonical sharded nullifier store, and independently reviewed artifact and venue admission.

## Agave replay
Use the same ELF and fixture generated above. The second runner starts two
fresh loopback-only Agave validators sequentially, with the same proof and
two independently seeded market fixtures:
```sh
python research/composition/svm/agave_replay.py "$ELF" "$BUILD/svm-proof.json" \
  "$(command -v solana-test-validator)" "$BUILD/localnet-runs"
```
The first asserts failure after both token transfers and full account-byte
rollback. The second asserts a successful fill and the exact four resulting
token balances. Retry after a market reset, same-ledger replay rejection, and
intent tamper rejection are also covered by the LiteSVM run. The failed
transaction still pays its runtime fee. Never fund or deploy this fixture
outside the two local test environments.

## Asset-aware V2, two swaps on one ledger

The separate `asset-notes-v2` build uses the 12-signal asset-note circuit
and a different disposable key. It recomputes the intent and mint bindings,
checks the latest root, records the nullifier, makes real classic SPL
transfers, checks the four balances, and appends the output commitment with
native Poseidon. The second transaction spends that exact appended leaf,
without resetting the ledger. The replay also rejects the second proof
before its root exists and rejects replay with the duplicate-nullifier
error once the second spend has committed.

Generate disposable V2 artifacts using the commands in
`../asset-notes/check.sh` (retain the build directory). Run the asset-note
replay with `DARK_WRITE_TEST_FIXTURE=1` and the build directory as its
argument. Convert its V2 key with `prepare_vk.py`, set `DARK_TEST_VK_RS`,
and build the fixture with `cargo build-sbf --manifest-path
research/composition/svm/Cargo.toml --features asset-notes-v2 -- --locked`.
Then run `python research/composition/svm/v2_replay.py "$ELF" "$BUILD/v2-proof.json"`.

[Recorded LiteSVM result](v2-verdict.json): each transaction is 919 bytes,
with 219,482 and 219,532 CU on the tested runtime. This fixture accepts only
the current root, allows eight nullifiers, and seeds its first note and vaults
outside the program. It is not a reusable custody program. See the Agave V2
result below. Public adapters remain disabled.

### Agave V2 replay

Pass the V2 ELF and proof fixture from the preceding steps to
`python research/composition/svm/v2_agave_replay.py "$ELF" "$BUILD/v2-proof.json" "$(command -v solana-test-validator)" "$BUILD/v2-localnet-run"`.
It launches one isolated loopback validator, seeds the vaults and first
note at genesis, and submits four transactions in order. The first and
last submissions must fail with specific unknown-root and duplicate-nullifier
errors. Both successful transactions must match the reference roots and
exact SPL balances. See the [recorded Agave receipts](v2-agave-verdict.json).
These signatures are local-only. Account creation and shielding through
instructions, rather than genesis fixtures, remain untested here.

### V3: initialize → shield → swap → re-spend

The V3 build derives a dedicated state PDA, creates its state through
system-program instructions, initializes the empty Poseidon tree, and
accepts a signed SPL deposit. It derives the leaf from the actual credited
amount, mint, pool domain, and an opaque owner/blinding commitment. The
swap circuit opens and binds that leaf; V2 witnesses and keys are incompatible.
The test vault and market accounts still start as disposable genesis
fixtures; the pool state and its first note do not. No withdrawal, arbitrary
markets, token extensions, or deployment instructions are supplied.

Generate the V3 proof fixture using the asset-note test commands, selecting
`swap-v3.circom` as the source copied to `asset-swap.circom`. Set
`DARK_ASSET_V3=1 DARK_WRITE_TEST_FIXTURE=1` for the Node replay.
Convert its verification key and build with `--features asset-notes-v3`.
Pass `v3-proof.json` to either runner. The LiteSVM runner verifies repeat
initialization fails; both runners check the overdraw attempt leaves the
tree and vaults untouched. They then compare both new roots and all four
vault balances after two successful proof-backed swaps.

### V4: transaction-built test market on Agave

The V4 replay starts a fresh loopback validator with only test SOL
balances and program binaries injected at genesis. The test payer creates
two real classic SPL mints, five token accounts (two pool vaults, two
market vaults, and the depositor account), and an adapter-owned market
marker with System Program and SPL Token instructions. It issues test
inventory with MintTo and checks supply and balances before initialization,
shielding, and two proof-backed swaps. The Groth16 transcript binds the
new mint and market addresses. This is still a fixed, disposable CPMM
fixture, not the production Anchor pool or a Jupiter or Kamino adapter.

Use the V3 circuit and test ceremony commands, then run the Node replay
with `DARK_ASSET_V4=1 DARK_WRITE_TEST_FIXTURE=1`. Convert the resulting
verification key as for V3 and build with `--features asset-notes-v4`.
Run only on local Agave:
```sh
python research/composition/svm/v2_agave_replay.py "$ELF" "$BUILD/v4-proof.json" \
  "$(command -v solana-test-validator)" "$BUILD/v4-localnet-run"
```

See the [recorded V4 receipts](v4-agave-verdict.json). No production
accounts or keys are used. The test-only setup payer is publicly derived.

### V5: proof-bound full exit

V5 rehearses the V4 market and adds a full unshield of the second swap's
output note. The eight-public-input Groth16 verifier establishes membership
and binds the spent note's amount, mint, pool and nullifier. The program
recomputes a domain-separated digest over the actual SPL destination
account and its authority, source vault, mint, exact amount and expiry.
The exit shares the swap nullifier store, leaves the tree unchanged, and
checks the exact debit and credit after the classic SPL transfer.

Use the V4 runbook with `DARK_ASSET_V5=1`. The asset-note check script
builds the additional `unshield.circom` test circuit and VK. To build
the SBF fixture, retain the test artifacts before the disposable script
cleans up, convert both verification keys with `prepare_vk.py`, set
`DARK_TEST_VK_RS` and `DARK_UNSHIELD_TEST_VK_RS`, and select
`--features asset-notes-v5`. Run the same Agave runner with
`v5-proof.json`. See the [recorded V5 receipts](v5-agave-verdict.json).
This is a local, fixed-market canary: it does not establish production
privacy, support concurrent historical roots, or admit external adapters.

#### Repeatable local gate

The `Confidential round trip` workflow recomputes test proofs from source,
builds the fixture with pinned SBF tooling and runs the full lifecycle on a
fresh loopback Agave 2.3.13 ledger. It checks the exact ELF digest, receipt
order, transaction limits and rejection reasons before uploading only the
verdict. Scratch proofs, ceremony files and the local ledger are deleted.
The job never deploys a program to a public network. Making this job a
required GitHub branch check is a separate repository setting.

With locked Node dependencies installed under `research/privacy`, the
pinned Python dependencies available, and both official tool bundles
unpacked, run:

```sh
bash research/composition/svm/check-roundtrip.sh /path/to/platform-tools \
  /path/to/solana-test-validator /path/to/new-v5-verdict.json
```
