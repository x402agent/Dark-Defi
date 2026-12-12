const assert = require('node:assert/strict')
const { readFileSync, writeFileSync } = require('node:fs')
const { resolve, join } = require('node:path')
const { createRequire } = require('node:module')
const deps = createRequire(require.resolve('../../privacy/package.json'))
const { groth16 } = deps('snarkjs')

const id = n => Buffer.alloc(32, n).toString('hex')
const limbs = x => [BigInt('0x' + x.slice(0,32)), BigInt('0x' + x.slice(32))]
const fieldHex = x => x.toString(16).padStart(64,'0')

async function main() {
  const { intentDigest } = await import('../intent.mjs')
  const dir = resolve(process.argv[2])
  const d = require(join(dir, 'darknote.cjs'))
  await d.initPoseidon()
  const owner = d.deriveOwnerId
  const v5 = process.env.DARK_ASSET_V5 === '1'
  const v4 = v5 || process.env.DARK_ASSET_V4 === '1'
  const v3 = v4 || process.env.DARK_ASSET_V3 === '1'
  const addresses = v4 ? require('./v4-addresses.json') : {}
  const address = n => addresses[n] || id(n)
  const pool = v3 ? '6df8d2f1924d88e5b3b66e72d11a2feb66e34af8845cdfabbc48820773452e0f' : id(2)
  const opening = (key,blind) => d.H([1004n,owner(key),blind])
  const note = (domain, mint, key, amount, blind) => v3
    ? d.H([1001n,domain,...limbs(mint),amount,opening(key,blind)])
    : d.H([1001n,domain,...limbs(mint),owner(key),amount,blind])
  const nullifier = (domain,key,index) => d.H([1002n,domain,d.deriveNullifierKey(key),index])
  const tree = new d.PoseidonTree()
  const domain = d.H([1003n, ...limbs(id(1)), ...limbs(pool)])
  const mints = [address(5),address(6)]
  const settings = {pool, cluster:id(1), program:id(3), market:address(8),
    adapter:'lean-cpmm', revision:Buffer.from(v4?'asset-note-v4':v3?'asset-note-v3':'asset-note-v2').toString('hex').padEnd(64,'0'),
    baseAccounts:[[2,true],[8,true],[9,false]], tailAccounts:[
      '2b97879f18ec37a8e40d81ccbfa3991c0d9f69d7c69e5afca44d51f83d3f5673',
      '46e571b6f539410a903d4df708ba0dc2f28f41aa4a3d56ea2ca59f8cb392b7d9',
      '06ddf6e1d765a193d9cbe146ceeb79ac1cb485ed5f5b37913a8cf5857eff00a9',
    ]}
  const validRoots = new Set()
  const spent = new Set()
  const wasm = join(dir,'asset-swap_js/asset-swap.wasm')
  const zkey = join(dir,'asset-swap.zkey')
  const vk = JSON.parse(readFileSync(join(dir,'asset-swap.vkey.json')))
  const calc = await require(join(dir,'asset-swap_js/witness_calculator.js'))(readFileSync(wasm))
  const amounts = [42n,80n,41n]
  const keys = [11n,29n,31n]
  const blinds = [17n,19n,23n]
  const stores = new Map([[mints[0],42n],[mints[1],0n]])
  let reserves = [1000n,2000n]
  const depositIndex = tree.insertLeaf(note(domain,mints[0],keys[0],amounts[0],blinds[0]))
  validRoots.add(tree.root())
  const makeInputs = (i, index) => {
    const inputMint = mints[i], outputMint = mints[1-i]
    const [inMintHi,inMintLo] = limbs(inputMint), [outMintHi,outMintLo] = limbs(outputMint)
    const nf = nullifier(domain,keys[i],index)
    const outputNote = note(domain,outputMint,keys[i+1],amounts[i+1],blinds[i+1])
    const {baseAccounts,tailAccounts,...header} = settings
    const accounts = [...baseAccounts,...(i===0?[10,11,12,13]:[11,10,13,12]).map(n=>[n,true])]
      .map(([n,writable])=>({key:n===2?pool:address(n),writable}))
      .concat(tailAccounts.map(key=>({key,writable:false})))
    const [intentHi,intentLo] = limbs(intentDigest({...header,accounts,inputMint,outputMint,
      nullifier:fieldHex(nf),outputCommitment:fieldHex(outputNote),refundCommitment:id(0),
      maxInput:amounts[i],minOutput:amounts[i+1],maxRelayerFee:0n,lastSlot:100000n}))
    return {root:tree.root(),nf,intentHi,intentLo,amountIn:amounts[i],amountOut:amounts[i+1],
      outputNote,poolDomain:domain,inMintHi,inMintLo,outMintHi,outMintLo,sk:keys[i],
      blinding:blinds[i],leafIndex:index,pathElements:tree.path(index).pathElements,
      outputOwner:owner(keys[i+1]),outputBlinding:blinds[i+1]}
  }
  const names = ['root','nf','intentHi','intentLo','amountIn','amountOut','outputNote',
    'poolDomain','inMintHi','inMintLo','outMintHi','outMintLo']
  function expected(witness) { return names.map(n => String(witness[n])) }
  async function prove(witness) {
    const {proof,publicSignals} = await groth16.fullProve(witness,wasm,zkey)
    assert.deepEqual(publicSignals,expected(witness))
    return proof
  }
  async function settle(i, witness, proof) {
    assert(validRoots.has(witness.root),'unrecognized root')
    assert(!spent.has(witness.nf),'already spent')
    assert.equal(witness.poolDomain,domain)
    const reconstructed = makeInputs(i,witness.leafIndex)
    for (const name of names.filter(n=>n!=='root')) assert.equal(witness[name],reconstructed[name],name)
    assert(await groth16.verify(vk,expected(witness),proof),'invalid proof')
    const input = mints[i], output = mints[1-i]
    const x = reserves[i], y = reserves[1-i]
    assert.equal(y*witness.amountIn/(x+witness.amountIn),witness.amountOut,'wrong fill')
    assert(stores.get(input)>=witness.amountIn,'underfunded vault')
    spent.add(witness.nf)
    stores.set(input,stores.get(input)-witness.amountIn)
    stores.set(output,stores.get(output)+witness.amountOut)
    reserves[i] += witness.amountIn
    reserves[1-i] -= witness.amountOut
    const created = tree.insertLeaf(witness.outputNote)
    validRoots.add(tree.root())
    return created
  }
  const first = makeInputs(0,depositIndex)
  const proof1 = await prove(first)
  const created = await settle(0,first,proof1)
  assert.equal(created,1)
  assert.deepEqual([...stores.values()],[0n,80n])
  const second = makeInputs(1,created)
  assert.equal(second.root,tree.root())
  assert.equal(tree.node(0,created),first.outputNote)
  for (const key of ['root','poolDomain','inMintLo','outMintLo','amountIn','outputNote','blinding','nf']) {
    await assert.rejects(calc.calculateWitness({...second,[key]:BigInt(second[key])+1n},true),key)
  }
  const proof2 = await prove(second)
  for (const key of ['intentHi','poolDomain','inMintLo','outMintLo']) {
    assert.equal(await groth16.verify(vk,expected({...second,[key]:second[key]+1n}),proof2),false,key)
  }
  await settle(1,second,proof2)
  await assert.rejects(settle(1,second,proof2),/already spent/)
  assert.deepEqual([...stores.values()],[41n,0n])
  assert.deepEqual(reserves,[1001n,2000n])
  let unshield
  if (v5) {
    const { createHash } = require('node:crypto')
    const hash = createHash('sha256')
    hash.update('DARK-DEFI/UNSHIELD/v1\0')
    for (const key of [id(1),id(3),pool,address(10),address(14),
      '34b4d9043156cb6dcf0beb0a2949b7559c940d2bcb6dbe8c53a9b30278e3a746',
      mints[0],settings.tailAccounts[2]]) hash.update(Buffer.from(key,'hex'))
    const payload = Buffer.alloc(16)
    payload.writeBigUInt64LE(41n)
    payload.writeBigUInt64LE(100000n,8)
    const [intentHi,intentLo] = limbs(hash.update(payload).digest('hex'))
    const [mintHi,mintLo] = limbs(mints[0])
    const input = {root:tree.root(),nf:nullifier(domain,keys[2],2),amount:41n,poolDomain:domain,
      mintHi,mintLo,intentHi,intentLo,sk:keys[2],blinding:blinds[2],leafIndex:2,
      pathElements:tree.path(2).pathElements}
    assert.equal(tree.node(0,2),second.outputNote)
    const result = await groth16.fullProve(input,join(dir,'unshield_js/unshield.wasm'),join(dir,'unshield.zkey'))
    assert.deepEqual(result.publicSignals,['root','nf','amount','poolDomain','mintHi','mintLo','intentHi','intentLo'].map(n=>String(input[n])))
    const key = JSON.parse(readFileSync(join(dir,'unshield.vkey.json')))
    assert(await groth16.verify(key,result.publicSignals,result.proof))
    unshield = {proof:result.proof,signals:result.publicSignals}
  }
  if (process.env.DARK_WRITE_TEST_FIXTURE === '1') {
    writeFileSync(join(dir,v5?'v5-proof.json':v4?'v4-proof.json':v3?'v3-proof.json':'v2-proof.json'),JSON.stringify({
      opening:fieldHex(opening(keys[0],blinds[0])),
      deposit:fieldHex(note(domain,mints[0],keys[0],amounts[0],blinds[0])),
      orders:[{proof:proof1,signals:expected(first)},{proof:proof2,signals:expected(second)}],
      finalRoot:fieldHex(tree.root()),lastSlot:100000,unshield,
    }))
  }
  console.log(JSON.stringify({ result:'PASS', scope:'Groth16 + off-chain state transition', signals:12,
    swaps:['42 A → 80 B', '80 B → 41 A'], wrongWitnessCases:8, tamperedPublicSignalCases:4,
    replayRejected:true },null,2))
}
main().then(() => process.exit(0), e => {console.error(e);process.exit(1)})
