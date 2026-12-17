#!/usr/bin/env bash
# Local anvil lifecycle for PoidhDemo (Base Sepolia demo contract). No real funds.
set -euo pipefail
export PATH="$HOME/.foundry/bin:$PATH"
cd "$(dirname "$0")"
PORT=18545; RPC="http://127.0.0.1:$PORT"
anvil --port $PORT --silent & ANVIL_PID=$!
trap 'kill $ANVIL_PID 2>/dev/null || true' EXIT
sleep 2
# anvil default accounts (well-known test keys, never use on mainnet)
K0=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
K1=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
A0=$(cast wallet address --private-key $K0); A1=$(cast wallet address --private-key $K1)
echo "issuer=$A0 claimant=$A1"
DEMO=$(forge create contracts/PoidhDemo.sol:PoidhDemo --rpc-url $RPC --private-key $K0 --broadcast --json | python3 -c "import json,sys;print(json.load(sys.stdin)['deployedTo'])")
echo "PoidhDemo=$DEMO"
NFT=$(cast call $DEMO "nft()(address)" --rpc-url $RPC); echo "NFT=$NFT"
cast send $DEMO "createSoloBounty(string,string)" "Demo bounty" "testnet lifecycle" --value 0.001ether --private-key $K0 --rpc-url $RPC >/dev/null; echo "created bounty 1"
cast send $DEMO "createClaim(uint256,string,string,string)" 1 "proof" "did it" "https://example.com/proof.png" --private-key $K1 --rpc-url $RPC >/dev/null; echo "created claim 1"
echo "bountyClaims(1,0)=$(cast call $DEMO 'bountyClaims(uint256,uint256)(uint256)' 1 0 --rpc-url $RPC)"
cast send $DEMO "acceptClaim(uint256,uint256)" 1 1 --private-key $K0 --rpc-url $RPC >/dev/null; echo "accepted"
echo "ownerOf(1)=$(cast call $NFT 'ownerOf(uint256)(address)' 1 --rpc-url $RPC) (expect issuer)"
echo "pendingWithdrawals(claimant)=$(cast call $DEMO 'pendingWithdrawals(address)(uint256)' $A1 --rpc-url $RPC) (expect 975000000000000)"
cast send $DEMO "withdraw()" --private-key $K1 --rpc-url $RPC >/dev/null; echo "withdrew"
echo "pending after=$(cast call $DEMO 'pendingWithdrawals(address)(uint256)' $A1 --rpc-url $RPC)"
echo "ALL DEMO LIFECYCLE CHECKS DONE"
