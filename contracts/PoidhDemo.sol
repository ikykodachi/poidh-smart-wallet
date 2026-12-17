// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title PoidhDemo — DEMO ONLY, NOT the poidh protocol
/// @notice Minimal testnet stand-in implementing the interface surface that
///         the One Address frontend calls, so the full lifecycle can be
///         exercised on Base Sepolia (84532) where poidh itself is not
///         deployed. This is NOT poidh, holds no real value, and must never
///         be used on mainnet. Mirrors PoidhV3 behaviours that matter to
///         the frontend: msg.sender == tx.origin issuer check, 2.5% fee,
///         pull-payment withdrawals, NFT minted to the issuer on accept.

contract PoidhDemoNFT {
    string public name = "PoidhDemo Claim (TESTNET DEMO)";
    string public symbol = "DEMOCLAIM";
    address public immutable minter;
    mapping(uint256 => address) private _owners;
    mapping(address => uint256) private _balances;
    mapping(uint256 => string) private _uris;
    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);

    constructor(address minter_) { minter = minter_; }

    function mint(address to, uint256 tokenId, string calldata uri) external {
        require(msg.sender == minter, "only demo core");
        require(_owners[tokenId] == address(0), "already minted");
        _owners[tokenId] = to;
        _balances[to] += 1;
        _uris[tokenId] = uri;
        emit Transfer(address(0), to, tokenId);
    }
    function ownerOf(uint256 tokenId) external view returns (address) {
        address o = _owners[tokenId];
        require(o != address(0), "nonexistent token");
        return o;
    }
    function balanceOf(address owner) external view returns (uint256) { return _balances[owner]; }
    function tokenURI(uint256 tokenId) external view returns (string memory) { return _uris[tokenId]; }
    function transferFrom(address from, address to, uint256 tokenId) external {
        require(_owners[tokenId] == from, "not owner");
        require(msg.sender == from, "not authorised (demo: owner only)");
        require(to != address(0), "zero address");
        _owners[tokenId] = to;
        _balances[from] -= 1;
        _balances[to] += 1;
        emit Transfer(from, to, tokenId);
    }
}

