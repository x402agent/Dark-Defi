//! Fixture only: uses disposable classic SPL vaults.
//! Never deploy this program. Its setup keys and state are disposable.
use anchor_lang::solana_program::{
    account_info::AccountInfo,
    entrypoint::{entrypoint, ProgramResult},
    instruction::{AccountMeta, Instruction},
    msg,
    program::invoke_signed,
    program_error::ProgramError,
    pubkey::Pubkey,
};
use groth16_solana::groth16::{Groth16Verifier, Groth16Verifyingkey};
use solana_sha256_hasher::hashv;

entrypoint!(process);
const POOL: Pubkey = Pubkey::new_from_array([3; 32]);
const ADAPTER: Pubkey = Pubkey::new_from_array([9; 32]);
const POOL_STATE: Pubkey = Pubkey::new_from_array([2; 32]);
const MARKET: Pubkey = Pubkey::new_from_array([8; 32]);
const SCALAR: [u8; 32] = [
    0x30,0x64,0x4e,0x72,0xe1,0x31,0xa0,0x29,0xb8,0x50,0x45,0xb6,0x81,0x81,0x58,0x5d,
    0x28,0x33,0xe8,0x48,0x79,0xb9,0x70,0x91,0x43,0xe1,0xf5,0x93,0xf0,0x00,0x00,0x01,
];
include!(env!("DARK_TEST_VK_RS"));

fn u64_at(data: &[u8], index: usize) -> u64 {
    u64::from_le_bytes(data[index..index+8].try_into().unwrap())
}
fn field(bytes: &[u8]) -> [u8; 32] {
    let mut v = [0; 32];
    v[32-bytes.len()..].copy_from_slice(bytes);
    v
}
fn bad(code: u32) -> ProgramError { ProgramError::Custom(code) }

fn process(id: &Pubkey, accounts: &[AccountInfo], d: &[u8]) -> ProgramResult {
    match *id {
        ADAPTER => settle_market(accounts, d),
        POOL => settle_note(accounts, d),
        _ => Err(ProgramError::IncorrectProgramId),
    }
}

const TOKEN: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA");
const VIN: Pubkey = Pubkey::new_from_array([10;32]);
const VOUT: Pubkey = Pubkey::new_from_array([11;32]);
const MX: Pubkey = Pubkey::new_from_array([12;32]);
const MY: Pubkey = Pubkey::new_from_array([13;32]);
const VAULT_SEED: &[u8] = b"fixture-vault";

fn balance(a: &AccountInfo, key: Pubkey, mint: u8, authority: &Pubkey) -> Result<u64,ProgramError> {
    let d = a.try_borrow_data()?;
    if *a.key != key || a.owner != &TOKEN || !a.is_writable || d.len()!=165 ||
        d[..32] != [mint;32] || &d[32..64] != authority.as_ref() || d[108]!=1 {
        return Err(bad(1));
    }
    Ok(u64_at(&d,64))
}
fn transfer<'a>(src: &AccountInfo<'a>, dst: &AccountInfo<'a>, auth: &AccountInfo<'a>,
                token: &AccountInfo<'a>, amount: u64, bump: u8) -> ProgramResult {
    let mut data=vec![3]; // classic SPL Transfer
    data.extend_from_slice(&amount.to_le_bytes());
    invoke_signed(&Instruction{
        program_id:TOKEN, data,
        accounts:vec![AccountMeta::new(*src.key,false), AccountMeta::new(*dst.key,false),
            AccountMeta::new_readonly(*auth.key,true)],
    }, &[src.clone(),dst.clone(),auth.clone(),token.clone()], &[&[VAULT_SEED,&[bump]]])
}

fn settle_market(a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [market,mx,my,vout,pa,ma,token] = a else { return Err(ProgramError::NotEnoughAccountKeys); };
    let (pool_auth,_) = Pubkey::find_program_address(&[VAULT_SEED], &POOL);
    let (market_auth,bump) = Pubkey::find_program_address(&[VAULT_SEED], &ADAPTER);
    if market.key != &MARKET || market.owner != &ADAPTER || d.len()!=8 ||
        pa.key!=&pool_auth || !pa.is_signer || ma.key!=&market_auth ||
        token.key!=&TOKEN || !token.executable { return Err(bad(1)); }
    let input=u64_at(d,0);
    let x_next=balance(mx,MX,5,&market_auth)?;
    let y=balance(my,MY,6,&market_auth)?;
    balance(vout,VOUT,6,&pool_auth)?;
    if input==0 || x_next<=input { return Err(bad(1)); }
    let output=((u128::from(y)*u128::from(input))/u128::from(x_next)) as u64;
    transfer(my,vout,ma,token,output,bump)?;
    msg!("fixture SPL output transferred");
    Ok(())
}

