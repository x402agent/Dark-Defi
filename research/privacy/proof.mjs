import {groth16, zKey} from 'snarkjs';
import assert from 'node:assert/strict';
import {buildPoseidon} from 'circomlibjs';

async function run(dir) {
  const key = dir + '/spend.zkey';
  const vk = await zKey.exportVerificationKey(key);
  const input = {amount: 17, pool: [11,12], recipient: [21,22], secret: 31, salt: 32};
  const {proof, publicSignals} = await groth16.fullProve(input, dir+'/spend_js/spend.wasm', key);
  const p = await buildPoseidon();
  const hash = (...args) => p.F.toObject(p(args)).toString();
  const c = hash(1, ...input.pool, input.amount, input.secret, input.salt);
  const n = hash(2, input.secret, c);
  const expected = [c, n, hash(3, n, ...input.recipient), input.amount,
                    ...input.pool, ...input.recipient].map(String);
  assert.deepEqual(publicSignals, expected);
  assert(await groth16.verify(vk, expected, proof));
  for (let i=0; i<expected.length; i++) {
    const changed = expected.with(i, String(BigInt(expected[i])+1n));
    assert.equal(await groth16.verify(vk, changed, proof), false);
  }
  console.log('Groth16 verified, all eight altered public inputs rejected');
}
run(process.argv[2]).then(() => process.exit(0), e => {console.error(e); process.exit(1)});
