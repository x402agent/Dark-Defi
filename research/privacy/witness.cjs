const d = require('./darknote.js');
const fs = require('node:fs');
const assert = require('node:assert/strict');
const calculator = require('./withdraw_js/witness_calculator.js');

async function check() {
  await d.initPoseidon();
  const tree = new d.PoseidonTree();
  const sk = 11n, amount = 42n, blinding = 17n;
  tree.insert(123n, 1n);
  const leafIndex = tree.insert(d.noteCommitment(d.deriveOwnerId(sk),amount,blinding),amount);
  const root = tree.root(), nf = d.nullifier(d.deriveNullifierKey(sk),BigInt(leafIndex));
  const recipient = d.recipientFromPubkey(Buffer.alloc(32,7));
  const input = {root,nf,recipient,amount,sk,blinding,leafIndex,...tree.path(leafIndex)};
  const wc = await calculator(fs.readFileSync('./withdraw_js/withdraw.wasm'));
  const witness = await wc.calculateWitness(input,true);
  assert.deepEqual(witness.slice(1,5), [root,nf,recipient,amount]);
  for (const key of ['root','nf','amount','sk','blinding']) {
    await assert.rejects(wc.calculateWitness({...input,[key]:input[key]+1n},true));
  }
  console.log('Withdrawal witness and five negative cases passed');
}
check().catch(e => {console.error(e); process.exitCode=1});
