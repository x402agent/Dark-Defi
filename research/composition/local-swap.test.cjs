const fs = require('node:fs')
const assert = require('node:assert/strict')
const { join } = require('node:path')
const { createRequire } = require('node:module')
const deps = createRequire(require.resolve('../privacy/package.json'))
const { groth16 } = deps('snarkjs')

async function main() {
  const { applySwap, publicSignals, quote } = await import('./local-swap.mjs')
  const build = process.argv[2]
  const note = require(join(build, 'darknote.cjs'))
  await note.initPoseidon()
  const id = n => Buffer.alloc(32, n).toString('hex')
  const config = Object.freeze({
    cluster: id(1), pool: id(2), program: id(3), market: id(8),
    inputMint: id(5), outputMint: id(6), accounts: Object.freeze([
      ...[[2,true],[8,true],[9,false],[10,true],[11,true],[12,true],[13,true]]
        .map(([n,writable]) => Object.freeze({key:id(n),writable})),
      ...[
        '2b97879f18ec37a8e40d81ccbfa3991c0d9f69d7c69e5afca44d51f83d3f5673',
        '46e571b6f539410a903d4df708ba0dc2f28f41aa4a3d56ea2ca59f8cb392b7d9',
        '06ddf6e1d765a193d9cbe146ceeb79ac1cb485ed5f5b37913a8cf5857eff00a9',
      ].map(key => Object.freeze({key,writable:false})),
    ]),
  })
  const sk = 11n, blinding = 17n, outputBlinding = 19n, amountIn = 42n
  const outputOwner = note.deriveOwnerId(29n)
  const initialReserves = { reserveIn: 1_000n, reserveOut: 2_000n }
  const amountOut = quote(initialReserves.reserveIn, initialReserves.reserveOut, amountIn)
  assert.equal(amountOut, 80n)
  const tree = new note.PoseidonTree()
  tree.insert(123n, 1n)
  const leafIndex = tree.insert(note.noteCommitment(note.deriveOwnerId(sk), amountIn, blinding), amountIn)
  const root = tree.root(), nf = note.nullifier(note.deriveNullifierKey(sk), BigInt(leafIndex))
  const outputNote = note.noteCommitment(outputOwner, amountOut, outputBlinding)
  const order = { root, nf, amountIn, amountOut, outputNote, lastSlot: 100000n }
  const values = publicSignals(config, order)
  const [,, intentHi, intentLo] = values
  const witness = {
    root, nf, intentHi, intentLo, amountIn, amountOut, outputNote, sk, blinding,
    leafIndex, pathElements: tree.path(leafIndex).pathElements, outputOwner, outputBlinding,
  }
  const { proof, publicSignals: actual } = await groth16.fullProve(witness, join(build,'local-swap_js/local-swap.wasm'), join(build,'local-swap.zkey'))
  assert.deepEqual(actual, values.map(String))
  if (process.env.DARK_WRITE_TEST_FIXTURE === "1") {
    fs.writeFileSync(join(build, "svm-proof.json"), JSON.stringify({proof, signals: actual, lastSlot: String(order.lastSlot)}))
  }
  const vk = JSON.parse(fs.readFileSync(join(build,'local-swap.vkey.json')))
  const verify = (signals, p) => groth16.verify(vk, signals.map(String), p)

  assert.equal(await verify(values, proof), true)
  console.log('PASS Groth16 proof verified against all seven canonical public signals')
  for (const [field, index] of [['root',0], ['nullifier',1], ['intent high',2], ['intent low',3],
    ['amount in',4], ['amount out',5], ['output commitment',6]]) {
    const changed = values.slice()
    changed[index] += 1n
    assert.equal(await verify(changed, proof), false, field)
  }
  console.log('PASS all seven changed public signals rejected')
  const wc = await require(join(build,'local-swap_js/witness_calculator.js'))(
    fs.readFileSync(join(build,'local-swap_js/local-swap.wasm')))
  for (const field of ['sk','blinding','leafIndex','outputOwner','outputBlinding']) {
    await assert.rejects(wc.calculateWitness({...witness,[field]:BigInt(witness[field])+1n}, true))
  }
  console.log('PASS five incorrect note openings rejected by circuit')

  const state = { config, ...initialReserves, slot: 90n, roots: new Set([root]),
    spent: new Set(), outputNotes: new Set(), vaultIn: 100n, vaultOut: 0n }
  const unavailable = {...state, reserveOut: 1_000n}
  const before = structuredClone(unavailable)
  // A genuine proof reaches venue math, then the exact-fill check fails.
  await assert.rejects(applySwap(unavailable, order, proof, verify), /exact output unavailable/)
  assert.deepEqual(unavailable, before)
  assert.equal(unavailable.spent.has(nf), false)
  const altered = {...state, config: {...config, market: id(9)}}
  await assert.rejects(applySwap(altered, order, proof, verify), /proof rejected/)
  const settled = await applySwap(state, order, proof, verify)
  assert.deepEqual([settled.reserveIn, settled.reserveOut, settled.vaultIn, settled.vaultOut], [1042n,1920n,58n,80n])
  assert(settled.spent.has(nf))
  assert(settled.outputNotes.has(outputNote))
  await assert.rejects(applySwap(settled, order, proof, verify), /already spent/)
  console.log('PASS reference exact fill, rollback then retry, market substitution rejection and replay rejection')
}
main().then(() => process.exit(0), e => { console.error(e); process.exit(1) })
