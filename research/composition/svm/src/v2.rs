//! V2 fixture: two-way swaps with a bounded authenticated note frontier.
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
#[cfg(not(feature="asset-notes-v3"))]
const POOL_STATE: Pubkey = Pubkey::new_from_array([2; 32]);
#[cfg(not(feature="asset-notes-v4"))]
const MARKET: Pubkey = Pubkey::new_from_array([8; 32]);
#[cfg(feature="asset-notes-v4")]
const MARKET: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("9MvW4Dmzdf89G4GZFDgLaWcccWkRFDsgSYFu61B97oUR");
const SCALAR: [u8; 32] = [
    0x30,0x64,0x4e,0x72,0xe1,0x31,0xa0,0x29,0xb8,0x50,0x45,0xb6,0x81,0x81,0x58,0x5d,
    0x28,0x33,0xe8,0x48,0x79,0xb9,0x70,0x91,0x43,0xe1,0xf5,0x93,0xf0,0x00,0x00,0x01,
];
include!(env!("DARK_TEST_VK_RS"));
#[cfg(feature="asset-notes-v5")]
include!(env!("DARK_UNSHIELD_TEST_VK_RS"));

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
        POOL => {
            #[cfg(feature="asset-notes-v5")]
            if d.len() == 337 && d[0] == 3 { return unshield(accounts, &d[1..]); }
            #[cfg(feature="asset-notes-v3")]
            if d == [1] { return initialize(accounts); }
            #[cfg(feature="asset-notes-v3")]
            if d.len() == 41 && d[0] == 2 { return deposit(accounts, &d[1..]); }
            settle_note(accounts, d)
        },
        _ => Err(ProgramError::IncorrectProgramId),
    }
}

const TOKEN: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA");
#[cfg(not(feature="asset-notes-v4"))]
const VIN: Pubkey = Pubkey::new_from_array([10;32]);
#[cfg(feature="asset-notes-v4")]
const VIN: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("Av4mHxEpAxsAJVxwfs9MWqL7cKCK6iszg3z59dgx7fX5");
#[cfg(not(feature="asset-notes-v4"))]
const VOUT: Pubkey = Pubkey::new_from_array([11;32]);
#[cfg(feature="asset-notes-v4")]
const VOUT: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("986YDQ6zpXcteYcUHUgPxhNAwYQQjFjneXJKULq6A9eJ");
#[cfg(not(feature="asset-notes-v4"))]
const MX: Pubkey = Pubkey::new_from_array([12;32]);
#[cfg(feature="asset-notes-v4")]
const MX: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("27FCrXxXBR5ETdtecCCg8m68pzCrpeNre7rmbaX4cCTG");
#[cfg(not(feature="asset-notes-v4"))]
const MY: Pubkey = Pubkey::new_from_array([13;32]);
#[cfg(feature="asset-notes-v4")]
const MY: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("sZJ9q3Hb6KQ8dpW58M66mrUJXoXKDBRdoJ2jTC4znUU");
const VAULT_SEED: &[u8] = b"fixture-vault";

fn mint_key(n: u8) -> [u8;32] {
    #[cfg(feature="asset-notes-v4")]
    return if n==5 { MINT_A.to_bytes() } else { MINT_B.to_bytes() };
    #[cfg(not(feature="asset-notes-v4"))]
    return [n;32];
}
#[cfg(feature="asset-notes-v4")]
const MINT_A: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("FdLUkpVaKZJk29v4z8icj8mZKwCaSw9tG5ykQXfpUEci");
#[cfg(feature="asset-notes-v4")]
const MINT_B: Pubkey = anchor_lang::solana_program::pubkey::pubkey!("9SBY4mRKmQptZk6Pz1A3vRZNa4jcd8H1PNFCdL242GTR");

