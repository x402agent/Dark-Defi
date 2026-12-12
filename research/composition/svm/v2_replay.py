"""Single-ledger, real SPL swap-to-swap replay with disposable proof keys."""
import hashlib
import json
from pathlib import Path
import struct
import sys

import solders
from solders.account import Account
from solders.clock import Clock
from solders.compute_budget import set_compute_unit_limit
from solders.instruction import AccountMeta, Instruction
from solders.keypair import Keypair
from solders.litesvm import LiteSVM
from solders.message import MessageV0
from solders.pubkey import Pubkey
from solders.transaction import VersionedTransaction
from solders.transaction_metadata import FailedTransactionMetadata, TransactionMetadata
from prepare_vk import g1, g2

FQ = 21888242871839275222246405745257275088696311157297823662689037894645226208583
elf = Path(sys.argv[1]).read_bytes()
fixture = json.loads(Path(sys.argv[2]).read_text())

def key(n):
    return Pubkey(bytes([n]) * 32)

def le(*words):
    return struct.pack("<" + "Q" * len(words), *words)

def be(word):
    return int(word).to_bytes(32, "big")

pool, adapter, state, market, va, vb, ma, mb = map(key, (3,9,2,8,10,11,12,13))
token = Pubkey.from_string("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA")
pool_auth, _ = Pubkey.find_program_address([b"fixture-vault"],pool)
market_auth, _ = Pubkey.find_program_address([b"fixture-vault"],adapter)
relayer = Keypair()
vm = LiteSVM().with_sigverify(True).with_blockhash_check(True)
vm.set_clock(Clock(90,0,0,0,0))
vm.add_program(pool,elf)
vm.add_program(adapter,elf)
assert isinstance(vm.airdrop(relayer.pubkey(),10_000_000),TransactionMetadata)

def vault(mint, auth, amount):
    d = bytearray(165)
    d[0:32], d[32:64], d[64:72], d[108] = bytes(key(mint)),bytes(auth),le(amount),1
    return Account(10_000_000,bytes(d),token)

v5 = Path(sys.argv[2]).name == "v5-proof.json"
v4 = v5 or Path(sys.argv[2]).name == "v4-proof.json"
v3 = v4 or Path(sys.argv[2]).name == "v3-proof.json"
depositor = Keypair.from_seed(bytes([102])*32) if v5 else Keypair()
funding_vault = key(14)
if v4:
    addresses=json.loads((Path(__file__).parent.parent/"asset-notes/v4-addresses.json").read_text())
    def seeded(n):
        return Pubkey(bytes.fromhex(addresses[str(n)]))
    market,va,vb,ma,mb,funding_vault=map(seeded,(8,10,11,12,13,14))
if v3:
    state = Pubkey.find_program_address([b"fixture-state-v3"],pool)[0]
    assert isinstance(vm.airdrop(depositor.pubkey(),10_000_000),TransactionMetadata)

first, second = fixture["orders"]
seed = be(first["signals"][0]) + le(1) + bytes.fromhex(fixture["deposit"]) + bytes(19*32+8*32)
for address, account in [
    (state,Account(10_000_000,seed,pool)), (market,Account(10_000_000,b"fixture",adapter)),
    (pool_auth,Account(10_000_000,b"",Pubkey.default())),
    (market_auth,Account(10_000_000,b"",Pubkey.default())),
    (va,vault(5,pool_auth,42)), (vb,vault(6,pool_auth,0)),
    (ma,vault(5,market_auth,1000)), (mb,vault(6,market_auth,2000)),
]:
    if not v4 and (not v3 or address!=state):
        vm.set_account(address, vault(5,pool_auth,0) if v3 and address==va else account)
if v3 and not v4:
    vm.set_account(funding_vault,vault(5,depositor.pubkey(),42))

def balances():
    return tuple(struct.unpack_from("<Q",vm.get_account(k).data,64)[0] for k in (va,vb,ma,mb))

def snapshot():
    return (vm.get_account(state).data, balances())

