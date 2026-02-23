// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test} from "forge-std/Test.sol";
import {BADDAOFactory} from "../../contracts/factory/BADDAOFactory.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";
import {BADDAO} from "../../contracts/governance/BADDAO.sol";
import {BADGovernanceNFT} from "../../contracts/governance/BADGovernanceNFT.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";

/// @notice Tries to send ETH to the recipient but reverts
contract RejectETH {
    receive() external payable {
        revert("Rejecting ETH");
    }
}

/// @notice Helper to set up a single DAO for governance tests
contract GovernanceTestBase is Test {
    ProtocolFeeManager public feeManager;
    BADDAOFactory public factory;
    BADDAO public dao;
    BADGovernanceNFT public nft;
    TimelockController public timelock;

    address public protocolTreasury = address(0x100);
    address public globalAdmin = address(this);
    address public voter = address(0x300);
    address public recipient = address(0x400);
    address public recipient2 = address(0x500);
    address public recipient3 = address(0x600);

    receive() external payable {}

    function setUp() public virtual {
        feeManager = new ProtocolFeeManager(globalAdmin, protocolTreasury);
        factory = new BADDAOFactory(address(feeManager));

        address[] memory nobody = new address[](0);

        (address daoAddr, address nftAddr,) = factory.deployDAO(
            "BAD NFT", "BAD", 1, nobody, nobody, globalAdmin
        );

        dao = BADDAO(payable(daoAddr));
        nft = BADGovernanceNFT(nftAddr);

        // Mint NFT to voter, delegate to self
        vm.deal(voter, 1000 ether);
        vm.startPrank(voter);
        nft.mint{value: 1 ether}();
        nft.delegate(voter);
        vm.stopPrank();

        vm.roll(block.number + 1);

        // Fund DAO treasury
        vm.deal(address(dao), 1000 ether);
        vm.deal(recipient, 0);
        vm.deal(recipient2, 0);
        vm.deal(recipient3, 0);
    }

    function _propose(
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        string memory description
    ) internal returns (uint256 proposalId) {
        vm.prank(voter);
        proposalId = dao.propose(targets, values, calldatas, description);
    }

    function _passAndExecute(
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        string memory description
    ) internal {
        uint256 proposalId = _propose(targets, values, calldatas, description);
        vm.roll(block.number + dao.votingDelay() + 1);
        vm.prank(voter);
        dao.castVote(proposalId, 1);
        vm.roll(block.number + dao.votingPeriod() + 1);
        dao.execute(targets, values, calldatas, keccak256(bytes(description)));
    }
}

/// @title GovernanceMultiTargetTest
contract GovernanceMultiTargetTest is GovernanceTestBase {

    // ── Test 1: 3 targets, 2 with ETH, 1 zero ───────────────────────────────
    function test_MultiTarget_TwoETHOneZero_FeeApplied() public {
        address[] memory targets = new address[](3);
        targets[0] = recipient;
        targets[1] = recipient2;
        targets[2] = recipient3;

        uint256[] memory values = new uint256[](3);
        values[0] = 5 ether;
        values[1] = 10 ether;
        values[2] = 0;          // no fee

        bytes[] memory calldatas = new bytes[](3);
        calldatas[0] = "";
        calldatas[1] = "";
        calldatas[2] = "";

        uint256 protocolBefore = protocolTreasury.balance;

        _passAndExecute(targets, values, calldatas, "Multi: two ETH, one zero");

        // 2% of 5 ether = 0.10 ether
        // 2% of 10 ether = 0.20 ether
        // total fee = 0.30 ether
        assertEq(protocolTreasury.balance, protocolBefore + 0.30 ether, "Protocol fee sum wrong");
        assertEq(recipient.balance,  4.90 ether, "Recipient1 net wrong");
        assertEq(recipient2.balance, 9.80 ether, "Recipient2 net wrong");
        assertEq(recipient3.balance, 0,           "Zero-value recipient should get nothing");
    }

    // ── Test 2: All zero values — no fee charged ─────────────────────────────
    function test_MultiTarget_AllZeroValues_NoFee() public {
        address[] memory targets = new address[](2);
        targets[0] = recipient;
        targets[1] = recipient2;

        uint256[] memory values = new uint256[](2);
        values[0] = 0;
        values[1] = 0;

        bytes[] memory calldatas = new bytes[](2);
        calldatas[0] = "";
        calldatas[1] = "";

        uint256 protocolBefore = protocolTreasury.balance;

        _passAndExecute(targets, values, calldatas, "All zero values");

        assertEq(protocolTreasury.balance, protocolBefore, "No fee on zero-value proposals");
    }

    // ── Test 3: Mixed small & large including 1 wei ──────────────────────────
    function test_MultiTarget_MixedValues_NoRoundingExploit() public {
        address[] memory targets = new address[](3);
        targets[0] = recipient;
        targets[1] = recipient2;
        targets[2] = recipient3;

        uint256[] memory values = new uint256[](3);
        values[0] = 1;           // 1 wei: fee = 0, net = 1
        values[1] = 50 ether;    // large
        values[2] = 149;         // 149 * 200 / 10000 = 2 (rounding down)

        bytes[] memory calldatas = new bytes[](3);
        calldatas[0] = "";
        calldatas[1] = "";
        calldatas[2] = "";

        uint256 protocolBefore = protocolTreasury.balance;

        _passAndExecute(targets, values, calldatas, "Mixed values with 1 wei");

        uint256 fee1   = 0;                      // 1 * 200 / 10000 = 0
        uint256 fee2   = 1 ether;                // 2% of 50 ether
        uint256 fee3   = 2;                      // 149 * 200 / 10000 = 2

        assertEq(protocolTreasury.balance, protocolBefore + fee1 + fee2 + fee3, "Total fee mismatch");
        assertEq(recipient.balance,  1,                   "1 wei recipient");
        assertEq(recipient2.balance, 49 ether,            "Large payout net");
        assertEq(recipient3.balance, 147,                 "Small-amount net");
    }

    // ── Timelock bypass test ─────────────────────────────────────────────────
    // The factory restricts Timelock PROPOSER and EXECUTOR roles to the DAO only.
    // A direct call from a non-DAO address to schedule/execute on the Timelock must revert.
    function test_TimelockDirectBypass_Reverts() public {
        address attacker = address(0xBEEF);
        TimelockController tl = TimelockController(payable(dao.timelock()));

        // Attempt to schedule directly on Timelock
        address[] memory targets = new address[](1);
        targets[0] = recipient;
        uint256[] memory vals = new uint256[](1);
        vals[0] = 1 ether;
        bytes[] memory calls = new bytes[](1);
        calls[0] = "";

        vm.prank(attacker);
        vm.expectRevert();  // AccessControlUnauthorizedAccount
        tl.scheduleBatch(targets, vals, calls, bytes32(0), bytes32(0), 0);
    }

    // ── FeeDeducted event emitted ─────────────────────────────────────────────
    function test_FeeDeductedEvent_Emitted() public {
        address[] memory targets = new address[](1);
        targets[0] = recipient;
        uint256[] memory values = new uint256[](1);
        values[0] = 10 ether;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";

        uint256 proposalId = _propose(targets, values, calldatas, "Event test");
        vm.roll(block.number + dao.votingDelay() + 1);
        vm.prank(voter);
        dao.castVote(proposalId, 1);
        vm.roll(block.number + dao.votingPeriod() + 1);

        vm.expectEmit(true, true, false, true);
        emit BADDAO.FeeDeducted(protocolTreasury, 0.2 ether, recipient, 9.8 ether);
        dao.execute(targets, values, calldatas, keccak256(bytes("Event test")));
    }
}
