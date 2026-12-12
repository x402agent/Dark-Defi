pragma circom 2.1.6;
include "circomlib/circuits/poseidon.circom";
include "circomlib/circuits/bitify.circom";
include "merkle.circom";

// Research only. Uses the existing withdrawal tree and nullifier encoding,
// but NOT its verification key. This slice spends the entire input note.
template ExactSwap(levels) {
    signal input root;
    signal input nf;
    signal input intentHi;
    signal input intentLo;
    signal input amountIn;
    signal input amountOut;
    signal input outputNote;
    signal input sk;
    signal input blinding;
    signal input leafIndex;
    signal input pathElements[levels];
    signal input outputOwner;
    signal input outputBlinding;

    component inBits = Num2Bits(64);
    inBits.in <== amountIn;
    component outBits = Num2Bits(64);
    outBits.in <== amountOut;
    component inZero = IsZero();
    inZero.in <== amountIn;
    inZero.out === 0;
    component outZero = IsZero();
    outZero.in <== amountOut;
    outZero.out === 0;
    // Range-constraint both limbs so Groth16 binds the entire digest.
    component hiBits = Num2Bits(128);
    hiBits.in <== intentHi;
    component loBits = Num2Bits(128);
    loBits.in <== intentLo;

    signal owner <== Poseidon(2)([sk, 1]);
    signal nk <== Poseidon(2)([sk, 0]);
    signal cm <== Poseidon(3)([owner, amountIn, blinding]);
    signal leaf <== Poseidon(2)([cm, amountIn]);
    component index = Num2Bits(levels);
    index.in <== leafIndex;
    component tree = MerkleInclusion(levels);
    tree.leaf <== leaf;
    for (var i = 0; i < levels; i++) {
        tree.pathElements[i] <== pathElements[i];
        tree.pathIndices[i] <== index.out[i];
    }
    tree.root === root;
    signal computedNf <== Poseidon(2)([nk, leafIndex]);
    nf === computedNf;
    signal computedOutput <== Poseidon(3)([outputOwner, amountOut, outputBlinding]);
    outputNote === computedOutput;
}
component main {public [root, nf, intentHi, intentLo, amountIn, amountOut, outputNote]} = ExactSwap(20);
