# Confidential composition: research prototype

This directory contains a deterministic signing/proof transcript candidate
and offline tests. It does not generate a proof, enable an adapter, construct
transactions, or deploy anything. The existing spend circuit is not a
composability proof: it uses a public amount, pool and recipient and does not
prove membership in a pool Merkle tree.

## First vertical slice

Local validator, disposable classic SPL assets, one fixed CPMM market,
one input note, one fresh output note and a separately bound refund commitment.
Start with the Lean CPMM reserve model as a reference; a Solana execution
adapter needs separate runtime evidence. Begin with a fixed exact input/output
witness and enforce observed vault deltas exactly. Dynamic fills need a design
that binds the new note's amount to the actual CPI output, not just to a minimum.
Do not append a precommitted output note for an amount different from what the
vault actually received.

1. A Circom 2 circuit proves membership of the input note in an accepted root,
   spend authority, correct domain-separated Poseidon nullifier, asset/value
   balance, and binding to the exact adapter intent and resulting commitments.
2. An Anchor pool recomputes the intent from the real accounts and instruction
   data, checks the pinned verification key and canonical public inputs, and
   verifies a Groth16 proof using the Solana BN254 syscalls via a reviewed,
   pinned groth16-solana integration. Verification keys, encoder and circuit
   versions must match. Recompute the transcript from chain and pool context;
   never accept a user-supplied cluster label as authoritative.
3. The pool checks the note's nullifier in its canonical writable shard.
   Derive one shard deterministically per nullifier and pool; a caller cannot
   choose an alternate shard. Mark once in the same atomic transition. Keep
   root retention, tree capacity and nullifier capacity explicit. A stale root
   cannot override the current spent set.
4. The vault PDA authorizes only the registered, bounded CPI. Validate exact
   account roles, owners, program IDs and signer/writable privileges; the
   transcript alone does not validate these. If the CPI fails or observed token
   deltas differ, the transaction fails and rolls back the nullifier, balances,
   and commitments. Reconcile fees and change; do not leave residual approvals.
5. A separate receiving/viewing key encrypts note metadata and cannot derive a
   spending key. Keep note recovery and disclosure scoped. The fee payer may
   be a relayer; the user's wallet need not sign the execution transaction.
   Deposits, route, venue-side public amounts, timing, and relayer metadata can
   still link activity. Do not claim anonymity or fully hidden trading.

## Admission order

- Lean CPMM and Raydium CP-Swap are separate targets. Initial scope is exact
  input, a pinned pool, and classic SPL; token extensions need separate tests.
- [Raydium AMM/OpenBook](https://github.com/Solizardking/raydium-amm/tree/9c54069c6bd86d52cd6622705b98c274ee33ba4a)
  is another ABI. Treat each instruction variant independently; pin the market,
  OpenBook program and applicable order/book/settlement accounts. Never reuse
  the CPMM account map or assume its reserve proof covers this path.
- Pump bonding curve and PumpSwap are distinct. Start from public instruction
  interfaces, with independent settlement and Token-2022 boundary checks. No
  reconstructed source or private fixtures are imported here.
- Jupiter requires a closed route/program allowlist, not a generic arbitrary
  instruction forwarder. Kamino and perps require a separately modeled
  position owner, collateral and liquidation lifecycle; a swap transcript
  cannot authorize them. No adapter in this repo is admitted.

## Transcript and gates

Run `node --test research/composition/intent.test.mjs` from the repo root.
The binary transcript binds venue, revision, program, market, ordered accounts
and writable flags, both mints, nullifier, output/refund note commitments,
price and relayer fee limits, and expiry. The SHA-256 digest is a host reference
only. A future circuit/Anchor integration must specify exact byte layout,
digest-to-field encoding (for example two range-checked 128-bit limbs),
verify all instructions and roles from the same canonical inputs, and pass
cross-language golden vectors. Do not hash only the digest supplied by a caller.

Before calling the first slice live: pin circuit and ceremony artifacts; prove
value/asset conservation and nullifier/intent binding; replay invalid proof,
duplicate nullifier, substituted account, output mismatch, and CPI rollback
cases on a disposable validator; measure transaction bytes and compute on the
exact build. Single-transaction composition is a target, not a measured
result. Keep execution disabled if limits or independent review fail.

### Exact-fill proof and rollback reference

This test-only slice adds a separate swap circuit, reusing the V1 deposit
leaf, Merkle path and nullifier formats but not the withdrawal verification
key. Public signals in order: root, nullifier, two big-endian u128 limbs of
the SHA-256 intent digest, exact input/output amounts, output commitment.
The host reconstructs the intent from a fixed market configuration. Circom
constrains membership and note openings; it does not compute venue quotes,
validate CPI accounts, or check token balances. Those are runtime obligations.

Install the pinned dependencies in `research/privacy` with
`npm ci --workspaces=false --ignore-scripts`, then run
`bash research/composition/check-local-swap.sh` from the repository root.
This uses disposable Groth16 setup material and synthetic witnesses; never
reuse those keys for custody. It verifies a real proof and checks an exact-fill
reference state transition including rollback, retry, market substitution and
nullifier replay. No Solana validator or CPI runs yet; the rollback assertion
is about the reference model, not deployed bytecode. Adapters stay disabled.

See [the isolated SBF canary](svm/) for separate runtime evidence of mock CPI rollback.
