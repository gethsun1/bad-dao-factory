// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ERC721Votes} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721Votes.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ProtocolFeeManager} from "../fees/ProtocolFeeManager.sol";

/// @title BADGovernanceNFT
/// @notice The voting token for the BAD DAO.
contract BADGovernanceNFT is ERC721, EIP712, ERC721Votes, Ownable, ReentrancyGuard {
    uint256 private _nextTokenId;
    ProtocolFeeManager public feeManager;

    error InvalidPayment();
    error TransferFailed();

    event MintFeePaid(address indexed minter, uint256 protocolFee, uint256 daoRevenue);
    event FeeManagerUpdated(address indexed newFeeManager);

    constructor(
        address initialOwner,
        address _feeManager,
        string memory name,
        string memory symbol
    ) ERC721(name, symbol) EIP712(name, "1") Ownable(initialOwner) {
        feeManager = ProtocolFeeManager(_feeManager);
    }

    /// @notice Primary sale payable mint function
    function mint() external payable nonReentrant {
        if (msg.value == 0) revert InvalidPayment();

        uint256 fee = feeManager.calculateNFTFee(msg.value);
        uint256 remainder = msg.value - fee;

        address protocolTreasury = feeManager.protocolTreasury();
        address daoTreasury = owner(); // The BADDAO instance is the owner (DAO treasury)

        // Send fee to protocol treasury
        if (fee > 0) {
            (bool successFee, ) = protocolTreasury.call{value: fee}("");
            if (!successFee) revert TransferFailed();
        }

        // Send remainder to DAO treasury
        if (remainder > 0) {
            (bool successDao, ) = daoTreasury.call{value: remainder}("");
            if (!successDao) revert TransferFailed();
        }

        emit MintFeePaid(msg.sender, fee, remainder);

        uint256 tokenId = _nextTokenId++;
        _mint(msg.sender, tokenId);
    }

    /// @notice Update fee manager if needed
    function setFeeManager(address _newFeeManager) external onlyOwner {
        feeManager = ProtocolFeeManager(_newFeeManager);
        emit FeeManagerUpdated(_newFeeManager);
    }

    // The following functions are overrides required by Solidity.

    function _update(address to, uint256 tokenId, address auth)
        internal
        override(ERC721, ERC721Votes)
        returns (address)
    {
        return super._update(to, tokenId, auth);
    }

    function _increaseBalance(address account, uint128 value)
        internal
        override(ERC721, ERC721Votes)
    {
        super._increaseBalance(account, value);
    }
}
