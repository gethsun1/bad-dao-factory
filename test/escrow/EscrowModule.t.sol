// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test} from "forge-std/Test.sol";
import {EscrowModule} from "../../contracts/escrow/EscrowModule.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";

/// @notice Attacker trying reentrancy on releaseEscrow
contract MaliciousRecipient {
    EscrowModule public escrow;
    uint256 public proposalIdToAttack;
    uint256 public attackCount;

    constructor(EscrowModule _escrow) {
        escrow = _escrow;
    }

    function setAttack(uint256 _id) external {
        proposalIdToAttack = _id;
    }

    receive() external payable {
        if (attackCount < 1) {
            attackCount++;
            escrow.releaseEscrow(proposalIdToAttack);
        }
    }
}

contract EscrowModuleTest is Test {
    ProtocolFeeManager public feeManager;
    EscrowModule public escrow;

    address public protocolTreasury = address(0x100);
    address public daoOwner = address(0x200);
    address public recipient = address(0x300);

    function setUp() public {
        vm.prank(daoOwner);
        feeManager = new ProtocolFeeManager(daoOwner, protocolTreasury);

        escrow = new EscrowModule(address(feeManager));
        vm.deal(address(escrow), 100 ether);
    }

    // --- Create & Release ---
    function test_CreateAndReleaseEscrow() public {
        escrow.createEscrow(1, recipient, 1 ether);

        uint256 protocolBalBefore = protocolTreasury.balance;
        uint256 recipientBalBefore = recipient.balance;

        escrow.releaseEscrow(1);

        assertEq(protocolTreasury.balance, protocolBalBefore + 0.02 ether, "Fee incorrect");
        assertEq(recipient.balance, recipientBalBefore + 0.98 ether, "Remainder incorrect");
    }

    // --- Double Release ---
    function test_RevertIf_DoubleRelease() public {
        escrow.createEscrow(1, recipient, 1 ether);
        escrow.releaseEscrow(1);

        vm.expectRevert(EscrowModule.DoubleRelease.selector);
        escrow.releaseEscrow(1);
    }

    // --- Release Nonexistent Proposal ---
    function test_RevertIf_InvalidProposalId() public {
        vm.expectRevert(EscrowModule.InvalidProposalId.selector);
        escrow.releaseEscrow(999);
    }

    // --- Create With Zero Amount ---
    function test_RevertIf_CreateEscrow_ZeroAmount_WithRecipient() public {
        vm.expectRevert(EscrowModule.ZeroAmount.selector);
        escrow.createEscrow(10, recipient, 0);
    }

    function test_RevertIf_CreateEscrow_ZeroAmount_MsgSender() public {
        vm.expectRevert(EscrowModule.ZeroAmount.selector);
        escrow.createEscrow(20, 0);
    }

    // --- Create Escrow With Insufficient Balance ---
    function test_RevertIf_InsufficientBalance() public {
        escrow.createEscrow(3, recipient, 200 ether); // escrow only has 100 ether
        vm.expectRevert(EscrowModule.InsufficientBalance.selector);
        escrow.releaseEscrow(3);
    }

    // --- Reentrancy Attack ---
    function test_ReentrancyAttack() public {
        MaliciousRecipient attacker = new MaliciousRecipient(escrow);
        attacker.setAttack(2);
        escrow.createEscrow(2, address(attacker), 1 ether);

        // ReentrancyGuard prevents inner releaseEscrow call;
        // the inner revert propagates outward as TransferFailed.
        // Because the whole outer tx reverts, storage is also rolled back (released = false).
        vm.expectRevert(EscrowModule.TransferFailed.selector);
        escrow.releaseEscrow(2);

        // released flag should be false because the entire tx was reverted —
        // the attacker received NO funds and the escrow is still available.
        (, , bool released, ) = escrow.escrows(2);
        assertFalse(released, "released flag should be false after full tx revert");

        // Confirm the escrow balance is intact (no funds were drained)
        assertEq(address(escrow).balance, 100 ether, "Escrow balance should be unchanged after failed attack");
    }

    // --- Multiple Isolated Proposals ---
    function test_MultipleEscrowsAreIsolated() public {
        address recipient2 = address(0x400);
        escrow.createEscrow(10, recipient, 1 ether);
        escrow.createEscrow(20, recipient2, 2 ether);

        uint256 protocolBefore = protocolTreasury.balance;
        escrow.releaseEscrow(10);

        assertEq(protocolTreasury.balance, protocolBefore + 0.02 ether, "Proposal 10 fee");
        assertEq(recipient.balance, 0.98 ether, "Proposal 10 recipient");

        protocolBefore = protocolTreasury.balance;
        escrow.releaseEscrow(20);

        assertEq(protocolTreasury.balance, protocolBefore + 0.04 ether, "Proposal 20 fee");
        assertEq(recipient2.balance, 1.96 ether, "Proposal 20 recipient");
    }

    // --- Implicit sender createEscrow ---
    function test_CreateEscrow_ImplicitSender() public {
        escrow.createEscrow(50, 1 ether);
        (, , , address storedRecipient) = escrow.escrows(50);
        assertEq(storedRecipient, address(this));
    }

    // --- Duplicate proposal ID rejected ---
    function test_RevertIf_DuplicateProposalId() public {
        escrow.createEscrow(99, recipient, 1 ether);
        vm.expectRevert(EscrowModule.InvalidProposalId.selector);
        escrow.createEscrow(99, recipient, 2 ether);
    }
}
