const assert = require('node:assert/strict')
const { createRequire } = require('node:module')
const sdk = createRequire(require.resolve('../../packages/sdk/package.json'))
const { AddressLookupTableAccount, ComputeBudgetProgram, Keypair, PublicKey,
  TransactionInstruction, TransactionMessage, VersionedTransaction } = sdk('@solana/web3.js')

// Offline serialized-size fixture. Dummy accounts and bytes are not an ABI,
// registered ALT, valid proof, or sendable Solana instruction.
const key = n => new PublicKey(Buffer.alloc(32, n))
const payer = Keypair.fromSeed(Buffer.alloc(32, 99))
const wireCap = 1232

function measure(count, lookup) {
  const metas = Array.from({ length: count }, (_, i) => ({
    pubkey: key(i + 10), isSigner: false, isWritable: i < 8,
  }))
  const table = new AddressLookupTableAccount({
    key: key(80),
    state: { deactivationSlot: (1n << 64n) - 1n, lastExtendedSlot: 0,
      lastExtendedSlotStartIndex: 0, addresses: metas.slice(0, 16).map(x => x.pubkey) },
  })
  const adapter = new TransactionInstruction({
    programId: key(2),
    keys: [{ pubkey: payer.publicKey, isSigner: true, isWritable: true }, ...metas],
    // Placeholder: tag + proof + max 7 × 32-byte fields in the fixture.
    data: Buffer.alloc(8 + 256 + 7 * 32),
  })
  const msg = new TransactionMessage({
    payerKey: payer.publicKey, recentBlockhash: key(3).toBase58(),
    instructions: [ComputeBudgetProgram.setComputeUnitLimit({ units: 900000 }), adapter],
  }).compileToV0Message(lookup ? [table] : [])
  const tx = new VersionedTransaction(msg)
  tx.sign([payer])
  assert.equal(tx.signatures.length, 1)
  const lookedUp = msg.addressTableLookups.reduce((n, t) => n + t.writableIndexes.length + t.readonlyIndexes.length, 0)
  assert.equal(lookedUp, lookup ? 16 : 0)
  return tx.serialize().length
}

const compact = measure(16, false)
assert.throws(() => measure(24, false), { name: "RangeError", message: "encoding overruns Uint8Array" })
const compressed = measure(24, true)
assert(compact <= wireCap && compressed <= wireCap)
console.log(JSON.stringify({ fixtureOnly: true, wireCap, inline16: compact,
  inline24: "serializer rejected", alt24With16Lookups: compressed, signatures: 1 }))
