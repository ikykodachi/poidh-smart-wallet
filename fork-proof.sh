#!/usr/bin/env bash
# Fork lifecycle proof for poidh smart-wallet frontend (bounty #1608).
# No real funds: runs against a local anvil fork of Base.
# Requires: foundry (anvil/cast), python3, internet for fork RPC.
set -u
export PATH="$HOME/.foundry/bin:$PATH"
RPC=http://127.0.0.1:8547
POIDH=0x5555Fa783936C260f77385b4E153B9725feF1719
NFT=0x27E117Cc9A8DA363442e7Bd0618939E3EEEACF6A
# anvil default accounts (public test keys, fork only)
ISSUER=0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266
ISSUER_PK=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
CLAIMANT=0x70997970C51812dc3A010C7d01b50e0d17dc79C8
CLAIMANT_PK=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d

anvil --fork-url https://base-rpc.publicnode.com --port 8547 > /tmp/anvil-fork.log 2>&1 &
ANVIL_PID=$!
trap 'kill $ANVIL_PID 2>/dev/null' EXIT
sleep 8
echo "fork block: $(cast block-number --rpc-url $RPC) chain: $(cast chain-id --rpc-url $RPC)"

# Simulate EIP-7702 delegation on issuer: code = 0xef0100 + delegate (NFT contract addr)
cast rpc anvil_setCode $ISSUER 0xef010027e117cc9a8da363442e7bd0618939e3eeeacf6a --rpc-url $RPC
echo "issuer code: $(cast code $ISSUER --rpc-url $RPC)"

# Create solo bounty 0.001 ETH from 7702 issuer
TX=$(cast send $POIDH "createSoloBounty(string,string)" "Fork proof bounty" "Lifecycle proof on Base fork" --value 0.001ether --private-key $ISSUER_PK --rpc-url $RPC --json | python3 -c "import json,sys;print(json.load(sys.stdin)['transactionHash'])")
echo "create tx: $TX"
BID=$(cast receipt $TX --rpc-url $RPC --json | python3 -c "
import json,sys
r=json.load(sys.stdin)
for l in r['logs']:
    if l['address'].lower()=='$POIDH'.lower() and len(l['topics'])>=2:
        print(int(l['topics'][1],16)); break")
echo "bountyId: $BID"

# Claimant submits claim
CBAL_BEFORE=$(cast balance $CLAIMANT --rpc-url $RPC)
TX2=$(cast send $POIDH "createClaim(uint256,string,string,string)" $BID "Fork claim" "Proof claim" "https://example.com/proof.png" --private-key $CLAIMANT_PK --rpc-url $RPC --json | python3 -c "import json,sys;print(json.load(sys.stdin)['transactionHash'])")
echo "claim tx: $TX2"
CID=$(cast call $POIDH "bountyClaims(uint256,uint256)(uint256)" $BID 0 --rpc-url $RPC)
echo "claimId: $CID"

# Issuer accepts
TX3=$(cast send $POIDH "acceptClaim(uint256,uint256)" $BID $CID --private-key $ISSUER_PK --rpc-url $RPC --json | python3 -c "import json,sys;print(json.load(sys.stdin)['transactionHash'])")
echo "accept tx: $TX3"
cast receipt $TX3 --rpc-url $RPC --json > /tmp/accept-receipt.json
python3 - <<PY
import json
r=json.load(open('/tmp/accept-receipt.json'))
print('accept status:', r['status'])
for l in r['logs']:
    print('log', l['address'], l['topics'])
PY
echo "claim record: $(cast call $POIDH 'claims(uint256)(uint256,address,uint256,address,string,string,uint256,bool)' $CID --rpc-url $RPC)"
echo "issuer NFT balance: $(cast call $NFT 'balanceOf(address)(uint256)' $ISSUER --rpc-url $RPC)"
echo "claimant balance before: $CBAL_BEFORE after: $(cast balance $CLAIMANT --rpc-url $RPC)"
# pull-payment check (may revert if none / different name)
cast call $POIDH "pendingWithdrawals(address)(uint256)" $CLAIMANT --rpc-url $RPC || echo "pendingWithdrawals: n/a"
echo "NFT ownerOf($CID): $(cast call $NFT 'ownerOf(uint256)(address)' $CID --rpc-url $RPC)"
# claimant withdraws pull-payment
TX4=$(cast send $POIDH "withdraw()" --private-key $CLAIMANT_PK --rpc-url $RPC --json 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['transactionHash'])" || echo FAILED)
echo "withdraw tx: $TX4"
echo "pending after withdraw: $(cast call $POIDH 'pendingWithdrawals(address)(uint256)' $CLAIMANT --rpc-url $RPC)"
echo "claimant balance final: $(cast balance $CLAIMANT --rpc-url $RPC)"
# contract-wallet refusal: eth_call create from a contract address (NFT contract as sender)
echo "contract-sender create simulation:"
# deploy minimal contract caller (bytecode from Caller.sol in README/PROOF) and try create via it
CALLER=$(cast send --private-key $ISSUER_PK --rpc-url $RPC --json --create 0x6080604052348015600e575f5ffd5b5061023a8061001c5f395ff3fe60806040526004361061001d575f3560e01c80631e2a457114610021575b5f5ffd5b61003b60048036038101906100369190610104565b61003d565b005b8073ffffffffffffffffffffffffffffffffffffffff1663d4ea4227346040518263ffffffff1660e01b8152600401610075906101d3565b5f604051808303818588803b15801561008c575f5ffd5b505af115801561009e573d5f5f3e3d5ffd5b505050505050565b5f5ffd5b5f73ffffffffffffffffffffffffffffffffffffffff82169050919050565b5f6100d3826100aa565b9050919050565b6100e3816100c9565b81146100ed575f5ffd5b50565b5f813590506100fe816100da565b92915050565b5f60208284031215610119576101186100a6565b5b5f610126848285016100f0565b91505092915050565b5f82825260208201905092915050565b7f636f6e747261637420617474656d7074000000000000000000000000000000005f82015250565b5f61017360108361012f565b915061017e8261013f565b602082019050919050565b7f73686f756c6420726576657274000000000000000000000000000000000000005f82015250565b5f6101bd600d8361012f565b91506101c882610189565b602082019050919050565b5f6040820190508181035f8301526101ea81610167565b905081810360208301526101fd816101b1565b905091905056fea2646970667358221220d72da248410b51cd43400d2d461eb9f1f95c9df750b68058a9bf9a722f7bf0db64736f6c63430008270033 | python3 -c "import json,sys;print(json.load(sys.stdin)['contractAddress'])")
echo "caller contract: $CALLER"
cast send $CALLER "tryCreate(address)" $POIDH --value 0.001ether --private-key $ISSUER_PK --rpc-url $RPC || true
