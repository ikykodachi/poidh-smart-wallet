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
