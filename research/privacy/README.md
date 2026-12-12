# Private computation experiments

These tests use synthetic data. Keep real assets and signing keys out of this lab.

Run from this directory with Node 24, OpenSSL and Python 3.12 on Linux.

```sh
npm ci --ignore-scripts
npm test
bash setup.sh
python -m venv .venv
.venv/bin/pip install torch==2.5.1 --index-url https://download.pytorch.org/whl/cpu
.venv/bin/pip install setuptools==75.8.0 concrete-python==2.11.0
.venv/bin/python amm.py
```

## Boundaries

- Groth16 on BN254 proves knowledge of a secret and salt opening a Poseidon commitment for a nonzero u64 amount. Public signals in order are commitment, nullifier, authorization digest, amount, two pool limbs and two recipient limbs. Split addresses into consecutive 16-byte little-endian integers. The test generates and discards its setup. Production needs a reviewed ceremony and pinned verifier, versioned deposits, canonical field decoding, membership checks, unique commitments and atomic nullifier consumption. Existing v1 notes cannot use this proof.
- The proposed Anchor instruction registers two compressed Jubjub coefficients per immutable epoch. Derive the PDA from ASCII custody-v2 and the little-endian u64 epoch. Check program ownership and PDA before readEpoch. The authority selects coefficients and clients validate points. Reject stale epochs using an independently pinned epoch. No private shares go into accounts. The fixture dealer knows the whole key. Distributed generation, verifiable partial decryptions, authenticated requests and rotation policy remain open. Never expose partial as a public decryption service.
- The curve code uses the prime subgroup of Jubjub over the BLS12-381 scalar field. This is separate from the BN254 circuit. There is no production Sapling conversion or constant-time guarantee for this JavaScript implementation.
- Concrete evaluates a lookup table for 0–15 encrypted input lots with public reserves and fee fixed at compilation. The output is encrypted. Recompile when the snapshot changes. There is no confidential reserve update, slippage authorization or settlement, and no proof connecting a quote to a note.

## Canonical withdrawal checks

Run `python check.py` and `bash withdraw.sh` here after npm ci. The first checks two evidence bundles, eight source files and the Rust verifier against the JSON key. The second compiles the separate four-input Withdraw(20) circuit and checks a witness with a nonzero leaf index plus five rejected changes. No withdrawal proving key is included. A witness check does not establish a production ceremony or deployed verifier identity.

The four-input withdrawal program uses a Poseidon hash of big-endian recipient halves. Never reuse the eight-input experimental proof, address encoding or setup with it. The proposed registry is in the owner-signed pool only. Regenerate its Anchor IDL before using custody instructions. The owner and ciphertext-authority fields change the old note layout. Use a fresh local deployment until an account migration is reviewed.
