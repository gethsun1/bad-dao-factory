// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test, console} from "forge-std/Test.sol";
import {EscrowModule} from "../../contracts/escrow/EscrowModule.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";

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
        // Attempt reentrancy on receive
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
        
        // Fund the escrow
        vm.deal(address(escrow), 100 ether);
    }

    function test_CreateAndReleaseEscrow() public {
        uint256 proposalId = 1;
        uint256 amount = 1 ether;
        
        escrow.createEscrow(proposalId, recipient, amount);

        uint256 protocolBalBefore = protocolTreasury.balance;
        uint256 recipientBalBefore = recipient.balance;

        escrow.releaseEscrow(proposalId);

        // 2% fee
        uint256 expectedFee = 0.02 ether;
        uint256 expectedRemainder = 0.98 ether;

        assertEq(protocolTreasury.balance, protocolBalBefore + expectedFee, "Fee incorrect");
        assertEq(recipient.balance, recipientBalBefore + expectedRemainder, "Remainder incorrect");
    }

    function test_RevertIf_DoubleRelease() public {
        uint256 proposalId = 1;
        uint256 amount = 1 ether;
        
        escrow.createEscrow(proposalId, recipient, amount);
        escrow.releaseEscrow(proposalId);

        // Second release should revert
        vm.expectRevert(EscrowModule.DoubleRelease.selector);
        escrow.releaseEscrow(proposalId);
    }

    function test_RevertIf_InvalidProposalId() public {
        vm.expectRevert(EscrowModule.InvalidProposalId.selector);
        escrow.releaseEscrow(999);
    }

    function test_ReentrancyAttack() public {
        MaliciousRecipient attacker = new MaliciousRecipient(escrow);
        
        uint256 proposalId = 2;
        uint256 amount = 1 ether;
        
        // Set up the attack
        attacker.setAttack(proposalId);
        escrow.createEscrow(proposalId, address(attacker), amount);

        // Expect TransferFailed since the inner call reverts due to ReentrancyGuard
        vm.expectRevert(EscrowModule.TransferFailed.selector);
        escrow.releaseEscrow(proposalId);
    }

    function test_RevertIf_InsufficientBalance() public {
        uint256 proposalId = 3;
        uint256 amount = 200 ether; // Escrow only has 100 ether
        
        escrow.createEscrow(proposalId, recipient, amount);

        vm.expectRevert(EscrowModule.InsufficientBalance.selector);
        escrow.releaseEscrow(proposalId);
    }
}
