// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Governor} from "@openzeppelin/contracts/governance/Governor.sol";
import {GovernorSettings} from "@openzeppelin/contracts/governance/extensions/GovernorSettings.sol";
import {GovernorCountingSimple} from "@openzeppelin/contracts/governance/extensions/GovernorCountingSimple.sol";
import {GovernorVotes} from "@openzeppelin/contracts/governance/extensions/GovernorVotes.sol";
import {GovernorVotesQuorumFraction} from "@openzeppelin/contracts/governance/extensions/GovernorVotesQuorumFraction.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IVotes} from "@openzeppelin/contracts/governance/utils/IVotes.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";
import {ProtocolFeeManager} from "../fees/ProtocolFeeManager.sol";

/// @title BADDAO
/// @notice Governor contract for the BAD DAO.
///         Applies a protocol fee to EVERY ETH transfer at the exact point of movement.
///         Fee and net transfer happen in the same execution context — no bypass possible.
contract BADDAO is
    Governor,
    GovernorSettings,
    GovernorCountingSimple,
    GovernorVotes,
    GovernorVotesQuorumFraction,
    ReentrancyGuard
{
    ProtocolFeeManager public feeManager;
    TimelockController public timelock;

    error TransferFailed();

    event FeeDeducted(address indexed treasury, uint256 fee, address indexed target, uint256 net);

    constructor(
        IVotes _token,
        TimelockController _timelock,
        ProtocolFeeManager _feeManager
    )
        Governor("BADDAO")
        GovernorSettings(1 days, 1 weeks, 0)
        GovernorVotes(_token)
        GovernorVotesQuorumFraction(4)
    {
        timelock = _timelock;
        feeManager = _feeManager;
    }

    receive() external payable override {}

    /// @notice Internal safe ETH transfer with revert on failure.
    function _safeTransferETH(address to, uint256 amount) internal {
        (bool ok, ) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }

    /// @notice Overrides execution to apply 2% protocol fee on every `values[i] > 0`.
    ///         Fee is physically transferred to protocolTreasury BEFORE the net value
    ///         is transferred to the target — both inside the same loop iteration.
    ///         This makes it impossible for the full value to leave the treasury.
    // slither-disable-next-line reentrancy-eth
    function _executeOperations(
        uint256 /* proposalId */,
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        bytes32 /* descriptionHash */
    ) internal virtual override nonReentrant {
        address treasury = feeManager.protocolTreasury();

        for (uint256 i = 0; i < targets.length; ++i) {
            uint256 value = values[i];

            if (value > 0) {
                uint256 fee = feeManager.calculateProtocolFee(value);
                uint256 net = value - fee;

                // 1. Transfer fee — occurs at actual ETH movement, same context
                if (fee > 0) {
                    _safeTransferETH(treasury, fee);
                    emit FeeDeducted(treasury, fee, targets[i], net);
                }

                // 2. Transfer net to target
                (bool success, bytes memory returndata) = targets[i].call{value: net}(calldatas[i]);
                Address.verifyCallResult(success, returndata);
            } else {
                // Zero-value call — no fee
                (bool success, bytes memory returndata) = targets[i].call{value: 0}(calldatas[i]);
                Address.verifyCallResult(success, returndata);
            }
        }
    }

    // --- Required Overrides ---

    function votingDelay()
        public view override(Governor, GovernorSettings) returns (uint256)
    { return super.votingDelay(); }

    function votingPeriod()
        public view override(Governor, GovernorSettings) returns (uint256)
    { return super.votingPeriod(); }

    function quorum(uint256 blockNumber)
        public view override(Governor, GovernorVotesQuorumFraction) returns (uint256)
    { return super.quorum(blockNumber); }

    function proposalThreshold()
        public view override(Governor, GovernorSettings) returns (uint256)
    { return super.proposalThreshold(); }
}
