# Asset-aware swap notes (research)

The earlier Agave V1 canary checks SPL transfers and rollback but its output
commitment is not spendable on-chain. This separate V2 circuit and host
replay prove a first test-asset swap, append its output to a Poseidon tree,
then prove a second swap spending that exact output at its new leaf index.
No existing SOL notes can be migrated or spent using this circuit.

The leaf hash binds the pool domain, both halves of the mint address, owner,
amount and blinding. The nullifier binds the pool domain, nullifier key and
leaf index; it is stable across retained roots. The host reconstructs the
proof's public signals and intent digest from fixed test market context.
A production program must do so itself and atomically check current roots,
mark the canonical nullifier, reconcile actual SPL balances and append the
output leaf. No localnet CU or packet-size result from V1 applies to V2.

Run `bash research/composition/asset-notes/check.sh` from repo root with the
pinned `research/privacy` dependencies installed. See [the run result](verdict.json).
The circuit/VK and root semantics are versioned separately from the existing
Dark Protocol withdrawal circuit. The setup is disposable and no runtime
adapter, custody, or upload is enabled.

The first executable integration is now a separate
[LiteSVM canary](../svm/#asset-aware-v2-two-swaps-on-one-ledger).
It chains the two proofs through real classic SPL transfers and native
Poseidon root updates on one seeded ledger. The offline model is retained
as the independent root reference.
