pragma circom 2.1.6;
include "circomlib/circuits/poseidon.circom";
include "circomlib/circuits/bitify.circom";
include "merkle.circom";

// Disposable canary only. The verifier reconstructs the withdrawal digest
// from the actual destination, token vault, amount, and expiry.
template ExactUnshield(levels) {
    signal input root;
    signal input nf;
    signal input amount;
    signal input poolDomain;
    signal input mintHi;
    signal input mintLo;
    signal input intentHi;
    signal input intentLo;
    signal input sk;
    signal input blinding;
    signal input leafIndex;
    signal input pathElements[levels];

    component amountBits = Num2Bits(64);
    amountBits.in <== amount;
    component amountZero = IsZero();
    amountZero.in <== amount;
    amountZero.out === 0;
    component limbs[4];
    for (var j = 0; j < 4; j++) { limbs[j] = Num2Bits(128); }
    limbs[0].in <== mintHi;
    limbs[1].in <== mintLo;
    limbs[2].in <== intentHi;
    limbs[3].in <== intentLo;

    signal owner <== Poseidon(2)([sk, 1]);
    signal nk <== Poseidon(2)([sk, 0]);
    signal opening <== Poseidon(3)([1004, owner, blinding]);
    signal leaf <== Poseidon(6)([1001, poolDomain, mintHi, mintLo, amount, opening]);
    component index = Num2Bits(levels);
    index.in <== leafIndex;
    component tree = MerkleInclusion(levels);
    tree.leaf <== leaf;
    for (var i = 0; i < levels; i++) {
        tree.pathElements[i] <== pathElements[i];
        tree.pathIndices[i] <== index.out[i];
    }
    tree.root === root;
    signal expectedNf <== Poseidon(4)([1002, poolDomain, nk, leafIndex]);
    nf === expectedNf;
}
component main {public [root,nf,amount,poolDomain,mintHi,mintLo,intentHi,intentLo]} = ExactUnshield(20);
