# poidh for Smart Wallets

Non-custodial smart-wallet frontend for [poidh](https://poidh.xyz) on Base, built for
[poidh bounty #1608](https://poidh.xyz/base/bounty/1608). **AI-assisted** (built with an AI
agent, human-reviewed before submission). MIT-style open source; no backend, no new contracts,
unmodified PoidhV3 `0x5555Fa783936C260f77385b4E153B9725feF1719`, claim NFT
`0x27E117Cc9A8DA363442e7Bd0618939E3EEEACF6A`.

## The problem
PoidhV3 enforces `msg.sender == tx.origin` and reverts contract issuers
(`ContractsCannotCreateBounties`). A Safe / ERC-4337 account therefore cannot issue directly,
and no frontend can change that without an intermediary key.

## Architecture — one address, no intermediary keys
1. **Paste draft URL** `poidh.xyz/d/<cid>` → resolved via `https://poidh.xyz/d/<cid>/data`,
   IPFS gateway fallback (`ipfs.io`, `dweb.link`). Title/description/amount/solo-open editable.
2. **Connect (EIP-1193)** → `eth_getCode` classification before any signature:
   - `0xef0100…` = **EIP-7702 smart account** → issues directly, NFT minted to it.
   - empty = plain EOA → works, upgradeable to 7702 in-wallet at the same address.
   - other code = **Safe / ERC-4337 contract wallet** → app refuses direct create (it would
     revert) and exports a **Safe Transaction Builder JSON batch** funding the user's *own*
     7702 address. That address issues/manages; the NFT then moves into the Safe via
     `transferFrom` (no receiver hook needed). No new key ever exists.
3. **Create/fund**: `createSoloBounty(string,string)` / `createOpenBounty(string,string)`
   payable, calldata shown, `eth_call` simulation attempted first.
4. **Manage**: claims read on-chain by walking `bountyClaims(bountyId,i)` until revert, then
   `claims(claimId)` (public /data claim ids are global, not on-chain ids).
   `acceptClaim(bountyId,claimId)` (solo), `submitClaimForVote(bountyId,claimId)` +
   `resolveVote(bountyId)` (open). Signatures verified against public poidh skill/audit sources.
5. **NFT home**: `ownerOf` checked before `transferFrom` to the destination smart wallet.

## Supported wallets
EIP-7702 smart accounts (direct), EOAs, Safe (via batch export + `manifest.json` Safe App
manifest), other ERC-4337 wallets (same batch route).

## Trust assumptions / limitations
- Zero backend, zero custody, zero new contracts; user signs everything in their own wallet.
- The Safe route requires the user to already control a 7702-capable address; funds move
  Safe → own 7702 address → bounty, and the NFT moves back. Extra steps vs. a custodial
  operator, deliberately: no ephemeral key can be lost or left holding the NFT.
- `eth_call` simulation cannot set `tx.origin`, so PoidhV3's origin check can make simulation
  revert even when the real transaction would succeed (observed, see PROOF.md). The app shows
  the simulation result honestly rather than hiding it.
- Open-bounty voting inherits poidh's own vote rules (2-day period, contributor-weighted).

## Setup / testing
Static site: open `index.html` or serve the folder (`python3 -m http.server`). Only dependency
is ethers v6 via CDN. Headless verification steps and results: see `PROOF.md`.

## Honest proof limits
No live mainnet lifecycle has been run yet (that spends real ETH on a test bounty).
Verified headless against live Base + poidh APIs only — see PROOF.md. A real end-to-end run
(create → claim → accept → NFT in smart wallet) is the remaining step before claiming full proof.

## Base Sepolia testnet demo (demo contract — NOT poidh)
poidh is not deployed on Base Sepolia (verified: PoidhV3/NFT addresses have 0 bytes of code
there), so a testnet lifecycle needs a stand-in. `contracts/PoidhDemo.sol` is a minimal,
clearly-labeled **demo** contract implementing the interface this frontend calls
(`createSoloBounty`/`createOpenBounty`, `createClaim`, `acceptClaim`, `submitClaimForVote`,
`resolveVote`, `bountyClaims`/`claims`, `pendingWithdrawals`/`withdraw`), including the
`msg.sender == tx.origin` issuer check (`ContractsCannotCreateBounties`), 2.5% fee,
pull-payment payout, and NFT mint to the issuer on accept. It is **not** the poidh
protocol and must never hold real value. `demo.html` is the same flow pointed at Base
Sepolia (84532); its `DEMO_CONTRACT` constant is a placeholder until deployed.

Verified locally (2026-12-17): `forge test` 2/2 pass (solo lifecycle, open vote flow,
contract-caller refusal with the exact error selector); `bash demo-proof.sh` runs the full
create → claim → accept → NFT-to-issuer → withdraw lifecycle on a local anvil.

Deploy to Base Sepolia once you have test ETH (faucet), then set `DEMO_CONTRACT` in
`demo.html` to the deployed address:
```bash
forge create contracts/PoidhDemo.sol:PoidhDemo \
  --rpc-url https://sepolia.base.org --private-key $TESTNET_PRIVATE_KEY --broadcast
```
Never use a mainnet key for this. Demo simplifications vs. real poidh: open-bounty vote
resolves immediately by the issuer (no contributor-weighted period), NFT transfer is
owner-only, no contribution/cancel flows.