contract PoidhDemo {
    error ContractsCannotCreateBounties();
    error NotIssuer();
    error BountyNotFound();
    error ClaimNotFound();
    error AlreadyResolved();
    error AmountTooSmall();
    error NothingToWithdraw();

    uint256 public constant MIN_BOUNTY = 0.001 ether;
    uint256 public constant FEE_BPS = 250; // 2.5%

    struct Bounty {
        uint256 id; address issuer; string name; string description;
        uint256 amount; bool isOpen; bool resolved; uint256 voteClaimId; bool voting;
    }
    struct Claim {
        uint256 id; address issuer; uint256 bountyId; address bountyIssuer;
        string name; string description; uint256 createdAt; bool accepted;
    }

    PoidhDemoNFT public immutable nft;
    uint256 public nextBountyId = 1;
    uint256 public nextClaimId = 1;
    mapping(uint256 => Bounty) private _bounties;
    mapping(uint256 => Claim) private _claims;
    mapping(uint256 => uint256[]) private _bountyClaimIds;
    mapping(uint256 => string) private _claimUris;
    mapping(address => uint256) public pendingWithdrawals;
    address public immutable feeRecipient;

    event BountyCreated(uint256 indexed bountyId, address indexed issuer, uint256 amount, bool isOpen);
    event ClaimCreated(uint256 indexed claimId, uint256 indexed bountyId, address indexed issuer);
    event ClaimAccepted(uint256 indexed bountyId, uint256 indexed claimId);
    event VoteStarted(uint256 indexed bountyId, uint256 indexed claimId);
    event Withdrawn(address indexed account, uint256 amount);

    constructor() {
        feeRecipient = msg.sender;
        nft = new PoidhDemoNFT(address(this));
    }

    modifier onlyOrigin() {
        if (msg.sender != tx.origin) revert ContractsCannotCreateBounties();
        _;
    }

    function createSoloBounty(string calldata name_, string calldata description_)
        external payable onlyOrigin returns (uint256) { return _create(name_, description_, false); }
    function createOpenBounty(string calldata name_, string calldata description_)
        external payable onlyOrigin returns (uint256) { return _create(name_, description_, true); }

    function _create(string calldata name_, string calldata description_, bool isOpen) internal returns (uint256 id) {
        if (msg.value < MIN_BOUNTY) revert AmountTooSmall();
        id = nextBountyId++;
        _bounties[id] = Bounty(id, msg.sender, name_, description_, msg.value, isOpen, false, 0, false);
        emit BountyCreated(id, msg.sender, msg.value, isOpen);
    }

    function createClaim(uint256 bountyId, string calldata name_, string calldata description_, string calldata uri)
        external returns (uint256 id) {
        Bounty storage b = _bounties[bountyId];
        if (b.issuer == address(0)) revert BountyNotFound();
        if (b.resolved) revert AlreadyResolved();
        id = nextClaimId++;
        _claims[id] = Claim(id, msg.sender, bountyId, b.issuer, name_, description_, block.timestamp, false);
        _bountyClaimIds[bountyId].push(id);
        _claimUris[id] = uri;
        emit ClaimCreated(id, bountyId, msg.sender);
    }

    function acceptClaim(uint256 bountyId, uint256 claimId) external onlyOrigin {
        Bounty storage b = _bounties[bountyId];
        if (b.issuer == address(0)) revert BountyNotFound();
        if (msg.sender != b.issuer) revert NotIssuer();
        _accept(b, claimId);
    }

    function submitClaimForVote(uint256 bountyId, uint256 claimId) external onlyOrigin {
        Bounty storage b = _bounties[bountyId];
        if (b.issuer == address(0)) revert BountyNotFound();
        if (msg.sender != b.issuer) revert NotIssuer();
        if (b.resolved) revert AlreadyResolved();
        if (_claims[claimId].bountyId != bountyId) revert ClaimNotFound();
        b.voting = true;
        b.voteClaimId = claimId;
        emit VoteStarted(bountyId, claimId);
    }

    /// @notice Demo simplification: issuer resolves immediately (real poidh
    ///         open bounties use a contributor-weighted vote period).
    function resolveVote(uint256 bountyId) external onlyOrigin {
        Bounty storage b = _bounties[bountyId];
        if (b.issuer == address(0)) revert BountyNotFound();
        if (msg.sender != b.issuer) revert NotIssuer();
        if (!b.voting) revert ClaimNotFound();
        _accept(b, b.voteClaimId);
    }

    function _accept(Bounty storage b, uint256 claimId) internal {
        if (b.resolved) revert AlreadyResolved();
        Claim storage c = _claims[claimId];
        if (c.bountyId != b.id) revert ClaimNotFound();
        b.resolved = true;
        c.accepted = true;
        uint256 fee = (b.amount * FEE_BPS) / 10_000;
        pendingWithdrawals[c.issuer] += b.amount - fee;
        pendingWithdrawals[feeRecipient] += fee;
        nft.mint(b.issuer, claimId, _claimUris[claimId]);
        emit ClaimAccepted(b.id, claimId);
    }

    function bountyClaims(uint256 bountyId, uint256 index) external view returns (uint256) {
        return _bountyClaimIds[bountyId][index]; // reverts out of bounds, like the real getter walk
    }

    function claims(uint256 claimId) external view returns (
        uint256 id, address issuer, uint256 bountyId, address bountyIssuer,
        string memory name_, string memory description_, uint256 createdAt, bool accepted
    ) {
        Claim storage c = _claims[claimId];
        return (c.id, c.issuer, c.bountyId, c.bountyIssuer, c.name, c.description, c.createdAt, c.accepted);
    }

    function withdraw() external {
        uint256 amount = pendingWithdrawals[msg.sender];
        if (amount == 0) revert NothingToWithdraw();
        pendingWithdrawals[msg.sender] = 0;
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");
        emit Withdrawn(msg.sender, amount);
    }
}