def send(order, reverse):
    s = order["signals"]
    proof = order["proof"]
    a = proof["pi_a"][:]
    a[1] = (-int(a[1])) % FQ
    payload = g1(a)+g2(proof["pi_b"])+g1(proof["pi_c"])+be(s[0])+be(s[1])+be(s[6])+le(int(s[4]),int(s[5]),fixture["lastSlot"])
    vault_order = (vb,va,mb,ma) if reverse else (va,vb,ma,mb)
    metas = [AccountMeta(state,False,True),AccountMeta(market,False,True),
             AccountMeta(adapter,False,False),AccountMeta(relayer.pubkey(),True,True),
             *(AccountMeta(k,False,True) for k in vault_order),
             *(AccountMeta(k,False,False) for k in (pool_auth,market_auth,token))]
    vm.expire_blockhash()
    msg = MessageV0.try_compile(relayer.pubkey(),[set_compute_unit_limit(1_400_000),
          Instruction(pool,payload,metas)],[],vm.latest_blockhash())
    tx = VersionedTransaction(msg,[relayer])
    assert len(tx.signatures)==1 and len(bytes(tx))<=1232
    return vm.send_transaction(tx),len(bytes(tx))

if __name__ == "__main__":
    if v4:
        raise SystemExit("v4 uses the transaction-bootstrap Agave replay; use v2_agave_replay.py")
    if v3:
        sysprog=Pubkey.default()
        def execute(ix,keypair):
            vm.expire_blockhash()
            m=MessageV0.try_compile(keypair.pubkey(),[set_compute_unit_limit(1_400_000),ix],[],vm.latest_blockhash())
            return vm.send_transaction(VersionedTransaction(m,[keypair]))
        assert vm.get_account(state) is None
        init = Instruction(pool,bytes([1]),[AccountMeta(depositor.pubkey(),True,True),
                 AccountMeta(state,False,True),AccountMeta(sysprog,False,False)])
        init_meta=execute(init,depositor)
        assert isinstance(init_meta,TransactionMetadata),init_meta
        assert vm.get_account(state).owner==pool and vm.get_account(state).data[32:40]==le(0)
        assert isinstance(execute(init,depositor),FailedTransactionMetadata)
        deposit_metas=[AccountMeta(state,False,True),AccountMeta(funding_vault,False,True),
                 AccountMeta(va,False,True),AccountMeta(depositor.pubkey(),True,True),AccountMeta(token,False,False)]
        def shield(n):
            return execute(Instruction(pool,bytes([2])+le(n)+bytes.fromhex(fixture["opening"]),deposit_metas),depositor)
        prev=snapshot()
        assert isinstance(shield(43),FailedTransactionMetadata)
        assert snapshot()==prev
        deposit_meta=shield(42)
        assert isinstance(deposit_meta,TransactionMetadata),deposit_meta
        assert struct.unpack_from("<Q",vm.get_account(funding_vault).data,64)[0]==0
        assert balances()==(42,0,1000,2000)
        assert vm.get_account(state).data[:40]==be(first["signals"][0])+le(1)
    before = snapshot()
    early, _ = send(second,True)
    assert isinstance(early,FailedTransactionMetadata) and "Custom(3)" in str(early.err()), early
    assert before == snapshot()
    one, size1 = send(first,False)
    assert isinstance(one,TransactionMetadata),one
    mid = snapshot()
    assert mid[0][:40] == be(second["signals"][0])+le(2)
    assert mid[0][680:712] == be(first["signals"][1])
    assert mid[1] == (0,80,1042,1920)
    two, size2 = send(second,True)
    assert isinstance(two,TransactionMetadata),two
    after = snapshot()
    assert after[0][:40] == bytes.fromhex(fixture["finalRoot"])+le(3)
    assert after[0][680:744] == be(first["signals"][1])+be(second["signals"][1])
    assert after[1] == (41,0,1001,2000)
    again, _ = send(second,True)
    assert isinstance(again,FailedTransactionMetadata) and "Custom(8)" in str(again.err()),again
    assert after == snapshot()
    print(json.dumps(dict(result="PASS", scope=("LiteSVM program-initialized pool and funded deposit" if v3 else "LiteSVM classic SPL, one seeded ledger; no reset"),
        bootstrap=(dict(initialize_cu=init_meta.compute_units_consumed(),deposit_cu=deposit_meta.compute_units_consumed()) if v3 else None),
        elf_sha256=hashlib.sha256(elf).hexdigest(), solders=solders.__version__,
        swaps=[dict(amounts="42 A → 80 B",bytes=size1,cu=one.compute_units_consumed()),
               dict(amounts="80 B → 41 A",bytes=size2,cu=two.compute_units_consumed())],
        unknown_output_root_rejected=True,replay_rejected=True,
        state_checks=["both appended roots match JS reference","both spend markers persist",
                      "all four token balances match"],finalBalances=after[1]),indent=2))
