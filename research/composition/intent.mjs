import { createHash } from 'node:crypto';

// Research transcript only. This digest is not a proof and does not authorize a CPI.
const DOMAIN = Buffer.from('DARK-DEFI/ADAPTER-INTENT/v1\0', 'ascii')
const U64_MAX = (1n << 64n) - 1n
const HEX = /^[0-9a-f]{64}$/
const venueNames = new Set(['lean-cpmm', 'raydium-cpmm', 'raydium-amm-v4', 'pumpswap',
  'pump-bonding-curve', 'jupiter', 'kamino', 'perps'])
const keys = ['cluster', 'pool', 'adapter', 'revision', 'program', 'market',
  'inputMint', 'outputMint', 'nullifier', 'outputCommitment', 'refundCommitment',
  'maxInput', 'minOutput', 'maxRelayerFee', 'lastSlot', 'accounts']
function shape(obj, set) {
  if (!obj || typeof obj !== 'object' || Array.isArray(obj) ||
      Object.keys(obj).length !== set.length || set.some(key => !Object.hasOwn(obj, key))) {
    throw new TypeError('invalid transcript shape')
  }
}
function id(value) {
  if (typeof value !== 'string' || !HEX.test(value)) throw new TypeError('expected canonical 32-byte hex')
  return Buffer.from(value, 'hex')
}
function u64(value) {
  if (typeof value !== 'bigint' || value < 0n || value > U64_MAX) throw new TypeError('expected u64 bigint')
  const out = Buffer.alloc(8)
  out.writeBigUInt64LE(value)
  return out
}

export function encodeIntent(intent) {
  shape(intent, keys)
  if (!venueNames.has(intent.adapter)) throw new TypeError('unknown adapter namespace')
  if (intent.inputMint === intent.outputMint || intent.outputCommitment === intent.refundCommitment ||
      intent.maxInput === 0n || intent.minOutput === 0n || intent.lastSlot === 0n) {
    throw new TypeError('invalid trade bounds or reuse of output identity')
  }
  if (!Array.isArray(intent.accounts) || !intent.accounts.length || intent.accounts.length > 64) {
    throw new TypeError('invalid account count')
  }
  const adapter = Buffer.from(intent.adapter, 'ascii')
  const seen = new Set()
  const accounts = Array.from(intent.accounts, account => {
    shape(account, ['key', 'writable'])
    if (typeof account.writable !== 'boolean' || seen.has(account.key)) {
      throw new TypeError('invalid or duplicate account metadata')
    }
    seen.add(account.key)
    return Buffer.concat([id(account.key), Buffer.of(Number(account.writable))])
  })
  return Buffer.concat([DOMAIN, id(intent.cluster), id(intent.pool),
    Buffer.of(adapter.length), adapter, id(intent.revision), id(intent.program), id(intent.market),
    id(intent.inputMint), id(intent.outputMint), id(intent.nullifier),
    id(intent.outputCommitment), id(intent.refundCommitment), u64(intent.maxInput),
    u64(intent.minOutput), u64(intent.maxRelayerFee), u64(intent.lastSlot),
    Buffer.of(accounts.length), ...accounts])
}

export function intentDigest(intent) {
  return createHash('sha256').update(encodeIntent(intent)).digest('hex')
}

// Adapter names are reserved; no protocol is admitted to private execution in this prototype.
export function adapterEnabled() {
  return false
}
