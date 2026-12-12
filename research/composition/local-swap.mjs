import assert from 'node:assert/strict'
import { intentDigest } from './intent.mjs'

const U64 = (1n << 64n) - 1n
const FIELD = 21888242871839275222246405745257275088548364400416034343698204186575808495617n
const fieldHex = n => n.toString(16).padStart(64, '0')
const u64 = n => typeof n === 'bigint' && n > 0n && n <= U64
const rev = Buffer.from('local-spl-swap--v1!').toString('hex').padEnd(64, '0')

// Only the disposable, fee-free reference CPMM is modeled here.
export function quote(reserveIn, reserveOut, amountIn) {
  if (![reserveIn, reserveOut, amountIn].every(u64) || reserveIn + amountIn > U64) {
    throw new RangeError('invalid reserves or input')
  }
  return (reserveOut * amountIn) / (reserveIn + amountIn)
}

export function swapIntent(config, order) {
  return {
    ...config,
    adapter: 'lean-cpmm',
    revision: rev,
    nullifier: fieldHex(order.nf),
    outputCommitment: fieldHex(order.outputNote),
    refundCommitment: '0'.repeat(64), // Full note; no input change.
    maxInput: order.amountIn,
    minOutput: order.amountOut, // Enforced as exact output by this reference.
    maxRelayerFee: 0n,
    lastSlot: order.lastSlot,
  }
}

export function publicSignals(config, order) {
  const digest = intentDigest(swapIntent(config, order))
  const signals = [order.root, order.nf, BigInt('0x' + digest.slice(0, 32)),
    BigInt('0x' + digest.slice(32)), order.amountIn, order.amountOut, order.outputNote]
  if (!signals.every(x => typeof x === 'bigint' && x >= 0n && x < FIELD)) {
    throw new RangeError('non-canonical public signal')
  }
  return signals
}

// Pure reference transition. No RPC, wallet, tokens, signing or CPI.
// Return a new state only after all checks pass; failures cannot spend notes.
export async function applySwap(state, order, proof, verify) {
  assert(u64(order.amountIn) && u64(order.amountOut), 'invalid amounts')
  assert(typeof state.slot === 'bigint' && state.slot >= 0n && state.slot <= order.lastSlot, 'expired')
  assert(state.roots.has(order.root), 'unknown input root')
  assert(!state.spent.has(order.nf), 'already spent')
  assert(!state.outputNotes.has(order.outputNote), 'duplicate output')
  assert.equal(await verify(publicSignals(state.config, order), proof), true, 'proof rejected')
  assert.equal(quote(state.reserveIn, state.reserveOut, order.amountIn), order.amountOut, 'exact output unavailable')
  assert(u64(state.vaultIn) && state.vaultIn >= order.amountIn, 'insufficient custody')
  assert(state.vaultOut >= 0n && state.vaultOut + order.amountOut <= U64, 'output vault overflow')
  return {
    ...state,
    reserveIn: state.reserveIn + order.amountIn,
    reserveOut: state.reserveOut - order.amountOut,
    vaultIn: state.vaultIn - order.amountIn,
    vaultOut: state.vaultOut + order.amountOut,
    spent: new Set([...state.spent, order.nf]),
    outputNotes: new Set([...state.outputNotes, order.outputNote]),
  }
}
