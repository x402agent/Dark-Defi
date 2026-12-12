#!/usr/bin/env bash
set -euo pipefail
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
cp -r ../../dark-protocol/zk/{circuits,scripts/darknote.js} "$out"
ln -s "$PWD/node_modules" "$out/node_modules"
cp witness.cjs "$out"
cp -r node_modules/circomlib "$out/circomlib"
sed -i 's|../node_modules/circomlib/|../circomlib/|g' "$out"/circuits/*.circom
(cd "$out" && node_modules/.bin/circom2 circuits/withdraw.circom --wasm --r1cs && node witness.cjs)
