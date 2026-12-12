import test from 'node:test';
import assert from 'node:assert/strict';
import {readEpoch, deal, decode, encrypt, partial, combine} from './custody.mjs';

test('each pair recovers a Jubjub point', () => {
  const group = deal(), message = deal().key;
  const cipher = encrypt(message, group.key);
  const parts = group.shares.map(s => partial(s, group, cipher));
  for (const [i,j] of [[0,1],[0,2],[1,2]])
    assert.deepEqual(combine(cipher, parts[i], parts[j]), message);
  assert.throws(() => combine(cipher, parts[0], parts[0]), /duplicate/);
  assert.throws(() => partial(deal().shares[0], group, cipher), /wrong share/);
});
test('reject identity, torsion and malformed encodings', () => {
  for (const b of [new Uint8Array(32), Uint8Array.of(1,...Array(31).fill(0)), new Uint8Array(31)])
    assert.throws(() => decode(b));
});

test('consume Anchor epoch layout and reject stale epochs', () => {
  const group = deal();
  const bytes = Buffer.concat([Buffer.from('1a6051c831cb7663'+'0100000000000000','hex'), group.key, group.slope]);
  const registry = readEpoch(bytes, 1n);
  const cipher = encrypt(deal().key, registry.key);
  partial(group.shares[1], registry, cipher);
  assert.throws(() => readEpoch(bytes, 2n));
  bytes[0] ^= 1;
  assert.throws(() => readEpoch(bytes, 1n));
});
