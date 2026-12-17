// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "../contracts/PoidhDemo.sol";

interface Vm { function prank(address) external; function deal(address,uint256) external; }
contract Caller { function create(PoidhDemo d) external payable { d.createSoloBounty{value: msg.value}("x","y"); } }

contract PoidhDemoTest {
    Vm vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
    function assertEq(uint256 a, uint256 b, string memory m) internal pure { require(a==b, m); }
    function assertEq(address a, address b, string memory m) internal pure { require(a==b, m); }
    function assertTrue(bool a, string memory m) internal pure { require(a, m); }

    function testLifecycle() public {
        PoidhDemo d = new PoidhDemo();
        address issuer = address(this); // tx.origin in forge test == default sender? use prank carefully below
        // forge: tx.origin is 0x1804...; prank sets msg.sender only, so origin check needs sender==origin.
        // Instead call from test contract would fail origin check; verify that, then use origin account.
        address origin = tx.origin;
        vm.deal(origin, 1 ether);
        vm.prank(origin);
        uint256 bid = d.createSoloBounty{value: 0.001 ether}("Demo bounty", "desc");
        assertEq(bid, 1, "bounty id");
        address claimant = address(0xCAFE);
        vm.prank(claimant);
        uint256 cid = d.createClaim(bid, "proof", "did it", "https://example.com/proof.png");
        assertEq(d.bountyClaims(bid, 0), cid, "bountyClaims walk");
        (uint256 id,,,,,, , bool acc) = d.claims(cid);
        assertEq(id, cid, "claims tuple id"); assertTrue(!acc, "not accepted yet");
        vm.prank(origin);
        d.acceptClaim(bid, cid);
        (,,,,,, , bool acc2) = d.claims(cid);
        assertTrue(acc2, "accepted");
        assertEq(d.nft().ownerOf(cid), origin, "NFT to issuer");
        assertEq(d.nft().balanceOf(origin), 1, "NFT balance");
        assertEq(d.pendingWithdrawals(claimant), 0.000975 ether, "payout minus 2.5% fee");
        uint256 before = claimant.balance;
        vm.prank(claimant); d.withdraw();
        assertEq(claimant.balance - before, 0.000975 ether, "withdraw amount");
        assertEq(d.pendingWithdrawals(claimant), 0, "pending cleared");
        // NFT transfer home
        PoidhDemoNFT nft = d.nft(); vm.prank(origin); nft.transferFrom(origin, claimant, cid);
        assertEq(d.nft().ownerOf(cid), claimant, "NFT transferred");
        issuer; // silence
    }
    function testOpenVoteAndContractRefusal() public {
        PoidhDemo d = new PoidhDemo();
        address origin = tx.origin; vm.deal(origin, 1 ether);
        vm.prank(origin);
        uint256 bid = d.createOpenBounty{value: 0.002 ether}("Open", "desc");
        vm.prank(address(0xBEEF));
        uint256 cid = d.createClaim(bid, "p", "d", "ipfs://x");
        vm.prank(origin); d.submitClaimForVote(bid, cid);
        vm.prank(origin); d.resolveVote(bid);
        assertEq(d.nft().ownerOf(cid), origin, "open NFT to issuer");
        Caller c = new Caller(); vm.deal(address(this), 1 ether);
        bool reverted; bytes memory err;
        try c.create{value: 0.001 ether}(d) { } catch (bytes memory e) { reverted = true; err = e; }
        assertTrue(reverted, "contract caller must revert");
        require(err.length >= 4 && bytes4(err) == PoidhDemo.ContractsCannotCreateBounties.selector, "wrong error");
    }
}
