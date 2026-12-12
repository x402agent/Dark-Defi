# Dark Protocol evidence snapshot

Source [Solizardking/Dark-Protocol at 2d5a5b0](https://github.com/Solizardking/Dark-Protocol/tree/2d5a5b03dc4439f6401439d9e27eba83fef55c26/proofs). This snapshot includes the upstream verdict index, [amount encoding](amount-to-field/) and [deposit binding](p4-deposit-binding/) bundles. Both claims depend on the assumptions in each bundle. Amount totality remains unresolved. The implementation proof terms are held by Aristotle. These results do not certify a deployed Solana binary, the owner-signed pool, or the new experiments.

The two hardware risk-gate projects in the index remain upstream. The demo bundle lacks sim/r2_window_cap_replay.log from its manifest. Treat that bundle as incomplete. See [reproduction instructions](../research/privacy/).
