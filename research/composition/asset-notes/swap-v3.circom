pragma circom 2.1.6;
include "circomlib/circuits/poseidon.circom";
include "circomlib/circuits/bitify.circom";
include "merkle.circom";

// Isolated v2 domain. Not compatible with existing SOL withdrawal notes.
template ExactSwap(levels) {
    signal input root;
    signal input nf;
    signal input intentHi;
    signal input intentLo;
    signal input amountIn;
    signal input amountOut;
    signal input outputNote;
    signal input poolDomain;
    signal input inMintHi;
    signal input inMintLo;
    signal input outMintHi;
    signal input outMintLo;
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
    component mintBits[4];
    mintBits[0] = Num2Bits(128); mintBits[0].in <== inMintHi;
    mintBits[1] = Num2Bits(128); mintBits[1].in <== inMintLo;
    mintBits[2] = Num2Bits(128); mintBits[2].in <== outMintHi;
    mintBits[3] = Num2Bits(128); mintBits[3].in <== outMintLo;
    signal opening <== Poseidon(3)([1004, owner, blinding]);
    signal leaf <== Poseidon(6)([1001, poolDomain, inMintHi, inMintLo, amountIn, opening]);
    component index = Num2Bits(levels);
    index.in <== leafIndex;
    component tree = MerkleInclusion(levels);
    tree.leaf <== leaf;
    for (var i = 0; i < levels; i++) {
        tree.pathElements[i] <== pathElements[i];
        tree.pathIndices[i] <== index.out[i];
    }
    tree.root === root;
    signal computedNf <== Poseidon(4)([1002, poolDomain, nk, leafIndex]);
    nf === computedNf;
    signal nextOpening <== Poseidon(3)([1004, outputOwner, outputBlinding]);
    signal computedOutput <== Poseidon(6)([1001, poolDomain, outMintHi, outMintLo, amountOut, nextOpening]);
    outputNote === computedOutput;
}
component main {public [root, nf, intentHi, intentLo, amountIn, amountOut, outputNote, poolDomain, inMintHi, inMintLo, outMintHi, outMintLo]} = ExactSwap(20);
