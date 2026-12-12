import assert from 'node:assert/strict'
import test from 'node:test'
import { adapterEnabled, encodeIntent, intentDigest } from './intent.mjs'

const hex = n => n.toString(16).padStart(64, '0')
const base = () => ({
  cluster: hex(1), pool: hex(2), adapter: 'lean-cpmm', revision: hex(3),
  program: hex(4), market: hex(5), inputMint: hex(6), outputMint: hex(7),
  nullifier: hex(8), outputCommitment: hex(9), refundCommitment: hex(10),
  maxInput: 100n, minOutput: 90n, maxRelayerFee: 2n, lastSlot: 999n,
  accounts: [{key: hex(11), writable: true}, {key: hex(12), writable: false}]
})

test('encoding is stable regardless of JS object key insertion order', () => {
  const a = base()
  const b = Object.fromEntries(Object.entries(a).reverse())
  assert.deepEqual(encodeIntent(a), encodeIntent(b))
  assert.match(intentDigest(a), /^[0-9a-f]{64}$/)
})

for (const [key, value] of [
  ...Object.keys(base()).filter(k => /^[0-9a-f]{64}$/.test(base()[k])).map(k => [k, hex(42)]),
  ['adapter', 'raydium-amm-v4'], ['maxInput', 101n], ['minOutput', 91n],
  ['maxRelayerFee', 3n], ['lastSlot', 1000n],
  ['accounts', base().accounts.reverse()],
  ['accounts', [{key: hex(11), writable: false}, base().accounts[1]]]
]) {
  test(`binding changes when ${key} changes`, () => {
    assert.notEqual(intentDigest(base()), intentDigest({...base(), [key]: value}))
  })
}

test('rejects extra fields, duplicate accounts, invalid amounts and same-asset challenges', () => {
  for (const overrides of [
    { signer: hex(44) }, { minOutput: 0n }, { outputMint: base().inputMint },
    { maxInput: 2n**64n }, { lastSlot: 100 }, { program: 'F'.repeat(64) },
    { refundCommitment: base().outputCommitment },
    { accounts: [base().accounts[0], base().accounts[0]] },
    { accounts: [{...base().accounts[0], signer: true}] },
    { accounts: Array(1) }
  ]) assert.throws(() => encodeIntent({...base(), ...overrides}), TypeError)
})

test('all execution stays disabled', () => {
  for (const target of ['lean-cpmm', 'raydium-cpmm', 'raydium-amm-v4', 'pumpswap',
    'pump-bonding-curve', 'jupiter', 'kamino', 'perps', 'unregistered']) {
    assert.equal(adapterEnabled(target), false)
  }
})
