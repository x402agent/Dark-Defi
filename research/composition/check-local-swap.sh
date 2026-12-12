#!/usr/bin/env bash
# Generates disposable local keys. This is not a production trusted setup.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
deps="$repo/research/privacy/node_modules"
[[ -x "$deps/.bin/circom2" && -x "$deps/.bin/snarkjs" ]] || {
  echo 'Install pinned research/privacy dependencies with npm ci --workspaces=false --ignore-scripts first.' >&2
  exit 1
}
build="$(mktemp -d "${TMPDIR:-/tmp}/dark-swap.XXXXXXXX")"
trap 'rm -rf -- "$build"' EXIT
cp "$repo/research/composition/local-swap.circom" "$build"
cp "$repo/dark-protocol/zk/scripts/darknote.js" "$build/darknote.cjs"
sed 's|../node_modules/circomlib/|circomlib/|g' "$repo/dark-protocol/zk/circuits/merkle.circom" > "$build/merkle.circom"
cp -rL "$deps/circomlib" "$build/circomlib"
ln -s "$deps" "$build/node_modules"
cd "$build"
"$deps/.bin/circom2" local-swap.circom --wasm --r1cs
"$deps/.bin/snarkjs" powersoftau new bn128 14 initial.ptau
"$deps/.bin/snarkjs" powersoftau contribute initial.ptau contributed.ptau --name="Local test" -e="$(openssl rand -hex 32)"
"$deps/.bin/snarkjs" powersoftau prepare phase2 contributed.ptau phase2.ptau
"$deps/.bin/snarkjs" groth16 setup local-swap.r1cs phase2.ptau initial.zkey
"$deps/.bin/snarkjs" zkey contribute initial.zkey local-swap.zkey --name="Local test" -e="$(openssl rand -hex 32)"
"$deps/.bin/snarkjs" zkey export verificationkey local-swap.zkey local-swap.vkey.json
node "$repo/research/composition/local-swap.test.cjs" "$build"
