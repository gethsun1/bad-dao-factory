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
/// @notice The Governor contract for the BAD DAO.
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

    /// @notice Overrides the execution logic to apply a protocol fee on ETH transfers.
    function _executeOperations(
        uint256 proposalId,
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        bytes32 descriptionHash
    ) internal virtual override nonReentrant {
        for (uint256 i = 0; i < targets.length; ++i) {
            uint256 value = values[i];
            uint256 executionValue = value;

            if (value > 0) {
                // Calculate fee and split
                uint256 fee = feeManager.calculateProtocolFee(value);
                executionValue = value - fee;

                // Send fee to protocol treasury
                if (fee > 0) {
                    (bool successFee, ) = feeManager.protocolTreasury().call{value: fee}("");
                    if (!successFee) revert TransferFailed();
                }
            }

            // Execute the call to the target with the remaining value
            (bool success, bytes memory returndata) = targets[i].call{value: executionValue}(calldatas[i]);
            Address.verifyCallResult(success, returndata);
        }
    }

    // --- Required Overrides ---

    function votingDelay()
        public
        view
        override(Governor, GovernorSettings)
        returns (uint256)
    {
        return super.votingDelay();
    }

    function votingPeriod()
        public
        view
        override(Governor, GovernorSettings)
        returns (uint256)
    {
        return super.votingPeriod();
    }

    function quorum(uint256 blockNumber)
        public
        view
        override(Governor, GovernorVotesQuorumFraction)
        returns (uint256)
    {
        return super.quorum(blockNumber);
    }

    function proposalThreshold()
        public
        view
        override(Governor, GovernorSettings)
        returns (uint256)
    {
        return super.proposalThreshold();
    }
}
