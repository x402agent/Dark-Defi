#!/usr/bin/env bash
# Disposable ceremony only. Do not reuse proving keys for custody.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/../../.." && pwd)"
deps="$repo/research/privacy/node_modules"
[[ -x "$deps/.bin/circom2" && -x "$deps/.bin/snarkjs" ]]
if [[ $# == 0 ]]; then
  build="$(mktemp -d "${TMPDIR:-/tmp}/dark-asset-note.XXXXXXXX")"
  trap 'rm -rf -- "$build"' EXIT
elif [[ $# == 1 ]]; then
  build="$(realpath -m "$1")"
  mkdir -m 700 -- "$build"
else
  echo "usage: check.sh [new-private-build-directory]" >&2
  exit 2
fi
circuit=swap.circom
if [[ "${DARK_ASSET_V3:-0}" == 1 || "${DARK_ASSET_V4:-0}" == 1 || "${DARK_ASSET_V5:-0}" == 1 ]]; then circuit=swap-v3.circom; fi
cp "$here/$circuit" "$build/asset-swap.circom"
cp "$repo/dark-protocol/zk/scripts/darknote.js" "$build/darknote.cjs"
sed 's|../node_modules/circomlib/|circomlib/|g' "$repo/dark-protocol/zk/circuits/merkle.circom" > "$build/merkle.circom"
cp -rL "$deps/circomlib" "$build/circomlib"
ln -s "$deps" "$build/node_modules"
cd "$build"
"$deps/.bin/circom2" asset-swap.circom --wasm --r1cs
"$deps/.bin/snarkjs" powersoftau new bn128 14 initial.ptau
"$deps/.bin/snarkjs" powersoftau contribute initial.ptau contributed.ptau --name="Local test" -e="$(openssl rand -hex 32)"
"$deps/.bin/snarkjs" powersoftau prepare phase2 contributed.ptau phase2.ptau
"$deps/.bin/snarkjs" groth16 setup asset-swap.r1cs phase2.ptau initial.zkey
"$deps/.bin/snarkjs" zkey contribute initial.zkey asset-swap.zkey --name="Local test" -e="$(openssl rand -hex 32)"
"$deps/.bin/snarkjs" zkey export verificationkey asset-swap.zkey asset-swap.vkey.json
if [[ "${DARK_ASSET_V5:-0}" == 1 ]]; then
  cp "$here/unshield.circom" .
  "$deps/.bin/circom2" unshield.circom --wasm --r1cs
  "$deps/.bin/snarkjs" groth16 setup unshield.r1cs phase2.ptau unshield-initial.zkey
  "$deps/.bin/snarkjs" zkey contribute unshield-initial.zkey unshield.zkey --name="Local test" -e="$(openssl rand -hex 32)"
  "$deps/.bin/snarkjs" zkey export verificationkey unshield.zkey unshield.vkey.json
fi
node "$here/replay.cjs" "$build"
