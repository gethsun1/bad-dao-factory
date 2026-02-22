// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title ProtocolFeeManager
/// @notice Manages fees and treasury for BAD DAO logic
contract ProtocolFeeManager is Ownable {
    uint256 public constant MAX_BPS = 10_000;
    uint256 public constant FEE_LIMIT_BPS = 1_000; // 10%

    uint256 public protocolFeeBps = 200; // Default 2%
    uint256 public nftPrimaryFeeBps = 500; // Default 5%
    address public protocolTreasury;

    event ProtocolFeeUpdated(uint256 newFeeBps);
    event NFTFeeUpdated(uint256 newFeeBps);
    event TreasuryUpdated(address newTreasury);

    error FeeExceedsLimit(uint256 bps);
    error InvalidTreasury();

    constructor(address _initialOwner, address _protocolTreasury) Ownable(_initialOwner) {
        if (_protocolTreasury == address(0)) revert InvalidTreasury();
        protocolTreasury = _protocolTreasury;
    }

    /// @notice Sets the main protocol fee
    /// @param newFeeBps New protocol fee in BPS
    function setProtocolFee(uint256 newFeeBps) external onlyOwner {
        if (newFeeBps > FEE_LIMIT_BPS) revert FeeExceedsLimit(newFeeBps);
        protocolFeeBps = newFeeBps;
        emit ProtocolFeeUpdated(newFeeBps);
    }

    /// @notice Sets the NFT mint primary fee
    /// @param newFeeBps New NFT fee in BPS
    function setNFTFee(uint256 newFeeBps) external onlyOwner {
        if (newFeeBps > FEE_LIMIT_BPS) revert FeeExceedsLimit(newFeeBps);
        nftPrimaryFeeBps = newFeeBps;
        emit NFTFeeUpdated(newFeeBps);
    }

    /// @notice Updates the protocol treasury
    /// @param newTreasury New treasury address
    function setTreasury(address newTreasury) external onlyOwner {
        if (newTreasury == address(0)) revert InvalidTreasury();
        protocolTreasury = newTreasury;
        emit TreasuryUpdated(newTreasury);
    }

    /// @notice Calculates the protocol fee for a given amount
    /// @param amount Total amount
    /// @return The computed fee
    function calculateProtocolFee(uint256 amount) public view returns (uint256) {
        return (amount * protocolFeeBps) / MAX_BPS;
    }

    /// @notice Calculates the NFT mint primary fee for a given amount
    /// @param amount Total amount
    /// @return The computed fee
    function calculateNFTFee(uint256 amount) public view returns (uint256) {
        return (amount * nftPrimaryFeeBps) / MAX_BPS;
    }
}
