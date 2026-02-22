// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {BADGovernanceNFT} from "../governance/BADGovernanceNFT.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {BADDAO} from "../governance/BADDAO.sol";
import {ProtocolFeeManager} from "../fees/ProtocolFeeManager.sol";

/// @title BADDAOFactory
/// @notice Deploys and wires complete BAD DAO instances.
contract BADDAOFactory {
    ProtocolFeeManager public feeManager;

    event DAODeployed(address dao, address nft, address creator);

    constructor(address _feeManager) {
        feeManager = ProtocolFeeManager(_feeManager);
    }

    /// @notice Deploys a new DAO system.
    /// @dev Uses 'new' instead of Clones due to absence of upgradeable OZ dependencies
    ///      and strict 'Constructor requires' constraints in logic contracts.
    function deployDAO(
        string memory nftName,
        string memory nftSymbol,
        uint256 minDelay,
        address[] memory proposers,
        address[] memory executors,
        address daoAdmin
    ) external returns (address dao, address nft, address timelock) {
        
        // 1. Deploy NFT with Factory as initial owner to wire it up
        BADGovernanceNFT newNFT = new BADGovernanceNFT(
            address(this),
            address(feeManager),
            nftName,
            nftSymbol
        );
        nft = address(newNFT);

        // 2. Deploy Timelock with Factory as initial admin
        TimelockController newTimelock = new TimelockController(
            minDelay,
            new address[](0),
            new address[](0),
            address(this)
        );
        timelock = address(newTimelock);

        // 3. Deploy DAO
        BADDAO newDAO = new BADDAO(newNFT, newTimelock, feeManager);
        dao = address(newDAO);

        // 4. Wire dependencies
        // Set DAO as owner of NFT (so it receives primary sale proceeds)
        newNFT.transferOwnership(dao);

        // Grant Timelock roles
        bytes32 proposerRole = newTimelock.PROPOSER_ROLE();
        bytes32 executorRole = newTimelock.EXECUTOR_ROLE();
        bytes32 adminRole = newTimelock.DEFAULT_ADMIN_ROLE();

        newTimelock.grantRole(proposerRole, dao);
        newTimelock.grantRole(executorRole, dao);
        
        for (uint i = 0; i < proposers.length; i++) {
            newTimelock.grantRole(proposerRole, proposers[i]);
        }
        for (uint i = 0; i < executors.length; i++) {
            newTimelock.grantRole(executorRole, executors[i]);
        }

        // Grant Admin role to requested admin and DAO
        newTimelock.grantRole(adminRole, daoAdmin);
        newTimelock.grantRole(adminRole, dao);
        
        // Renounce Factory's admin role
        newTimelock.renounceRole(adminRole, address(this));

        // 5. Register DAO metadata
        emit DAODeployed(dao, nft, msg.sender);
    }
}
