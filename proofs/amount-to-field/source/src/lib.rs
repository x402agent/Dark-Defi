/// Encode a lamport amount as a public-input field element (big-endian,
/// value in the low 8 bytes). Always canonical.
pub fn amount_to_field(amount: u64) -> [u8; 32] {
    let mut out = [0u8; 32];
    out[24..].copy_from_slice(&amount.to_be_bytes());
    out
}
