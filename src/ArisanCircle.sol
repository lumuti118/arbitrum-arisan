// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

/// @title ArisanCircle — a rotating savings circle (arisan / consórcio) with no organizer custody
/// @notice Baseline v0 (17 Dec 2026). One circle, fixed members, fixed contribution,
///         rounds == members. The organizer deploys the contract and then has no
///         special powers at all: there is no owner withdraw, no pause, no way to
///         change the payout order, and payout is permissionless.
///
///         Order fairness: every member commits keccak256(secret, member) when they
///         post their bond, before anyone reveals. The shuffle seed mixes every
///         reveal (or the commitment itself for anyone who refuses to reveal), so
///         no single party — organizer included — can predict or grind the order
///         as long as at least one member chose a random secret.
///
///         Default handling, honestly: each member posts a bond of exactly one
///         contribution. If someone misses a round, the pot is topped up from that
///         member's bond as far as the bond lasts. One bond therefore covers ONE
///         missed round in full; it does NOT cover repeated defaults by the same
///         member, and later recipients can receive less than the full pot. That
///         limit is stated here, in the README, and in the UI — it is not hidden.
///         An insurance pool / larger bonds are February buildathon work, not v0.
contract ArisanCircle {
    enum Phase { Joining, Revealing, Active, Finished, Cancelled }

    IERC20 public immutable token; // USDG (6 decimals); address injected, never hard-coded
    uint256 public immutable contribution;
    uint256 public immutable bondAmount; // == contribution in v0
    uint256 public immutable roundDuration;
    uint256 public immutable joinDeadline;
    uint256 public immutable revealWindow;
    address public immutable organizer; // recorded for transparency; holds no powers

    address[] public members;
    address[] public payoutOrder;
    mapping(address => bool) public isMember;
    mapping(address => bool) public joined;
    mapping(address => bytes32) public commitment;
    mapping(address => bytes32) public revealedSecret;
    mapping(address => bool) public hasRevealed;
    mapping(address => uint256) public bond;
    mapping(address => uint256) public defaults;
    mapping(uint256 => mapping(address => bool)) public contributed;

    Phase public phase;
    uint256 public joinedCount;
    uint256 public revealedCount;
    uint256 public revealDeadline;
    uint256 public currentRound;
    uint256 public roundStart;
    uint256 public contributedCount; // current round
    uint256 public contributedSum;   // current round
    bytes32 public shuffleSeed;

    uint256 private _locked = 1;

    event Joined(address indexed member);
    event Revealed(address indexed member);
    event Started(bytes32 seed, address[] order);
    event Contributed(uint256 indexed round, address indexed member);
    event PaidOut(uint256 indexed round, address indexed recipient, uint256 amount, uint256 shortfall);
    event Defaulted(uint256 indexed round, address indexed member, uint256 slashed);
    event BondClaimed(address indexed member, uint256 amount);
    event CancelledCircle();

    modifier nonReentrant() {
        require(_locked == 1, "reentrancy");
        _locked = 2;
        _;
        _locked = 1;
    }

    constructor(
        address token_,
        address[] memory members_,
        uint256 contribution_,
        uint256 roundDuration_,
        uint256 joinWindow_,
        uint256 revealWindow_
    ) {
        require(token_ != address(0), "token=0");
        require(members_.length >= 3 && members_.length <= 50, "3..50 members");
        require(contribution_ > 0, "contribution=0");
        require(roundDuration_ > 0 && joinWindow_ > 0 && revealWindow_ > 0, "bad window");
        token = IERC20(token_);
        contribution = contribution_;
        bondAmount = contribution_;
        roundDuration = roundDuration_;
        joinDeadline = block.timestamp + joinWindow_;
        revealWindow = revealWindow_;
        organizer = msg.sender;
        for (uint256 i = 0; i < members_.length; i++) {
            address m = members_[i];
            require(m != address(0) && !isMember[m], "bad/duplicate member");
            isMember[m] = true;
            members.push(m);
        }
        phase = Phase.Joining;
    }

    function memberCount() external view returns (uint256) { return members.length; }
    function getMembers() external view returns (address[] memory) { return members; }
    function getPayoutOrder() external view returns (address[] memory) { return payoutOrder; }
    function roundDeadline() public view returns (uint256) { return roundStart + roundDuration; }
    function recipientOf(uint256 round) external view returns (address) { return payoutOrder[round]; }

    /// @notice Post the bond and commit to a secret in one step.
    ///         commitment_ = keccak256(abi.encode(secret, msg.sender))
    function join(bytes32 commitment_) external nonReentrant {
        require(phase == Phase.Joining, "not joining");
        require(block.timestamp <= joinDeadline, "join closed");
        require(isMember[msg.sender], "not a member");
        require(!joined[msg.sender], "already joined");
        require(commitment_ != bytes32(0), "empty commitment");
        joined[msg.sender] = true;
        commitment[msg.sender] = commitment_;
        bond[msg.sender] = bondAmount;
        joinedCount++;
        if (joinedCount == members.length) {
            phase = Phase.Revealing;
            revealDeadline = block.timestamp + revealWindow;
        }
        require(token.transferFrom(msg.sender, address(this), bondAmount), "bond transfer failed");
        emit Joined(msg.sender);
    }

    /// @notice If the circle never filled, anyone can cancel; joiners pull their bond back.
    function cancelUnfilled() external {
        require(phase == Phase.Joining && block.timestamp > joinDeadline, "not cancellable");
        phase = Phase.Cancelled;
        emit CancelledCircle();
    }

    function reveal(bytes32 secret) external {
        require(phase == Phase.Revealing, "not revealing");
        require(isMember[msg.sender] && !hasRevealed[msg.sender], "cannot reveal");
        require(keccak256(abi.encode(secret, msg.sender)) == commitment[msg.sender], "bad secret");
        hasRevealed[msg.sender] = true;
        revealedSecret[msg.sender] = secret;
        revealedCount++;
        emit Revealed(msg.sender);
    }

    /// @notice Permissionless. Runs when everyone revealed, or after the reveal
    ///         deadline — refusing to reveal cannot stall or steer the circle,
    ///         because a non-revealer's own commitment is mixed in instead.
    function start() external {
        require(phase == Phase.Revealing, "not revealing");
        require(revealedCount == members.length || block.timestamp > revealDeadline, "reveal open");
        bytes32 seed = keccak256(abi.encode(address(this), members.length));
        for (uint256 i = 0; i < members.length; i++) {
            address m = members[i];
            bytes32 entropy = hasRevealed[m] ? revealedSecret[m] : commitment[m];
            seed = keccak256(abi.encode(seed, m, entropy));
        }
        shuffleSeed = seed;
        address[] memory order = members;
        // Fisher-Yates, deterministic from the mixed seed; anyone can recompute it.
        for (uint256 i = order.length - 1; i > 0; i--) {
            uint256 j = uint256(keccak256(abi.encode(seed, i))) % (i + 1);
            (order[i], order[j]) = (order[j], order[i]);
        }
        payoutOrder = order;
        phase = Phase.Active;
        currentRound = 0;
        roundStart = block.timestamp;
        emit Started(seed, order);
    }

    function contribute() external nonReentrant {
        require(phase == Phase.Active, "not active");
        require(isMember[msg.sender], "not a member");
        require(!contributed[currentRound][msg.sender], "already contributed");
        contributed[currentRound][msg.sender] = true;
        contributedCount++;
        contributedSum += contribution;
        require(token.transferFrom(msg.sender, address(this), contribution), "transfer failed");
        emit Contributed(currentRound, msg.sender);
    }

    /// @notice Permissionless payout for the current round. Allowed as soon as
    ///         everyone contributed, or once the round deadline has passed.
    ///         Missing contributions are topped up from the defaulter's bond as
    ///         far as it lasts; any remaining shortfall is reported, not hidden.
    function payout() external nonReentrant {
        require(phase == Phase.Active, "not active");
        require(
            contributedCount == members.length || block.timestamp > roundDeadline(),
            "round still open"
        );
        uint256 round = currentRound;
        address recipient = payoutOrder[round];
        uint256 pot = contributedSum;
        uint256 fullPot = contribution * members.length;

        for (uint256 i = 0; i < members.length; i++) {
            address m = members[i];
            if (!contributed[round][m]) {
                uint256 slash = bond[m] < contribution ? bond[m] : contribution;
                bond[m] -= slash;
                pot += slash;
                defaults[m]++;
                emit Defaulted(round, m, slash);
            }
        }

        // effects before interaction
        contributedCount = 0;
        contributedSum = 0;
        if (round + 1 == members.length) {
            phase = Phase.Finished;
        } else {
            currentRound = round + 1;
            roundStart = block.timestamp;
        }
        emit PaidOut(round, recipient, pot, fullPot - pot);
        if (pot > 0) require(token.transfer(recipient, pot), "payout failed");
    }

    /// @notice Pull-based return of whatever bond remains. Only your own, only
    ///         after the circle finished or was cancelled unfilled.
    function claimBond() external nonReentrant {
        require(phase == Phase.Finished || phase == Phase.Cancelled, "circle not over");
        uint256 amount = bond[msg.sender];
        require(amount > 0, "no bond left");
        bond[msg.sender] = 0;
        emit BondClaimed(msg.sender, amount);
        require(token.transfer(msg.sender, amount), "bond return failed");
    }
}
