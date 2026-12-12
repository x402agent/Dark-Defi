# From the Dark x402 article to the code

[Read the team's article](https://protocol.darkx402.com/dark-protocol/article) · [Proof explorer](https://protocol.darkx402.com/dark-protocol/proofs/)

The article describes the **2Gmpu** Groth16 program. Its circuit and verification results do not apply to the **E8zL** owner-signed pool or to the experimental eight-input note proof.

| Published milestone | Reproduction or evidence |
| --- | --- |
| Deposit amount bound to the note | The [program](../../dark-protocol/programs/dark-protocol/src/lib.rs) and [withdrawal circuit](../../dark-protocol/zk/circuits/withdraw.circom) use Poseidon(commitment, amount). Run `bash withdraw.sh` here to build the 13,162-constraint circuit and exercise membership at a nonzero index. |
| Devnet rehearsal | The [resumed run](../../dark-protocol/docs/W5-REHEARSAL.md#resumed-rehearsal--every-step-with-verdicts) records 7,000,001 lamports deposited and 6,500,000 withdrawn. The 500,001 remainder excludes the vault rent reserve. These historical results include a relayed withdrawal. |
| December 5 deposit-binding result | [P4 evidence](../../proofs/p4-deposit-binding/) covers release x86-64 Rust with callee contracts and assumed syscall behavior. Run `python check.py` to match sources and verifier bytes. The deployed SBF binary remains outside this result. |
| Additional encoding result | [Amount-to-field evidence](../../proofs/amount-to-field/) reports encoding proved under assumptions. Totality remains unresolved. |

The production ceremony, broader conservation and withdrawal proofs, and executable verification remain open. The [custody and AMM experiments](README.md) run separately and do not change the article's historical claims.
