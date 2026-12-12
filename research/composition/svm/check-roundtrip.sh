#!/usr/bin/env bash
# Research only: fresh loopback ledger, disposable test tokens and proof keys.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
platform="$(realpath "${1:?usage: check-roundtrip.sh PLATFORM_TOOLS VALIDATOR OUTPUT_JSON}")"
validator="$(realpath "${2:?validator executable required}")"
output="$(realpath -m "${3:?output JSON required}")"
unset PYTHONOPTIMIZE
export PYTHONDONTWRITEBYTECODE=1
test -x "$platform/rust/bin/cargo"
test -x "$validator"
test ! -e "$output"
mkdir -p "$(dirname "$output")"
work="$(mktemp -d "${TMPDIR:-/tmp}/dark-roundtrip.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
export DARK_ASSET_V5=1 DARK_WRITE_TEST_FIXTURE=1
export PATH="$platform/llvm/bin:$platform/rust/bin:$PATH"
export RUSTC="$platform/rust/bin/rustc"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$work/target}"
# Keep circuit outputs in private scratch and never publish proof keys.
bash "$here/../asset-notes/check.sh" "$work/proofs"
export DARK_TEST_VK_RS="$work/swap-vk.rs"
export DARK_UNSHIELD_TEST_VK_RS="$work/unshield-vk.rs"
python3 "$here/prepare_vk.py" "$work/proofs/asset-swap.vkey.json" "$DARK_TEST_VK_RS"
python3 "$here/prepare_vk.py" "$work/proofs/unshield.vkey.json" "$DARK_UNSHIELD_TEST_VK_RS"
"$platform/rust/bin/cargo" build --manifest-path "$here/Cargo.toml" --locked --release \
  --target sbpf-solana-solana --features asset-notes-v5
elf="$CARGO_TARGET_DIR/sbpf-solana-solana/release/dark_composition_svm_fixture.so"
if ! python3 "$here/v2_agave_replay.py" "$elf" "$work/proofs/v5-proof.json" "$validator" "$work/localnet" > "$work/verdict.json"; then
  if [[ -f "$work/localnet/validator.log" ]]; then tail -n 80 "$work/localnet/validator.log" >&2; fi
  exit 1
fi
python3 "$here/check-roundtrip-verdict.py" "$work/verdict.json" "$elf"
cp -- "$work/verdict.json" "$output"
