"""Run the disposable SPL canary on a loopback-only Agave validator."""
import base64
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import time
from urllib.request import Request, build_opener, ProxyHandler

import struct

if len(sys.argv) != 5:
    raise SystemExit("usage: v2_agave_replay.py ELF PROOF VALIDATOR WORK_DIRECTORY")

# Reuse the same genesis state and fixture identities as the LiteSVM replay.
import v2_replay as f

elf, _, validator, work = (Path(s).resolve() for s in sys.argv[1:])
work.mkdir(exist_ok=False)
opener = build_opener(ProxyHandler({}))

# Deliberately public, local-only fixture. No production keys or identity.
setup_payer = f.Keypair.from_seed(bytes([101])*32) if f.v4 else None


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]

def execute():
    run_dir = work
    fixture_path = work / "accounts"
    fixture_path.mkdir()
    tracked = (f.state, f.market, f.va, f.vb, f.ma, f.mb)
    accounts = {k:f.vm.get_account(k) for k in (*tracked,f.pool_auth,f.market_auth)}
    if f.v4:
        accounts = {setup_payer.pubkey():f.Account(100_000_000,b"",f.Pubkey.default()),
                    f.depositor.pubkey():f.Account(10_000_000,b"",f.Pubkey.default())}
    elif f.v3:
        accounts.pop(f.state)
        accounts[f.funding_vault]=f.vm.get_account(f.funding_vault)
        accounts[f.depositor.pubkey()]=f.Account(10_000_000,b"",f.Pubkey.default())
    accounts[f.relayer.pubkey()] = f.Account(10_000_000, b'', f.Pubkey.default())
    for address, account in accounts.items():
        payload = dict(lamports=account.lamports, owner=str(account.owner), executable=False,
                       rentEpoch=0, data=[base64.b64encode(account.data).decode(), "base64"])
        (fixture_path / f"{address}.json").write_text(json.dumps(dict(pubkey=str(address),account=payload)))
    port = free_port()
    url = f"http://127.0.0.1:{port}"
    def rpc(method, *args):
        body = json.dumps(dict(jsonrpc="2.0", id=1, method=method, params=args)).encode()
        with opener.open(Request(url,data=body,headers={"Content-Type":"application/json"}),timeout=3) as r:
            obj=json.load(r)
        if "error" in obj:
            raise RuntimeError(obj["error"])
        return obj["result"]

    with (run_dir/"validator.log").open("wb") as log:
        env = dict(os.environ, TMPDIR=str(run_dir), RAYON_NUM_THREADS="2", RUST_LOG="warn")
        cmd = [str(validator), "--ledger", str(run_dir/"ledger"), "--bind-address", "127.0.0.1",
               "--rpc-port", str(port), "--faucet-port", str(free_port()), "--quiet",
               "--account-dir", str(fixture_path),
               "--bpf-program", str(f.pool), str(elf), "--bpf-program", str(f.adapter), str(elf)]
        with subprocess.Popen(cmd, cwd=run_dir, env=env, stdout=log, stderr=subprocess.STDOUT) as child:
            try:
                for _ in range(90):
                    try:
                        version=rpc("getVersion")
                        rpc("getLatestBlockhash", {"commitment":"confirmed"})
                        if rpc("getSlot", {"commitment":"confirmed"}) < 24:
                            raise RuntimeError("Waiting for a warm local bank")
                        break
                    except (OSError,RuntimeError):
                        if child.poll() is not None:
                            raise RuntimeError(f"Validator exited: {run_dir/'validator.log'}") from None
                        time.sleep(0.5)
                else:
                    raise RuntimeError("Validator never became ready")
                def read(keys=tracked):
                    c = rpc("getMultipleAccounts", [str(k) for k in keys], {"encoding":"base64","commitment":"confirmed"})
                    return [base64.b64decode(a["data"][0]) if a else None for a in c["value"]]
                def send(order, reverse, cap):
                    from solders.hash import Hash
                    s, proof = order["signals"], order["proof"]
                    a = proof["pi_a"][:]
                    a[1] = (-int(a[1])) % f.FQ
                    data = (f.g1(a) + f.g2(proof["pi_b"]) + f.g1(proof["pi_c"]) +
                            f.be(s[0]) + f.be(s[1]) + f.be(s[6]) +
                            f.le(int(s[4]), int(s[5]), f.fixture["lastSlot"]))
                    vaults=(f.vb,f.va,f.mb,f.ma) if reverse else (f.va,f.vb,f.ma,f.mb)
                    metas=[f.AccountMeta(f.state,False,True),f.AccountMeta(f.market,False,True),
                           f.AccountMeta(f.adapter,False,False),f.AccountMeta(f.relayer.pubkey(),True,True),
                           *(f.AccountMeta(k,False,True) for k in vaults),
                           *(f.AccountMeta(k,False,False) for k in (f.pool_auth,f.market_auth,f.token))]
                    return submit(f.Instruction(f.pool,data,metas),f.relayer,cap)

                def submit(ix, signer, cap):
                    from solders.hash import Hash
                    bh = rpc("getLatestBlockhash", {"commitment":"confirmed"})["value"]["blockhash"]
                    msg = f.MessageV0.try_compile(signer.pubkey(), [
                        f.set_compute_unit_limit(cap), *([ix] if isinstance(ix,f.Instruction) else ix),
                    ], [], Hash.from_string(bh))
                    tx = f.VersionedTransaction(msg, [signer])
                    assert len(tx.signatures)==1 and len(bytes(tx))<=1232
                    sig = rpc("sendTransaction",base64.b64encode(bytes(tx)).decode(),{"encoding":"base64","skipPreflight":True,"preflightCommitment":"confirmed"})
                    for _ in range(60):
                        status=rpc("getTransaction", sig, {"maxSupportedTransactionVersion":0,"commitment":"confirmed"})
                        if status:
                            return status["meta"], len(bytes(tx)), sig, status["slot"]
                        time.sleep(0.25)
                    raise RuntimeError("Local transaction did not confirm")
                # Wait until the confirmed local fork sees the seeded fee payer.
                for _ in range(60):
                    funded = rpc("getBalance", str(f.relayer.pubkey()), {"commitment":"confirmed"})["value"]
                    if funded >= 10_000_000:
                        break
                    time.sleep(0.25)
                else:
                    raise RuntimeError("Seeded local relayer is not funded")
                def check(order, rev, cap, error=None):
                    meta,size,sig,slot=send(order,rev,cap)
                    expected=None if error is None else {"InstructionError":[1,{"Custom":error}]}
                    assert meta["err"] == expected, meta
                    return dict(signature=sig,slot=slot,bytes=size,cu=meta["computeUnitsConsumed"],
                                error=meta["err"],logs=meta["logMessages"])
                def balances(snapshot):
                    return [struct.unpack_from("<Q",v,64)[0] for v in snapshot[2:]]
                setup_records = None
                if f.v4:
                    from solders.system_program import create_account_with_seed
                    authority = setup_payer.pubkey()
                    mint_a,mint_b=map(f.seeded,(5,6))
                    accounts_to_create=(*tracked,f.funding_vault,mint_a,mint_b)
                    assert all(x is None for x in read(accounts_to_create))
                    def create(n,length,owner):
                        seed=f"dark-fixture-{n}"
                        name=f.seeded(n)
                        assert name==f.Pubkey.create_with_seed(authority,seed,owner)
                        rent=rpc("getMinimumBalanceForRentExemption",length,{"commitment":"confirmed"})
                        return create_account_with_seed(dict(from_pubkey=authority,to_pubkey=name,
                            base=authority,seed=seed,lamports=rent,space=length,owner=owner))
                    def token_ix(tag,data,accounts):
                        return f.Instruction(f.token,bytes([tag])+data,accounts)
                    def ro(k,sign=False): return f.AccountMeta(k,sign,False)
                    def rw(k): return f.AccountMeta(k,False,True)
                    setup_records={}
                    def tx(label,ixs,cap):
                        m,n,sig,slot=submit(ixs,setup_payer,cap)
                        assert m["err"] is None,(label,m)
                        setup_records[label]=dict(signature=sig,slot=slot,bytes=n,cu=m["computeUnitsConsumed"])
                    tx("create_and_initialize_mints",
                        [ix for n in (5,6) for ix in (
                            create(n,82,f.token),
                            token_ix(20,bytes([0])+bytes(authority)+bytes([0]),[rw(f.seeded(n))]))],100_000)
                    tx("create_pool_vaults_and_depositor_account",
                        [ix for n,m,o in ((10,mint_a,f.pool_auth),(11,mint_b,f.pool_auth),
                                          (14,mint_a,f.depositor.pubkey())) for ix in (
                            create(n,165,f.token),token_ix(18,bytes(o),[rw(f.seeded(n)),ro(m)]))],110_000)
                    tx("create_market_marker_and_vaults",[create(8,7,f.adapter),
                        *[ix for n,m in ((12,mint_a),(13,mint_b)) for ix in (
                            create(n,165,f.token),token_ix(18,bytes(f.market_auth),[rw(f.seeded(n)),ro(m)]))]],120_000)
                    def mint_to(m,dst,n): return token_ix(7,f.le(n),[rw(m),rw(dst),ro(authority,True)])
                    tx("mint_test_inventory",[mint_to(mint_a,f.funding_vault,42),mint_to(mint_a,f.ma,1000),
                        mint_to(mint_b,f.mb,2000)],130_000)
                    assert balances(read())==[0,0,1000,2000]
                    mint_data=read((mint_a,mint_b))
                    assert [struct.unpack_from("<Q",d,36)[0] for d in mint_data]==[1042,2000]
                    assert struct.unpack_from("<Q",read((f.funding_vault,))[0],64)[0]==42
                    assert all(x is None for x in read((f.state,f.pool_auth,f.market_auth)))
                bootstrap = None
                if f.v3:
                    assert read()[0] is None
                    payer=f.depositor.pubkey()
                    init=f.Instruction(f.pool,bytes([1]),[f.AccountMeta(payer,True,True),
                       f.AccountMeta(f.state,False,True),f.AccountMeta(f.Pubkey.default(),False,False)])
                    m,n,signature,slot=submit(init,f.depositor,1_330_000)
                    assert m["err"] is None,m
                    assert read()[0][32:40]==f.le(0)
                    init_record=dict(signature=signature,slot=slot,bytes=n,cu=m["computeUnitsConsumed"])
                    def shield(amount,cap):
                        ix=f.Instruction(f.pool,bytes([2])+f.le(amount)+bytes.fromhex(f.fixture["opening"]),[
                            f.AccountMeta(f.state,False,True),f.AccountMeta(f.funding_vault,False,True),
                            f.AccountMeta(f.va,False,True),f.AccountMeta(payer,True,True),f.AccountMeta(f.token,False,False)])
                        return submit(ix,f.depositor,cap)
                    old=read((*tracked,f.funding_vault))
                    bad,_,_,_=shield(43,1_340_000)
                    assert bad["err"] is not None and read((*tracked,f.funding_vault))==old
                    m,n,signature,slot=shield(42,1_350_000)
                    assert m["err"] is None,m
                    initial=read((*tracked,f.funding_vault))
                    assert initial[0][:40]==f.be(f.first["signals"][0])+f.le(1)
                    assert balances(initial[:6])==[42,0,1000,2000]
                    assert struct.unpack_from("<Q",initial[6],64)[0]==0
                    bootstrap=dict(initialize=init_record,deposit=dict(signature=signature,slot=slot,
                        bytes=n,cu=m["computeUnitsConsumed"]),overdrawRejected=True)
                before=read()
                early=check(f.second,True,1_360_000,3)
                assert read()==before
                first=check(f.first,False,1_370_000)
                mid=read()
                assert mid[0][:40] == f.be(f.second["signals"][0])+f.le(2)
                assert mid[0][680:712] == f.be(f.first["signals"][1])
                assert balances(mid)==[0,80,1042,1920]
                second=check(f.second,True,1_380_000)
                after=read()
                assert after[0][:40] == bytes.fromhex(f.fixture["finalRoot"])+f.le(3)
                assert after[0][680:744] == f.be(f.first["signals"][1])+f.be(f.second["signals"][1])
                assert balances(after)==[41,0,1001,2000]
                replay=check(f.second,True,1_390_000,8)
                assert read()==after
                exit_evidence=None
                if f.v5:
                    assert struct.unpack_from("<Q",read((f.funding_vault,))[0],64)[0]==0
                    state_before=after[0]
                    def unshield(dest,amount,expiry,cap,expected=None):
                        order=f.fixture["unshield"]
                        proof=order["proof"]
                        a=proof["pi_a"][:]
                        a[1]=(-int(a[1]))%f.FQ
                        s=order["signals"]
                        data=(bytes([3])+f.g1(a)+f.g2(proof["pi_b"])+f.g1(proof["pi_c"])+
                              f.be(s[0])+f.be(s[1])+f.le(amount,expiry))
                        metas=[rw(f.state),rw(f.va),rw(dest),ro(f.pool_auth),ro(f.token)]
                        m,n,sig,slot=submit(f.Instruction(f.pool,data,metas),f.relayer,cap)
                        err=None if expected is None else {"InstructionError":[1,{"Custom":expected}]}
                        assert m["err"]==err,m
                        return dict(signature=sig,slot=slot,bytes=n,cu=m["computeUnitsConsumed"],err=m["err"])
                    track=(*tracked,f.funding_vault)
                    before_exit=read(track)
                    changed_recipient=unshield(f.ma,41,f.fixture["lastSlot"],1_360_001,5)
                    assert read(track)==before_exit
                    changed_amount=unshield(f.funding_vault,40,f.fixture["lastSlot"],1_360_002,5)
                    assert read(track)==before_exit
                    expired=unshield(f.funding_vault,41,0,1_360_003,2)
                    assert read(track)==before_exit
                    exit_record=unshield(f.funding_vault,41,f.fixture["lastSlot"],1_360_004)
                    after_exit=read(track)
                    nullifier=f.be(f.fixture["unshield"]["signals"][1])
                    assert after_exit[0]==state_before[:744]+nullifier+state_before[776:]
                    assert balances(after_exit[:6])==[0,0,1001,2000]
                    assert struct.unpack_from("<Q",after_exit[6],64)[0]==41
                    assert [struct.unpack_from("<Q",m,36)[0] for m in read((mint_a,mint_b))]==[1042,2000]
                    repeat_exit=unshield(f.funding_vault,41,f.fixture["lastSlot"],1_360_005,8)
                    assert read(track)==after_exit
                    exit_evidence=dict(succeeded=exit_record,changedRecipientRejected=changed_recipient,
                        changedAmountRejected=changed_amount,expiredRejected=expired,replayRejected=repeat_exit,
                        recipientAmount=41,finalVaultBalances=balances(after_exit[:6]))
                return dict(result="PASS",unshield=exit_evidence,scope=("Agave loopback, transaction-created test market and complete round trip" if f.v5 else
                    "Agave loopback, transaction-created mints, vaults, market and pool" if f.v4 else
                    "Agave loopback, program-initialized pool and deposit" if f.v3 else "Agave loopback, one seeded ledger; disposable SPL"),
                            token_setup=setup_records,
                            agave=version,genesis=rpc("getGenesisHash"),bootstrap=bootstrap,
                            elf_sha256=f.hashlib.sha256(f.elf).hexdigest(),
                            early=early,first=first,second=second,replay=replay,
                            finalBalances=balances(after),finalRoot=after[0][:32].hex())
            finally:
                child.terminate()
                child.wait(timeout=20)


print(json.dumps(execute(),indent=2))
