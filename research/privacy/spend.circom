pragma circom 2.1.6;
include "circomlib/circuits/poseidon.circom";
include "circomlib/circuits/bitify.circom";

// Public amount mirrors the v1 pool. Split each 32-byte address into two limbs.
template Spend() {
    signal input secret;
    signal input salt;
    signal input amount;
    signal input pool[2];
    signal input recipient[2];
    signal output commitment;
    signal output nullifier;
    signal output authorization;

    component value = Num2Bits(64);
    value.in <== amount;
    component zero = IsZero();
    zero.in <== amount;
    zero.out === 0;
    component limbs[4];
    for (var i=0; i<2; i++) {
        limbs[i] = Num2Bits(128);
        limbs[i].in <== pool[i];
        limbs[i+2] = Num2Bits(128);
        limbs[i+2].in <== recipient[i];
    }
    commitment <== Poseidon(6)([1, pool[0], pool[1], amount, secret, salt]);
    nullifier <== Poseidon(3)([2, secret, commitment]);
    authorization <== Poseidon(4)([3, nullifier, recipient[0], recipient[1]]);
}
component main {public [amount, pool, recipient]} = Spend();
