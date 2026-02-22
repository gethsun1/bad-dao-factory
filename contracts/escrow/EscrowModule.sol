// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ProtocolFeeManager} from "../fees/ProtocolFeeManager.sol";

/// @title EscrowModule
/// @notice Locks funds for specific proposals and deducts protocol fees upon release.
contract EscrowModule is ReentrancyGuard {
    ProtocolFeeManager public feeManager;

    struct EscrowAllocation {
        uint256 proposalId;
        uint256 amount;
        bool released;
        address recipient; // Added recipient to know where to send funds
    }

    mapping(uint256 => EscrowAllocation) public escrows;

    error DoubleRelease();
    error InsufficientBalance();
    error TransferFailed();
    error InvalidProposalId();

    event EscrowCreated(uint256 indexed proposalId, address recipient, uint256 amount);
    event EscrowReleased(uint256 indexed proposalId, address recipient, uint256 fee, uint256 remainder);

    constructor(address _feeManager) {
        feeManager = ProtocolFeeManager(_feeManager);
    }

    // Allows the contract to receive funds from the DAO
    receive() external payable {}

    /// @notice Creates an escrow allocation.
    /// @dev Modified to include recipient address since it's required for release.
    function createEscrow(uint256 proposalId, address recipient, uint256 amount) external payable {
        if (escrows[proposalId].amount != 0) revert InvalidProposalId(); // Already exists

        escrows[proposalId] = EscrowAllocation({
            proposalId: proposalId,
            amount: amount,
            released: false,
            recipient: recipient
        });

        emit EscrowCreated(proposalId, recipient, amount);
    }

    /// @notice Standard interface compatibility for createEscrow if recipient isn't passed (msg.sender defaults to recipient)
    function createEscrow(uint256 proposalId, uint256 amount) external payable {
        if (escrows[proposalId].amount != 0) revert InvalidProposalId();

        escrows[proposalId] = EscrowAllocation({
            proposalId: proposalId,
            amount: amount,
            released: false,
            recipient: msg.sender
        });

        emit EscrowCreated(proposalId, msg.sender, amount);
    }

    /// @notice Releases escrowed funds to the recipient, applying the protocol fee.
    function releaseEscrow(uint256 proposalId) external nonReentrant {
        EscrowAllocation storage allocation = escrows[proposalId];
        
        if (allocation.amount == 0) revert InvalidProposalId();
        if (allocation.released) revert DoubleRelease();

        uint256 amountToRelease = allocation.amount;
        if (address(this).balance < amountToRelease) revert InsufficientBalance();

        allocation.released = true;

        uint256 fee = feeManager.calculateProtocolFee(amountToRelease);
        uint256 remainder = amountToRelease - fee;

        if (fee > 0) {
            (bool successFee, ) = feeManager.protocolTreasury().call{value: fee}("");
            if (!successFee) revert TransferFailed();
        }

        if (remainder > 0) {
            (bool successRecipient, ) = allocation.recipient.call{value: remainder}("");
            if (!successRecipient) revert TransferFailed();
        }

        emit EscrowReleased(proposalId, allocation.recipient, fee, remainder);
    }
}
