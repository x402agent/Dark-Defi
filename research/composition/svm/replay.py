"""No RPC: replay synthetic proof-backed settlement on an in-process SVM."""
import hashlib
import json
from pathlib import Path
import struct
import sys

import solders
from solders.account import Account
from solders.compute_budget import set_compute_unit_limit
from solders.clock import Clock
from solders.instruction import AccountMeta, Instruction
from solders.keypair import Keypair
from solders.litesvm import LiteSVM
from solders.message import MessageV0
from solders.pubkey import Pubkey
from solders.transaction import VersionedTransaction
from solders.transaction_metadata import FailedTransactionMetadata, TransactionMetadata
from prepare_vk import g1, g2

FQ = 21888242871839275222246405745257275088696311157297823662689037894645226208583
ELF = Path(sys.argv[1]).read_bytes()
fixture = json.loads(Path(sys.argv[2]).read_text())
root, nf, hi, lo, amount_in, amount_out, output_note = [int(x) for x in fixture["signals"]]
last_slot = int(fixture["lastSlot"])
assert (amount_in, amount_out) == (42, 80)


def key(n):
    return Pubkey(bytes([n]) * 32)


def le(*words):
    return struct.pack("<" + "Q" * len(words), *words)


def be(word):
    return word.to_bytes(32, "big")


pool, adapter, state_key, market, vin, vout, mx, my = map(key, (3, 9, 2, 8, 10, 11, 12, 13))
token = Pubkey.from_string("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA")
pa, _ = Pubkey.find_program_address([b"fixture-vault"], pool)
ma, _ = Pubkey.find_program_address([b"fixture-vault"], adapter)
system = Pubkey.default()

def token_account(mint, authority, amount):
    data = bytearray(165)
    data[:32] = bytes(key(mint))
    data[32:64] = bytes(authority)
    data[64:72] = le(amount)
    data[108] = 1
    return Account(10_000_000, bytes(data), token)

relayer = Keypair()
svm = LiteSVM().with_sigverify(True).with_blockhash_check(True)
svm.set_clock(Clock(90, 0, 0, 0, 0))
svm.add_program(pool, ELF)
svm.add_program(adapter, ELF)
assert not isinstance(svm.airdrop(relayer.pubkey(), 10_000_000), FailedTransactionMetadata)
state = be(root) + bytes(65) + le(100, 0)
for address, account in [
    (state_key, Account(10_000_000, state, pool)),
    (market, Account(10_000_000, b'fixture', adapter)),
    (pa, Account(10_000_000, b'', system)), (ma, Account(10_000_000, b'', system)),
    (vin, token_account(5, pa, 100)), (vout, token_account(6, pa, 0)),
    (mx, token_account(5, ma, 1000)), (my, token_account(6, ma, 1000)),
]:
    svm.set_account(address, account)

touched = (state_key, market, vin, vout, mx, my)
def snapshot():
    return tuple(svm.get_account(k).data for k in touched)

def balances():
    return tuple(struct.unpack_from('<Q', svm.get_account(k).data, 64)[0] for k in (vin,vout,mx,my))

bad_fill = snapshot()

proof = fixture["proof"]
a = list(proof["pi_a"])
a[1] = (-int(a[1])) % FQ
encoded_proof = g1(a) + g2(proof["pi_b"]) + g1(proof["pi_c"])
payload = encoded_proof + be(root) + be(nf) + be(output_note) + le(amount_in, amount_out, last_slot)
metas = [AccountMeta(state_key, False, True), AccountMeta(market, False, True),
         AccountMeta(adapter, False, False), AccountMeta(relayer.pubkey(), True, True),
         *[AccountMeta(k, False, True) for k in (vin,vout,mx,my)],
         *[AccountMeta(k, False, False) for k in (pa,ma,token)]]


def run(data):
    svm.expire_blockhash()
    msg = MessageV0.try_compile(relayer.pubkey(), [
        set_compute_unit_limit(1_400_000), Instruction(pool, data, metas),
    ], [], svm.latest_blockhash())
    tx = VersionedTransaction(msg, [relayer])
    assert len(tx.signatures) == 1 and len(bytes(tx)) <= 1232
    return svm.send_transaction(tx), len(bytes(tx))


bad, size = run(payload)
assert isinstance(bad, FailedTransactionMetadata), bad
assert "Custom(6)" in str(bad.err()), bad
bad_log = "\n".join(bad.meta().logs())
for marker in ("fixture Groth16 accepted", "fixture SPL input transferred", "fixture SPL output transferred", "fixture rejected post-CPI deltas"):
    assert marker in bad_log, bad
assert snapshot() == bad_fill

# Fixture reset models an independently moved market. The exact signed proof
# payload is reused; the new tx gets a fresh blockhash.
svm.set_account(my, token_account(6, ma, 2000))
ok, _ = run(payload)
assert isinstance(ok, TransactionMetadata), ok
settled = be(root) + b'\x01' + be(nf) + be(output_note) + le(58, 80)
assert svm.get_account(state_key).data == settled
assert balances() == (58, 80, 1042, 1920)

replay, _ = run(payload)
assert isinstance(replay, FailedTransactionMetadata) and "Custom(3)" in str(replay.err()), replay
assert svm.get_account(state_key).data == settled
assert balances() == (58, 80, 1042, 1920)

# A proof tied to the original intent cannot authorize a different expiry.
svm.set_account(state_key, Account(10_000_000, state, pool))
bad_intent, _ = run(payload[:-8] + le(last_slot + 1))
assert isinstance(bad_intent, FailedTransactionMetadata) and "Custom(5)" in str(bad_intent.err()), bad_intent
assert svm.get_account(state_key).data == state
assert balances() == (58, 80, 1042, 1920)
print(json.dumps({"result": "PASS", "scope": "SBF fixture; classic SPL CPIs and disposable balances, no validator RPC",
                  "solders": solders.__version__, "elf_sha256": hashlib.sha256(ELF).hexdigest(),
                  "packet_bytes": size, "signatures": 1, "settle_cu": ok.compute_units_consumed(),
                  "rollback_cu": bad.meta().compute_units_consumed(),
                  "checks": ["proof accepted", "post-CPI abort rolls back spend marker and all four token balances",
                             "same proof succeeds after market reset", "no replay", "modified intent rejected"]},
                 indent=2))
