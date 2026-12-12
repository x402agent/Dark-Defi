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
    raise SystemExit("usage: agave_replay.py ELF PROOF VALIDATOR WORK_DIRECTORY")

# Runs in-process checks first, and shares their exact payload and fixtures.
import replay as f

elf, _, validator, work = (Path(s).resolve() for s in sys.argv[1:])
work.mkdir(exist_ok=False)
opener = build_opener(ProxyHandler({}))

def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]

def execute(label, market_y):
    run_dir = work / label
    run_dir.mkdir()
    fixture_path = run_dir / "accounts"
    fixture_path.mkdir()
    accounts = {
        f.relayer.pubkey(): f.Account(10_000_000, b'', f.system),
        f.state_key: f.Account(10_000_000, f.state, f.pool),
        f.market: f.Account(10_000_000, b'fixture', f.adapter),
        f.pa: f.Account(10_000_000, b'', f.system),
        f.ma: f.Account(10_000_000, b'', f.system),
        f.vin: f.token_account(5, f.pa, 100), f.vout: f.token_account(6, f.pa, 0),
        f.mx: f.token_account(5, f.ma, 1000), f.my: f.token_account(6, f.ma, market_y),
    }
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
                def read():
                    c = rpc("getMultipleAccounts", [str(k) for k in f.touched], {"encoding":"base64","commitment":"confirmed"})
                    return [base64.b64decode(a["data"][0]) for a in c["value"]]
                def send(data):
                    from solders.hash import Hash
                    bh = rpc("getLatestBlockhash", {"commitment":"confirmed"})["value"]["blockhash"]
                    msg = f.MessageV0.try_compile(f.relayer.pubkey(), [
                        f.set_compute_unit_limit(1_390_000 if label == "rollback" else 1_400_000), f.Instruction(f.pool, data, f.metas),
                    ], [], Hash.from_string(bh))
                    tx = f.VersionedTransaction(msg, [f.relayer])
                    sig = rpc("sendTransaction",base64.b64encode(bytes(tx)).decode(),{"encoding":"base64","skipPreflight":True,"preflightCommitment":"confirmed"})
                    for _ in range(60):
                        status=rpc("getTransaction", sig, {"maxSupportedTransactionVersion":0,"commitment":"confirmed"})
                        if status:
                            return status["meta"], len(bytes(tx))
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
                before=read()
                meta,size=send(f.payload)
                after=read()
                if label=="rollback":
                    assert meta["err"] == {"InstructionError":[1,{"Custom":6}]}, meta
                    assert all(any(marker in line for line in meta["logMessages"])
                               for marker in ("fixture Groth16 accepted","fixture SPL input transferred","fixture SPL output transferred"))
                    assert after==before
                else:
                    assert meta["err"] is None, meta
                    assert after[0] == f.settled
                    assert [struct.unpack_from("<Q",v,64)[0]
                            for v in after[2:]] == [58,80,1042,1920]
                return dict(agave=version,bytes=size,cu=meta.get("computeUnitsConsumed"),logs=meta["logMessages"])
            finally:
                child.terminate()
                child.wait(timeout=20)

rollback = execute("rollback", 1000)
print("Agave rollback PASS", flush=True)
settlement = execute("settlement", 2000)
print(json.dumps(dict(result="PASS", rollback=rollback, settlement=settlement), indent=2))
