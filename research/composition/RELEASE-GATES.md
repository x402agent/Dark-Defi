# Dark DeFi: Composable Confidential DeFi on Solana

**Research target; no confidential adapter is enabled.** Shield once, then use
shielded notes as funding for registered Solana DeFi actions. The relayer pays
and signs the execution transaction; the user's wallet is not the spend
authority in that transaction. For a supported synchronous action, proof
verification, nullification, CPI settlement, vault-delta checks and output-note
creation succeed or revert together. Initial shielding and eventual unshielding
are separate transactions. Asynchronous venues need separate request and claim
transactions and cannot inherit the one-transaction claim.

| Surface | Dark DeFi evidence |
| --- | --- |
| ZK withdrawal | Existing separate Anchor pool path; circuit witness replay and SBF build. Not a composed swap. |
| Exact-fill swap | Real Groth16 proof with seven public inputs and disposable keys; off-chain reference settlement plus proof-backed SBF classic SPL CPI settlement and rollback with a fixed test market; see [runtime evidence](svm/). No external venue or public deployment. |
| Sharded nullifier set | Required for composition; existing withdrawal uses a per-nullifier PDA, not a deployed shard set. |
| Viewing keys | Separate note disclosure from spend authority; verify receiver and auditor scope for the composition path before calling it supported. |
| Jupiter and Kamino | Candidate adapters; not live through our shielded pool. Start with bounded Jupiter routes and Kamino deposit/redeem, not borrow/repay. |
| LP and perps | Roadmap; need position ownership, valuation, custody and release rules. |

## Localnet release gate

- Pin the Circom 2 circuit, Groth16 verification key and signal layout. Keep the
  existing withdrawal verifier separate. Anchor must derive the public inputs
  from the actual instruction and accounts, then verify with the BN254
  syscalls via pinned groth16-solana. Disposable setup material never enables custody.
- Bind pool/version, market, programs, ordered accounts and privileges, mints,
  nullifier, expiry, exact quantities or reviewed limits, fees, and commitments.
  Derive the canonical pool-scoped shard; it must reject a duplicate even if
  the proof uses another retained root. Never forward arbitrary CPIs or allow
  the relayer to withdraw from vaults. New adapters need their own review and
  runtime tests. A new ceremony is unnecessary only if the existing circuit
  already enforces all semantics the new action needs.
- Rehearse one disposable classic-SPL CPMM market first. Run successful exact
  fill, then bad proof, expired intent, replay, mismatched accounts, CPI error,
  and post-CPI delta mismatch. Read back the same vaults, notes and nullifier
  state after the failures; only a successful swap may consume the nullifier.
  Retry the same still-valid proof after a failed execution.
- Record the exact commit, ELF/VK and fixture hashes, validator version and
  feature set, transaction bytes, locked accounts, instruction count, call
  depth, signatures, and measured CU. Count nested token and verifier calls.
  A failed-fill test must reach the intended failure rather than fail preflight
  for an unrelated reason. Require independent review before holding funds.

## Transaction sizing and benchmark attribution

The included offline sizing fixture uses one synthetic signature, one adapter
instruction plus a compute-budget instruction, and placeholder data. On
web3.js 1.99.0, 16 inline adapter accounts fit at 1,229 bytes; 24 inline
accounts are rejected by serialization; the same 24-account shape with
16 lookup entries serializes to 1,031 bytes. Run
`node research/composition/wire-budget.cjs` after installing the SDK's pinned
dependencies. These are fixture measurements, not execution or CPI evidence.
An ALT saves wire space, not account-lock slots. Enforce the actual target
runtime's limits rather than treating its table capacity as a transaction limit.
A 1.4 KB inline instruction cannot fit in a 1,232-byte v0 transaction; an ALT
cannot compress instruction payloads. Compact the actual payload or keep
one-transaction execution disabled for that path.

The [b402 reference project](https://github.com/mmchougule/b402-solana) reports
233,495 CU for shield, 223,413 for unshield, 313,725 for a mock-adapter
composition probe, and roughly 660,000 for its Jupiter example. These are
external reference numbers, not Dark DeFi measurements or release claims.
See the [Solana transaction](https://solana.com/developers/docs/core/transactions)
and [CPI](https://solana.com/developers/docs/core/cpi) limits.

## Privacy boundary

The deposit and unshield transactions can expose their signer, amounts and
timing. Public venue instructions, positions, fees, timing, low pool activity,
and relayer logs can still link activity. Do not claim anonymity, MEV protection
or invisibility to indexers. The narrower target is that an execution proof
does not identify which eligible input note was spent and the user's wallet
does not have to sign the execution transaction. Verify that on the actual
transaction and avoid exposing spend material to the relayer.
