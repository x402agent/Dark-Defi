"""Fail the release check if the local replay evidence is incomplete."""
import hashlib
import json
from pathlib import Path
import sys


def require(condition, label):
    if not condition:
        raise SystemExit(f"V5 release check failed: {label}")


def validate(r, elf_sha256):
    require(r["result"] == "PASS", "replay status")
    require(r["agave"]["solana-core"] == "2.3.13", "Agave version")
    require(r["elf_sha256"] == elf_sha256, "exact fixture ELF SHA-256")
    require(set(r["token_setup"]) == {
        "create_and_initialize_mints", "create_pool_vaults_and_depositor_account",
        "create_market_marker_and_vaults", "mint_test_inventory",
    }, "transaction-driven token setup")
    b = r["bootstrap"]
    require(b["overdrawRejected"] is True, "shield overdraw rejection")
    u = r["unshield"]
    ordered = [*r["token_setup"].values(), b["initialize"], b["deposit"],
               r["early"],r["first"],r["second"],r["replay"],
               u["changedRecipientRejected"],u["changedAmountRejected"],u["expiredRejected"],
               u["succeeded"],u["replayRejected"]]
    require(all(x["signature"] and 0 < x["bytes"] <= 1232 and 0 < x["cu"] <= 1_400_000
                for x in ordered), "receipts and transaction limits")
    require(len({x["signature"] for x in ordered}) == len(ordered), "distinct receipts")
    require(all(a["slot"] <= b["slot"] for a,b in zip(ordered,ordered[1:])), "receipt order")
    require(r["first"]["error"] is None and r["second"]["error"] is None and
            u["succeeded"]["err"] is None, "successful swaps and exit")
    neg = [(r["early"],"error",3),(r["replay"],"error",8),
           (u["changedRecipientRejected"],"err",5),(u["changedAmountRejected"],"err",5),
           (u["expiredRejected"],"err",2),(u["replayRejected"],"err",8)]
    for receipt, key, code in neg:
        require(receipt[key] == {"InstructionError":[1,{"Custom":code}]}, f"rejection code {code}")
    require(r["finalBalances"] == [41,0,1001,2000] and u["recipientAmount"] == 41 and
            u["finalVaultBalances"] == [0,0,1001,2000], "SPL conservation and settled exit")


if __name__ == "__main__":
    verdict, elf = map(Path,sys.argv[1:])
    validate(json.loads(verdict.read_text()),hashlib.sha256(elf.read_bytes()).hexdigest())
    print("PASS: exact ELF, two swaps, 41-token exit, and all rejection checks on loopback Agave")
