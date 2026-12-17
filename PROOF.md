# Headless verification (2026-12-17, live Base RPC https://mainnet.base.org)

Actually run at build time; no wallet signing, no spending, nothing submitted.

1. **Draft fetch** — `GET https://poidh.xyz/d/bafkreibk5inddzrd6obxrrc4jlih3icpdsoperai7w3a2upak72fhjkgkm/data`
   → HTTP 200, `{"type":"poidh-bounty-draft","title":"Visualize the global Base economy",...}`.
2. **Bytecode classification** (`eth_getCode`):
   - Bounty #1608 issuer `0x07bd…b278`: 23 bytes, prefix `0xef010061` → **EIP-7702 smart account**
     (the bounty issuer itself is a 7702 account — direct issuance is the native path).
   - PoidhV3 `0x5555…1719`: 19,683 bytes, `0x60806040` → contract wallet class.
   - USDC proxy `0x8335…2913`: 1,852 bytes → contract wallet class.
3. **Calldata encoding** — `createOpenBounty("Visualize the global Base economy","test")`
   selector `0x8c1d93c5`, 228 bytes calldata, encoded with ethers v6 Interface.
4. **eth_call simulation** of that create (from issuer, 0.001 ETH value): **reverted,
   "missing revert data"** — expected limit: `eth_call` cannot set `tx.origin`, and PoidhV3
   checks `msg.sender == tx.origin`. Simulation is therefore advisory only; documented in README.
5. **On-chain claims walk** for bounty 622 (this bounty's on-chain id):
   `bountyClaims(622,i)` → claim ids 5439, 5440, 5442, 5446 (all `accepted=false`),
   walk stops cleanly at index 4 (out-of-bounds revert). Confirms manage-section reads work
   against live state and on-chain claim ids differ from global /data ids.
6. **Screenshot**: no headless browser available in build environment, so
   `claim-screenshot.svg` is a clearly-labeled mock. Replace with a real screenshot of the
   deployed app before submitting the claim.

## Not yet done
- No mainnet lifecycle (create → claim → accept → NFT delivery) — requires spending real ETH.
- Not deployed publicly yet; not pushed to GitHub; no poidh claim submitted.

## Fork lifecycle proof

Run 2026-12-17 on a local anvil fork of Base (fork block 71527717, chain 8453,
`anvil --fork-url https://base-rpc.publicnode.com`). Reproduce with
`bash fork-proof.sh` (foundry + python3). **Fork-local only: no real funds,
tx hashes below exist only on the fork, not Base mainnet.** This proves the
contract interaction path our frontend uses; it is not a mainnet lifecycle.

Setup: issuer = anvil account `0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266`
with EIP-7702 designator set via `anvil_setCode`
(`0xef010027e117cc9a8da363442e7bd0618939e3eeeacf6a`, verified via eth_getCode);
claimant = anvil account `0x70997970C51812dc3A010C7d01b50e0d17dc79C8`.
PoidhV3 `0x5555Fa783936C260f77385b4E153B9725feF1719`,
NFT `0x27E117Cc9A8DA363442e7Bd0618939E3EEEACF6A`.

| Step | Result |
|---|---|
| `createSoloBounty(string,string)` 0.001 ETH from 7702 issuer | ✅ tx `0xdda2917b9a5dd7ffedd81508b653b406ee58f3416a1ad489b72e4d09f52bbf83`, bountyId 624 |
| `createClaim(uint256,string,string,string)` by claimant | ✅ tx `0x8a1269510560c529f371b372d44af97310c5e430ed70317af7bdb095e5c2519b`, claimId 5460 |
| `acceptClaim(624,5460)` by 7702 issuer | ✅ tx `0x56ccb225185d851879708bde3621f5ddfd13f6078a2bca8605ed62153fc629cd`, status 0x1 |
| Claim accepted flag | ✅ `claims(5460).accepted == true` |
| NFT delivery | ✅ Transfer log PoidhV3 → issuer, tokenId 5460; `ownerOf(5460) == issuer` (the 7702 account); `balanceOf(issuer) == 1` |
| Claimant payout (pull-payment) | ✅ `pendingWithdrawals(claimant) == 0.000975 ETH` (0.001 − 2.5% fee); `withdraw()` tx `0x0e29ec21b86abb6c3f3069f1a6498045aa707a2de8f0a81ae7ca1d08d271add4`, pending → 0 |
| Contract-wallet refusal | ✅ minimal contract caller `0xe7e115f85e63baa033e4bea0819290fb55b5e307` calling createSoloBounty reverts `ContractsCannotCreateBounties` (`0x4b087ad8`) — confirms Safe/4337 cannot issue directly, hence our batch route |

Caller contract source (bytecode embedded in fork-proof.sh):
`contract Caller { function tryCreate(address p) external payable { IPoidh(p).createSoloBounty{value: msg.value}("contract attempt","should revert"); } }`

Honest limits: 7702 delegation was simulated with anvil_setCode (delegate =
NFT contract address; no real wallet delegation or signature), amounts/accounts
are anvil defaults, and fork state diverges from mainnet after the fork block.
A real mainnet lifecycle with a delegated wallet remains the stronger proof.

## Base Sepolia testnet demo (live, 2026-12-17)
Demo contract (NOT poidh protocol; poidh has no Base Sepolia deployment): 0xF8702F069F6138034f4BF8140E68A02161A8B7d7, NFT 0xB05Dd4C0F6a58d7A3d18eaBb40d6F877fb032671. Demo page: https://ikykodachi.github.io/poidh-smart-wallet/demo.html
- Deploy tx 0x079937bb4f32b3be776abdce7922d8d404619117b9efb95033be42f8f5cf9517
- createSoloBounty 0.001 test ETH tx 0x7be27a4b1fca3705fd84ad91898fa49489312976cfed802d99144f7a678e9cae (bounty 1)
- createClaim tx 0x1290548e0703d5af7d70841944c01a1dc09fbb9a41d63319a70a4e88b1df3c1d (claim 1)
- acceptClaim tx 0xd025b1a3e44d9d1c0c0f7cd1ea8c42a6a0744ac27415e9def0509fae4eb2a548; claims(1).accepted=true; NFT ownerOf(1)=issuer 0x83279Bc0C79a13c4D4f533557e000AD3AC5b4037
