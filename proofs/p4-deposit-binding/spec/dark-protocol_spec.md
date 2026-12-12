# Dark Protocol: verification specification for Aristotle (single-property run)

This file states ONE property (at the end, under "The property for this
run") that we ask Aristotle to verify about the Rust crate in this
directory, plus the shared model, invariant and contracts it rests on.
Please verify the code exactly as submitted. Do not work on any other
property in this run.

## The program

`dark_protocol` is a Solana program (Anchor 0.32.1, program id
`2GmpuVGfFVfhiqUWrrhkkWBk3i8TpbTuqyiZNXETA5kL`, built for
`target_os = "solana"`): a Groth16-verified shielded SOL pool over BN254
with circomlib Poseidon hashing. It holds user SOL in a vault PDA and pays
out only against a zero-knowledge proof verified on-chain.

Files:

- `src/lib.rs`: handlers `initialize`, `deposit`, `withdraw`, `transfer`
  (a fail-closed stub); account structs `Initialize`, `Deposit`,
  `Withdraw`, `TransferAccounts`; state `Pool`, `NullifierMarker`; events
  `ProtocolInitialized`, `NoteDeposited`, `NoteWithdrawn`.
- `src/merkle.rs`: `Frontier<const DEPTH: usize>` (`TREE_DEPTH = 20`,
  `MAX_LEAVES = 1 << 20`), private `combine`, `RootHistory<const SIZE:
  usize>` (`ROOT_HISTORY_SIZE = 32`), `zero_chain`, `empty_root`.
- `src/zero_chain.rs`: `zero_chain_20()`, the constant table z[0..=20].
- `src/poseidon.rs`: `poseidon2`, `recipient_field`, `amount_to_field`,
  `is_canonical_field_element`, `negate_proof_a`.
- `src/vk.rs`: verifying-key constants (`VERIFYING_KEY`,
  `NR_PUBLIC_INPUTS = 4`, `VK_IS_PLACEHOLDER = false`).
- `src/errors.rs`: `DarkError` (`ZeroAmount`, `ZeroCommitment`,
  `NonCanonicalFieldElement`, `TreeFull`, `UnknownRoot`,
  `InsufficientPoolBalance`, `ProofVerificationFailed`,
  `ArithmeticOverflow`, `PoseidonError`, `TransferNotEnabled`).
- `src/poseidon_params.rs`: parameter-provenance record only. Nothing
  reachable from any handler calls it; no property is about it.
- Code under `#[cfg(test)]` is host test code and is not part of any
  property.

`Pool` fields: `authority: Pubkey`, `current_root: [u8; 32]`,
`root_history: [[u8; 32]; 32]`, `history_next: u8`, `history_len: u8`,
`frontier: [[u8; 32]; 20]`, `next_leaf_index: u64`,
`total_deposited: u64`, `total_withdrawn: u64`,
`vk_is_placeholder: bool`, `bump: u8`, `vault_bump: u8`.

## Model: per-handler statements, not traces

Every property is stated per handler invocation. Where a property speaks
about "any sequence of instructions", it means: `initialize` establishes
the statement, and each handler that returns `Ok` from a state satisfying
it re-establishes it. Please prove these one-step lemmas; the trace
version follows by induction on the instruction sequence and does not
need a separate proof over traces. A handler that returns `Err` leaves
every account unchanged (runtime contract R1 below), so error paths never
need a state-preservation argument.

All statements are partial correctness: they describe what holds if and
when a handler returns. Termination, compute-unit use, SBF stack-frame
size and liveness are out of scope for every property.

## Pool invariant INV

`INV(pool)` is the conjunction of:

- I1: `history_next < 32` and `1 <= history_len <= 32`;
- I2: if `history_len < 32` then `history_next = history_len`;
- I3: `next_leaf_index <= MAX_LEAVES`;
- I4: `total_withdrawn <= total_deposited`.

"A pool reachable from `initialize`" means a `Pool` satisfying INV. Every
property may assume INV on entry to a handler. The property `P2 ledger`
also asks for INV to be proved preserved (it is the lemma the others rest
on); other runs may take it as a hypothesis, and their results then carry
INV as a stated assumption.

## Preconditions (apply to every property)

- A1 (Anchor validation). Verification starts at the handler body.
  Accounts have passed Anchor's derive-generated validation for the
  handler's context struct: `pool` is the PDA with seeds `[b"pool"]`;
  `vault` is the PDA with seeds `[b"vault", pool.key()]`; signer and
  mutability flags are as declared; in `withdraw`, `nullifier_marker`
  was created by Anchor's `init` with seeds `[b"nf", nf]` and payer
  `fee_payer` in this same instruction (if that account already
  existed, creation failed and the transaction aborted before the
  handler ran). Anchor's generated code itself is not verified.
- A2 (encodings). Field elements are 32-byte big-endian; "canonical"
  means strictly less than the BN254 scalar modulus r.
- A3 (vault). The vault is a zero-data system-owned PDA. Lamports leave
  it only through a system-program transfer signed with its seeds, which
  only this program can produce.

## Runtime and system-program contracts (assumed, not verified)

- R1. Any error anywhere in an instruction aborts the whole transaction
  and rolls back every account change, including account creation.
- R2. `system_program::transfer(ctx, a)` either moves exactly `a`
  lamports from `ctx.from` to `ctx.to` and returns `Ok`, or returns an
  error (then R1 applies). CPI-called programs are not verified; this is
  their stated contract.
- R3. `Clock::get()` returns `Ok` with some slot or an error.

## Cryptographic contracts (assumed, not verified)

- C1 (Poseidon). `poseidon2(a, b)` calls the `sol_poseidon` syscall via
  `solana-poseidon::hashv` (Bn254 x^5, big-endian), which is not
  modelled. Treat it as a deterministic total function on canonical
  inputs: for canonical `a`, `b` it returns `Ok(h)` with `h` canonical,
  the same `h` for the same inputs; it returns `Err` (mapped to
  `DarkError::PoseidonError`) only if an input is non-canonical.
- C1-CR (collision resistance). Used only where a property names it, as
  an explicit hypothesis: `poseidon2(a, b) = poseidon2(a', b')` implies
  `(a, b) = (a', b')`. Never prove it; carry it as an assumption.
- C2 (Groth16). `Groth16Verifier::new(..)` (groth16-solana 0.2.0)
  returns `Err` only on length mismatches (proof A 64 B, B 128 B, C 64 B,
  `public_inputs.len() + 1 = vk.vk_ic.len()`); all are satisfied
  statically here. `verify()` runs the alt_bn128 pairing syscalls, which
  are not modelled; treat it as an oracle: it returns `Ok(())` only if
  every public input is canonical and the proof (A already negated by
  `negate_proof_a`) is a valid Groth16 proof for the public inputs
  `[root, nf, recipient, amount]`, in that order, under
  `vk::VERIFYING_KEY`; otherwise `Err`. Groth16 soundness, the withdraw
  circuit, and the trusted setup are out of scope.
- ZC (zero table). `zero_chain_20()` satisfies `z[0] = [0u8; 32]` and
  `z[i+1] = poseidon2(z[i], z[i])` for `0 <= i < 20`. This is a fact
  about concrete constants that the crate's host tests pin; take it as a
  stated assumption. Only properties that name ZC use it.

## External library calls (scope: supplied code only)

The supplied crate also calls library functions whose bodies are not part
of this verification. They are stated contracts, and results that depend
on them carry them as assumptions in the boundary:

- L1 (`ark-ff` 0.4.2 / `ark-bn254` 0.4.0). In `negate_proof_a`:
  `Fq::from_be_bytes_mod_order` is total; `-y` is field negation;
  `into_bigint().to_bytes_be()` returns exactly 32 bytes. In
  `zero_chain_20`: `BigInteger256::new(limbs).to_bytes_be()` returns
  exactly 32 bytes. None of these panic.
- L2 (`groth16-solana` 0.2.0 `is_less_than_bn254_field_size_be`).
  Returns true iff the 32-byte big-endian value is strictly less than
  the BN254 scalar modulus r. Does not panic.
- L3 (`anchor-lang` 0.32.1). `system_program::transfer` is the R2 CPI;
  `Clock::get` is R3; `error!` / `err!` / `require!` construct and
  return the named `DarkError` without other effects; `emit!` logs an
  event and changes no account; `Pubkey::key()` / `to_bytes()` are
  total. `Account<'_, T>` field reads and writes behave as plain struct
  field access on the deserialized value.

Do not verify the bodies of these libraries in this run.

## Claim ceiling (applies to every result)

A proved result means "formally verified under the assumptions above"
(A1-A3, R1-R3, C1, C2, the library section, and INV where taken as a
hypothesis), under Harmonic's compiler semantics for this source. It is
not a claim about the deployed sBPF binary (built with the Solana
platform-tools rustc 1.95 / Anza fork), about Anchor's generated
validation code, the system program, the `sol_poseidon` and alt_bn128
syscalls, Groth16 soundness, the withdraw circuit, the trusted setup,
confidentiality, compute units, stack size, or termination. If a
property cannot be proved under exactly these contracts, report it as
refuted or unresolved naming the dependency; do not assume a stronger
contract.

## The property for this run

### P4 `dark_protocol.deposit.binding`: the inserted leaf commits to the lamports actually pulled (audit finding NEW-1)

Queue position 1. Pilot id `p3-deposit-binding` (pilot "Property 3").
Uses: A1, A2, R1, R2, C1, library section. C1-CR only in (f), as a named
hypothesis. Does not need INV beyond I3 on entry.

In `dark_protocol::deposit(ctx, amount, cm)`:

(a) Check order. Before any write to `pool` and before the transfer CPI,
    the handler returns `Err(ZeroAmount)` if `amount = 0`; else
    `Err(ZeroCommitment)` if `cm = [0u8; 32]`; else
    `Err(NonCanonicalFieldElement)` if `!is_canonical_field_element(&cm)`;
    then computes `leaf`; then returns `Err(TreeFull)` if
    `pool.next_leaf_index >= MAX_LEAVES`. These are the first four
    possible error returns, in this order.
(b) The leaf. On every path that reaches the transfer CPI,
    `leaf = poseidon2(&cm, &amount_to_field(amount))`, computed from the
    instruction arguments before the CPI. Under C1 this call cannot
    return `Err` once (a) has passed (`cm` is canonical and
    `amount_to_field(amount)` is canonical by (e)).
(c) Same amount. The `u64` passed to `anchor_lang::system_program::transfer`
    (from `depositor` to `vault`) and the `u64` passed to
    `amount_to_field` are the same value: the parameter `amount`, never
    reassigned. The CPI is issued exactly once.
(d) Insert. `Frontier::insert` is called exactly once, with exactly
    `leaf`, on a frontier whose `next_leaf_index` equals
    `pool.next_leaf_index` on entry; on `Ok` return, the emitted
    `NoteDeposited` has `cm = cm`, `leaf = leaf`,
    `leaf_index = pool.next_leaf_index` on entry, and `new_root` equal to
    the value `insert` returned, which is also the new
    `pool.current_root`.
(e) Encoding lemma (pure code, no assumption). `amount_to_field` is
    injective: `amount_to_field(a) = amount_to_field(b)` implies `a = b`;
    its bytes 0..24 are zero, so its value is `< 2^64 < r` (canonical).
(f) NEW-1 corollary, conditional on C1-CR stated as a hypothesis: if two
    successful deposits `(amount1, cm1)` and `(amount2, cm2)` insert equal
    leaves, then `cm1 = cm2` and `amount1 = amount2`. Hence the leaf a
    deposit inserts determines the lamports that deposit pulled.

Claim ceiling for P4: the binding is proved inside the program. That a
withdraw proof can open a leaf only at `value == amount` is a property of
the withdraw circuit (ZK track), not verified here; NEW-1 end to end needs
both. The lamport movement itself rests on R2 (CPI not verified).

Hints from the 2026-11-18 pilot (ran out of credits on this property with
no verdict): (a)-(e) are local to one handler body and need no hash
reasoning beyond C1's error clause; please close them before (f).
