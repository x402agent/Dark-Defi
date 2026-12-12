# How this fits Dark Protocol

[Solizardking/Dark-Protocol](https://github.com/Solizardking/Dark-Protocol/tree/fbb4173c6564f73e11efff9fcfafcb6f77ade4ed)
is a public fork of x402agent/Dark-Defi. Its newer Dark Protocol is a
shielded SOL deposit and withdrawal pool, not an adapter-based swap program.
The older signer-owned note pool is separate from that Groth16 path.

The two repositories' withdrawal circuit, Merkle circuit, and JS note
helper match byte-for-byte at Dark Protocol fbb4173c and Dark DeFi
95a85b7a. The canary reuses the deposit-bound Poseidon leaf, depth-20
Merkle path, and nullifier derivation. It does not reuse the withdrawal
verification key. The separate seven-signal swap circuit binds the exact
adapter intent and output commitment; the SBF canary recomputes that intent
and checks four SPL vault deltas.

The output commitment in this test does not become a spendable note in
the deployed SOL pool. Seeded classic SPL vaults at fixed local addresses
demonstrate settlement and rollback; they do not make existing SOL notes
redeemable for SPL assets. Any integration needs one explicit asset-aware
note pool design, canonical nullifier storage, reviewed verification keys
and circuit versions, and a separate release and migration plan. Dark
Protocol's published deposit-binding proof does not cover this swap or
its executable binary.