fn balance(a: &AccountInfo, key: Pubkey, mint: u8, authority: &Pubkey) -> Result<u64,ProgramError> {
    let d = a.try_borrow_data()?;
    if *a.key != key || a.owner != &TOKEN || !a.is_writable || d.len()!=165 ||
        d[..32] != mint_key(mint) || &d[32..64] != authority.as_ref() || d[108]!=1 {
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
    let (mk_in, mk_out, pool_out, mint_in, mint_out) =
        if mx.key==&MX {(MX,MY,VOUT,5,6)} else {(MY,MX,VIN,6,5)};
    let x_next=balance(mx,mk_in,mint_in,&market_auth)?;
    let y=balance(my,mk_out,mint_out,&market_auth)?;
    balance(vout,pool_out,mint_out,&pool_auth)?;
    if input==0 || x_next<=input { return Err(bad(1)); }
    let output=((u128::from(y)*u128::from(input))/u128::from(x_next)) as u64;
    transfer(my,vout,ma,token,output,bump)?;
    msg!("fixture SPL output transferred");
    Ok(())
}

fn settle_note(a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [state,market,adapter,relayer,vin,vout,mx,my,pa,ma,token] = a else { return Err(ProgramError::NotEnoughAccountKeys); };
    if d.len()!=376 || !correct_state(state.key) || state.owner!=&POOL ||
        market.key!=&MARKET || market.owner!=&ADAPTER || adapter.key!=&ADAPTER ||
        !adapter.executable || !state.is_writable || !market.is_writable || !relayer.is_signer {
        return Err(bad(1));
    }
    let (pool_auth,bump)=Pubkey::find_program_address(&[VAULT_SEED],&POOL);
    let (market_auth,_)=Pubkey::find_program_address(&[VAULT_SEED],&ADAPTER);
    if pa.key!=&pool_auth || ma.key!=&market_auth || token.key!=&TOKEN || !token.executable {
        return Err(bad(1));
    }
    let (pool_in,pool_out,mk_in,mk_out,mint_in,mint_out) =
        if vin.key==&VIN {(VIN,VOUT,MX,MY,5,6)} else {(VOUT,VIN,MY,MX,6,5)};
    let before=[balance(vin,pool_in,mint_in,&pool_auth)?,balance(vout,pool_out,mint_out,&pool_auth)?,
        balance(mx,mk_in,mint_in,&market_auth)?,balance(my,mk_out,mint_out,&market_auth)?];
    let root: [u8;32] = d[256..288].try_into().unwrap();
    let nf: [u8;32] = d[288..320].try_into().unwrap();
    let note: [u8;32] = d[320..352].try_into().unwrap();
    let (input, output, last_slot)=(u64_at(d,352),u64_at(d,360),u64_at(d,368));
    use anchor_lang::prelude::{Clock, SolanaSysvar};
    if input==0 || output==0 || Clock::get()?.slot>last_slot ||
        root>=SCALAR || nf>=SCALAR || note>=SCALAR { return Err(bad(2)); }
    let mut s=state.try_borrow_mut_data()?;
    // 32 root + 8 count + depth-20 frontier + eight bounded nullifiers.
    if s.len()!=936 || nf==[0;32] || note==[0;32] { return Err(bad(3)); }
    if s[680..].chunks_exact(32).any(|x| x==nf) { return Err(bad(8)); }
    if s[..32]!=root { return Err(bad(3)); }
    let free=s[680..].chunks_exact(32).position(|x| x==[0;32]).ok_or(bad(4))?;
    if before[0]<input || u64_at(&s,32)>=1<<20 {return Err(bad(4));}
    let mut rev=[0;32];
    #[cfg(not(feature="asset-notes-v3"))]
    rev[..13].copy_from_slice(b"asset-note-v2");
    #[cfg(all(feature="asset-notes-v3",not(feature="asset-notes-v4")))]
    rev[..13].copy_from_slice(b"asset-note-v3");
    #[cfg(feature="asset-notes-v4")]
    rev[..13].copy_from_slice(b"asset-note-v4");
    let pool_domain=domain(state.key)?;
    let i_mint=mint_key(mint_in);
    let o_mint=mint_key(mint_out);
    let digest=hashv(&[
        b"DARK-DEFI/ADAPTER-INTENT/v1\0", &[1;32], state.key.as_ref(),
        &[9], b"lean-cpmm", &rev, &POOL.to_bytes(), market.key.as_ref(),
        &i_mint, &o_mint, &nf, &note, &[0;32],
        &input.to_le_bytes(), &output.to_le_bytes(), &[0;8], &last_slot.to_le_bytes(),
        &[10], state.key.as_ref(), &[1], market.key.as_ref(), &[1],
        adapter.key.as_ref(), &[0], vin.key.as_ref(), &[1], vout.key.as_ref(), &[1],
        mx.key.as_ref(), &[1], my.key.as_ref(), &[1], pa.key.as_ref(), &[0],
        ma.key.as_ref(), &[0], token.key.as_ref(), &[0],
    ]).to_bytes();
    let public=[root,nf,field(&digest[..16]),field(&digest[16..]),field(&input.to_be_bytes()),
        field(&output.to_be_bytes()),note,pool_domain,field(&i_mint[..16]),field(&i_mint[16..]),field(&o_mint[..16]),field(&o_mint[16..])];
    // A is pre-negated by the test driver for the verifier's pairing convention.
    let mut verify=Groth16Verifier::new(d[..64].try_into().unwrap(), d[64..192].try_into().unwrap(),
        d[192..256].try_into().unwrap(), &public, &KEY).map_err(|_|bad(5))?;
    verify.verify().map_err(|_|bad(5))?;
    msg!("fixture Groth16 accepted");

    // These actual account writes must roll back if anything after this fails.
    s[680+free*32..712+free*32].copy_from_slice(&nf);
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
    let after=[balance(vin,pool_in,mint_in,&pool_auth)?,balance(vout,pool_out,mint_out,&pool_auth)?,
        balance(mx,mk_in,mint_in,&market_auth)?,balance(my,mk_out,mint_out,&market_auth)?];
    if before[0].checked_sub(after[0])!=Some(input) || after[1].checked_sub(before[1])!=Some(output) ||
        after[2].checked_sub(before[2])!=Some(input) || before[3].checked_sub(after[3])!=Some(output) {
        msg!("fixture rejected post-CPI deltas");
        return Err(bad(6));
    }
    let mut s=state.try_borrow_mut_data()?;
    append(&mut s,note)?;
    msg!("fixture output appended to v2 tree");
    Ok(())
}

fn poseidon(inputs: &[&[u8]]) -> Result<[u8;32],ProgramError> {
    solana_poseidon::hashv(solana_poseidon::Parameters::Bn254X5,
        solana_poseidon::Endianness::BigEndian,inputs).map(|h| h.to_bytes()).map_err(|_| bad(7))
}

fn append(state:&mut [u8],note:[u8;32]) -> ProgramResult {
    let count=u64_at(state,32);
    let mut cur=note;
    let mut zero=[0;32];
    for level in 0..20 {
        let offset=40+level*32;
        if (count>>level)&1==0 {
            state[offset..offset+32].copy_from_slice(&cur);
            cur=poseidon(&[&cur,&zero])?;
        } else {
            cur=poseidon(&[&state[offset..offset+32],&cur])?;
        }
        zero=poseidon(&[&zero,&zero])?;
    }
    state[..32].copy_from_slice(&cur);
    state[32..40].copy_from_slice(&(count+1).to_le_bytes());
    Ok(())
}

fn domain(state: &Pubkey) -> Result<[u8;32], ProgramError> {
    let cl=field(&[1;16]);
    let bytes=state.to_bytes();
    poseidon(&[&field(&1003u64.to_be_bytes()),&cl,&cl,&field(&bytes[..16]),&field(&bytes[16..])])
}

#[cfg(not(feature="asset-notes-v3"))]
fn correct_state(key: &Pubkey) -> bool { key == &POOL_STATE }

#[cfg(feature="asset-notes-v3")]
const STATE_SEED: &[u8] = b"fixture-state-v3";

#[cfg(feature="asset-notes-v3")]
fn correct_state(key: &Pubkey) -> bool {
    key == &Pubkey::find_program_address(&[STATE_SEED], &POOL).0
}

#[cfg(feature="asset-notes-v3")]
fn initialize(a: &[AccountInfo]) -> ProgramResult {
    use anchor_lang::{prelude::{Rent, SolanaSysvar}, solana_program::{system_instruction,system_program}};
    let [payer,state,sys] = a else { return Err(ProgramError::NotEnoughAccountKeys); };
    let (address,bump)=Pubkey::find_program_address(&[STATE_SEED], &POOL);
    if !payer.is_signer || !payer.is_writable || payer.key==state.key ||
        state.key!=&address || !state.is_writable || state.owner!=&system_program::ID ||
        sys.key!=&system_program::ID || !sys.executable || !state.data_is_empty() { return Err(bad(9)); }
    let minimum=Rent::get()?.minimum_balance(936);
    // Allocate and assign with PDA authority; even a prefunded PDA can initialize.
    let deficit=minimum.saturating_sub(state.lamports());
    if deficit>0 {
        invoke_signed(&system_instruction::transfer(payer.key,state.key,deficit),
            &[payer.clone(),state.clone(),sys.clone()],&[])?;
    }
    let bump_bytes=[bump];
    let sign: &[&[&[u8]]]=&[&[STATE_SEED,&bump_bytes]];
    invoke_signed(&system_instruction::allocate(state.key,936),&[state.clone(),sys.clone()],sign)?;
    invoke_signed(&system_instruction::assign(state.key,&POOL),&[state.clone(),sys.clone()],sign)?;
    let mut s=state.try_borrow_mut_data()?;
    let mut zero=[0;32];
    for _ in 0..20 { zero=poseidon(&[&zero,&zero])?; }
    s[..32].copy_from_slice(&zero);
    Ok(())
}

#[cfg(feature="asset-notes-v3")]
fn deposit(a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [state,src,vault,payer,token]=a else {return Err(ProgramError::NotEnoughAccountKeys);};
    if !correct_state(state.key) || state.owner!=&POOL || !state.is_writable || !payer.is_signer ||
        src.key==vault.key || token.key!=&TOKEN || !token.executable {return Err(bad(9));}
    let n=u64_at(d,0);
    let opening: [u8;32]=d[8..40].try_into().unwrap();
    if n==0 || opening==[0;32] || opening>=SCALAR {return Err(bad(2));}
    let mint=if vault.key==&VIN {5} else {6};
    let (expected,authority)=(if mint==5 {VIN} else {VOUT},Pubkey::find_program_address(&[VAULT_SEED],&POOL).0);
    let from=balance(src,*src.key,mint,payer.key)?;
    let before=balance(vault,expected,mint,&authority)?;
    let mut s=state.try_borrow_mut_data()?;
    if s.len()!=936 || u64_at(&s,32)>=1<<20 {return Err(bad(4));}
    // The program binds the actual credited SPL amount and mint, not a supplied leaf.
    let domain=domain(state.key)?;
    let mint_bytes=mint_key(mint);
    let mut data=vec![3];
    data.extend_from_slice(&n.to_le_bytes());
    invoke_signed(&Instruction{program_id:TOKEN,data,
        accounts:vec![AccountMeta::new(*src.key,false),AccountMeta::new(*vault.key,false),
                      AccountMeta::new_readonly(*payer.key,true)]},
        &[src.clone(),vault.clone(),payer.clone(),token.clone()],&[])?;
    let credited=balance(vault,expected,mint,&authority)?.checked_sub(before).ok_or(bad(6))?;
    if credited!=n || from.checked_sub(balance(src,*src.key,mint,payer.key)?)!=Some(n) {return Err(bad(6));}
    let leaf=poseidon(&[&field(&1001u64.to_be_bytes()),&domain,&field(&mint_bytes[..16]),&field(&mint_bytes[16..]),&field(&credited.to_be_bytes()),&opening])?;
    if leaf==[0;32] {return Err(bad(2));}
    append(&mut s,leaf)?;
    msg!("fixture finalized asset deposit");
    Ok(())
}

// A full exit consumes the same nullifier namespace as a swap. It creates
// no new note, so it leaves the latest root and frontier intact.
#[cfg(feature="asset-notes-v5")]
fn unshield(a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    use anchor_lang::prelude::{Clock, SolanaSysvar};
    let [state,vault,dst,pa,token] = a else { return Err(ProgramError::NotEnoughAccountKeys); };
    let (pool_auth,bump)=Pubkey::find_program_address(&[VAULT_SEED],&POOL);
    if !correct_state(state.key) || state.owner!=&POOL || !state.is_writable ||
        pa.key!=&pool_auth || token.key!=&TOKEN || !token.executable || vault.key==dst.key {
        return Err(bad(1));
    }
    let mint=if vault.key==&VIN {5} else {6};
    let pinned=if mint==5 {VIN} else {VOUT};
    let before=balance(vault,pinned,mint,&pool_auth)?;
    let dst_owner= {
        let data=dst.try_borrow_data()?;
        if data.len()!=165 { return Err(bad(1)); }
        Pubkey::new_from_array(data[32..64].try_into().unwrap())
    };
    if dst_owner==pool_auth { return Err(bad(1)); }
    let dst_before=balance(dst,*dst.key,mint,&dst_owner)?;
    let root: [u8;32]=d[256..288].try_into().unwrap();
    let nf: [u8;32]=d[288..320].try_into().unwrap();
    let (amount,expiry)=(u64_at(d,320),u64_at(d,328));
    if amount==0 || Clock::get()?.slot>expiry ||
        root>=SCALAR || nf>=SCALAR || nf==[0;32] { return Err(bad(2)); }
    let mut s=state.try_borrow_mut_data()?;
    if s.len()!=936 || s[..32]!=root { return Err(bad(3)); }
    if s[680..].chunks_exact(32).any(|x|x==nf) { return Err(bad(8)); }
    let free=s[680..].chunks_exact(32).position(|x|x==[0;32]).ok_or(bad(4))?;
    if before<amount { return Err(bad(2)); }
    let mint_bytes=mint_key(mint);
    let digest=hashv(&[b"DARK-DEFI/UNSHIELD/v1\0", &[1;32], POOL.as_ref(), state.key.as_ref(),
        vault.key.as_ref(), dst.key.as_ref(), dst_owner.as_ref(), &mint_bytes, token.key.as_ref(),
        &amount.to_le_bytes(), &expiry.to_le_bytes()]).to_bytes();
    let public=[root,nf,field(&amount.to_be_bytes()),domain(state.key)?,
        field(&mint_bytes[..16]),field(&mint_bytes[16..]),field(&digest[..16]),field(&digest[16..])];
    let mut verify=Groth16Verifier::new(d[..64].try_into().unwrap(),d[64..192].try_into().unwrap(),
        d[192..256].try_into().unwrap(),&public,&UNSHIELD_KEY).map_err(|_|bad(5))?;
    verify.verify().map_err(|_|bad(5))?;
    s[680+free*32..712+free*32].copy_from_slice(&nf);
    drop(s);
    transfer(vault,dst,pa,token,amount,bump)?;
    if before.checked_sub(balance(vault,pinned,mint,&pool_auth)?)!=Some(amount) ||
        balance(dst,*dst.key,mint,&dst_owner)?.checked_sub(dst_before)!=Some(amount) {
        return Err(bad(6));
    }
    msg!("fixture Groth16 unshield finalized");
    Ok(())
}