fn settle_note(a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [state,market,adapter,relayer,vin,vout,mx,my,pa,ma,token] = a else { return Err(ProgramError::NotEnoughAccountKeys); };
    if d.len()!=376 || state.key!=&POOL_STATE || state.owner!=&POOL ||
        market.key!=&MARKET || market.owner!=&ADAPTER || adapter.key!=&ADAPTER ||
        !adapter.executable || !state.is_writable || !market.is_writable || !relayer.is_signer {
        return Err(bad(1));
    }
    let (pool_auth,bump)=Pubkey::find_program_address(&[VAULT_SEED],&POOL);
    let (market_auth,_)=Pubkey::find_program_address(&[VAULT_SEED],&ADAPTER);
    if pa.key!=&pool_auth || ma.key!=&market_auth || token.key!=&TOKEN || !token.executable {
        return Err(bad(1));
    }
    let before=[balance(vin,VIN,5,&pool_auth)?,balance(vout,VOUT,6,&pool_auth)?,
        balance(mx,MX,5,&market_auth)?,balance(my,MY,6,&market_auth)?];
    let root: [u8;32] = d[256..288].try_into().unwrap();
    let nf: [u8;32] = d[288..320].try_into().unwrap();
    let note: [u8;32] = d[320..352].try_into().unwrap();
    let (input, output, last_slot)=(u64_at(d,352),u64_at(d,360),u64_at(d,368));
    use anchor_lang::prelude::{Clock, SolanaSysvar};
    if input==0 || output==0 || Clock::get()?.slot>last_slot ||
        root>=SCALAR || nf>=SCALAR || note>=SCALAR { return Err(bad(2)); }
    let mut s=state.try_borrow_mut_data()?;
    if s.len()!=113 || s[..32]!=root || s[32]!=0 { return Err(bad(3)); }
    let (vault_in, vault_out)=(u64_at(&s,97),u64_at(&s,105));
    let vi=vault_in.checked_sub(input).ok_or(bad(4))?;
    let vo=vault_out.checked_add(output).ok_or(bad(4))?;

    // Recompute the exact research transcript from pinned fixture context.
    let mut rev=[0;32];
    rev[..19].copy_from_slice(b"local-spl-swap--v1!");
    let digest=hashv(&[
        b"DARK-DEFI/ADAPTER-INTENT/v1\0", &[1;32], state.key.as_ref(),
        &[9], b"lean-cpmm", &rev, &POOL.to_bytes(), market.key.as_ref(),
        &[5;32], &[6;32], &nf, &note, &[0;32],
        &input.to_le_bytes(), &output.to_le_bytes(), &[0;8], &last_slot.to_le_bytes(),
        &[10], state.key.as_ref(), &[1], market.key.as_ref(), &[1],
        adapter.key.as_ref(), &[0], vin.key.as_ref(), &[1], vout.key.as_ref(), &[1],
        mx.key.as_ref(), &[1], my.key.as_ref(), &[1], pa.key.as_ref(), &[0],
        ma.key.as_ref(), &[0], token.key.as_ref(), &[0],
    ]).to_bytes();
    let public=[root,nf,field(&digest[..16]),field(&digest[16..]),field(&input.to_be_bytes()),
        field(&output.to_be_bytes()),note];
    // A is pre-negated by the test driver for the verifier's pairing convention.
    let mut verify=Groth16Verifier::new(d[..64].try_into().unwrap(), d[64..192].try_into().unwrap(),
        d[192..256].try_into().unwrap(), &public, &KEY).map_err(|_|bad(5))?;
    verify.verify().map_err(|_|bad(5))?;
    msg!("fixture Groth16 accepted");

    // These actual account writes must roll back if anything after this fails.
    s[32]=1;
    s[33..65].copy_from_slice(&nf);
    drop(s);
    transfer(vin,mx,pa,token,input,bump)?;
    msg!("fixture SPL input transferred");
    invoke_signed(&Instruction {
        program_id: ADAPTER,
        accounts: vec![AccountMeta::new(*market.key,false),AccountMeta::new(*mx.key,false),
            AccountMeta::new(*my.key,false),AccountMeta::new(*vout.key,false),
            AccountMeta::new_readonly(*pa.key,true),AccountMeta::new_readonly(*ma.key,false),
            AccountMeta::new_readonly(*token.key,false)],
        data: input.to_le_bytes().to_vec(),
    }, &[market.clone(),mx.clone(),my.clone(),vout.clone(),pa.clone(),ma.clone(),token.clone(),
        adapter.clone()], &[&[VAULT_SEED,&[bump]]])?;
    let after=[balance(vin,VIN,5,&pool_auth)?,balance(vout,VOUT,6,&pool_auth)?,
        balance(mx,MX,5,&market_auth)?,balance(my,MY,6,&market_auth)?];
    if before[0].checked_sub(after[0])!=Some(input) || after[1].checked_sub(before[1])!=Some(output) ||
        after[2].checked_sub(before[2])!=Some(input) || before[3].checked_sub(after[3])!=Some(output) {
        msg!("fixture rejected post-CPI deltas");
        return Err(bad(6));
    }
    let mut s=state.try_borrow_mut_data()?;
    s[65..97].copy_from_slice(&note);
    s[97..105].copy_from_slice(&vi.to_le_bytes());
    s[105..113].copy_from_slice(&vo.to_le_bytes());
    Ok(())
}
