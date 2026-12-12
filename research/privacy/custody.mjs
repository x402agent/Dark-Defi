import {jubjub} from '@noble/curves/misc';
import {randomBytes, createHash} from 'node:crypto';

const discriminator = createHash('sha256').update('account:CustodyEpoch').digest().subarray(0,8);
const {Point} = jubjub;
const {BASE: G, ZERO, Fn: F} = Point;
function scalar() {
  for (;;) {
    const x = BigInt('0x'+randomBytes(32).toString('hex'));
    if (x > 0n && x < F.ORDER) return x;
  }
}
export function decode(bytes) {
  const p = Point.fromHex(bytes);
  p.assertValidity();
  if (p.equals(ZERO) || !p.isTorsionFree() || !Buffer.from(p.toBytes()).equals(bytes))
    throw Error('invalid Jubjub point');
  return p;
}
function index(i) {
  if (![1,2,3].includes(i)) throw Error('invalid custodian');
  return BigInt(i);
}

// Trusted dealer for tests only. The two public coefficients go into the PDA.
export function deal() {
  const a = scalar(), b = scalar();
  const shares = [1,2,3].map(i => ({i, x:F.add(a,F.mul(b,index(i)))}));
  if (shares.some(s => !s.x)) return deal();
  return {key:G.multiply(a).toBytes(), slope:G.multiply(b).toBytes(), shares};
}
export function encrypt(message, key) {
  const r = scalar();
  return {R:G.multiply(r).toBytes(), C:decode(message).add(decode(key).multiply(r)).toBytes()};
}
export function partial({i,x}, {key,slope}, {R}) {
  const expected = decode(key).add(decode(slope).multiply(index(i)));
  if (!G.multiply(x).equals(expected)) throw Error('wrong share');
  return {i, D:decode(R).multiply(x).toBytes()};
}
// Requires trusted authenticated responses. No proof of correct partial decryption yet.
export function combine({C}, a, b) {
  const i = index(a.i), j = index(b.i);
  if (i === j) throw Error('duplicate custodian');
  const weight = F.div(j,F.sub(j,i));
  const mask = decode(a.D).multiply(weight).add(decode(b.D).multiply(F.sub(1n,weight)));
  return decode(C).subtract(mask).toBytes();
}

// Caller must first check account owner and canonical PDA against the program.
export function readEpoch(data, epoch) {
  const bytes = Buffer.from(data);
  if (bytes.length !== 80 || !bytes.subarray(0,8).equals(discriminator) ||
      bytes.readBigUInt64LE(8) !== epoch) throw Error('invalid custody epoch');
  const key = bytes.subarray(16,48), slope = bytes.subarray(48);
  const A = decode(key), B = decode(slope);
  if (A.equals(B) || [1n,2n,3n].some(i => A.add(B.multiply(i)).equals(ZERO)))
    throw Error('degenerate coefficients');
  return {key, slope};
}
