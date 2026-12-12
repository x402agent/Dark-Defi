#!/usr/bin/env bash
# Test only. Never use these ephemeral parameters for settlement.
set -euo pipefail
export PATH="$PWD/node_modules/.bin:$PATH"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
circom2 spend.circom -l node_modules --O2 --r1cs --wasm -o "$out"
cd "$out"
snarkjs powersoftau new bn128 11 start.ptau
snarkjs powersoftau contribute start.ptau seed.ptau -e="$(openssl rand -hex 64)"
snarkjs powersoftau prepare phase2 seed.ptau final.ptau
snarkjs groth16 setup spend.r1cs final.ptau start.zkey
snarkjs zkey contribute start.zkey spend.zkey -e="$(openssl rand -hex 64)"
cd - >/dev/null
node proof.mjs "$out"
