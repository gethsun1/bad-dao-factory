// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test} from "forge-std/Test.sol";
import {BADGovernanceNFT} from "../../contracts/governance/BADGovernanceNFT.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";

/// @notice Attacker that tries to reenter mint() on ETH receipt
contract ReentrantMinter {
    BADGovernanceNFT public nft;
    uint256 public attackCount;

    constructor(BADGovernanceNFT _nft) {
        nft = _nft;
    }

    // Attempt reentrancy when the DAO treasury sends ETH (which won't happen in mint, but via daoOwner)
    receive() external payable {
        if (attackCount == 0) {
            attackCount++;
            nft.mint{value: 0.1 ether}();
        }
    }

    function attack() external payable {
        nft.mint{value: msg.value}();
    }
}

contract BADGovernanceNFTTest is Test {
    ProtocolFeeManager public feeManager;
    BADGovernanceNFT public nft;

    address public protocolTreasury = address(0x100);
    address public daoOwner = address(0x200);
    address public user = address(0x300);
    address public user2 = address(0x400);

    receive() external payable {}

    function setUp() public {
        vm.prank(daoOwner);
        feeManager = new ProtocolFeeManager(daoOwner, protocolTreasury);

        vm.prank(daoOwner);
        nft = new BADGovernanceNFT(daoOwner, address(feeManager), "BAD DAO Voting Token", "BADV");

        vm.deal(user, 100 ether);
        vm.deal(user2, 100 ether);
    }

    // --- Mint Zero Value ---
    function test_RevertIf_MintWithZeroValue() public {
        vm.prank(user);
        vm.expectRevert(BADGovernanceNFT.InvalidPayment.selector);
        nft.mint{value: 0}();
    }

    // --- Fee Routing Correct (5%) ---
    function test_MintFeeRouting() public {
        uint256 mintPrice = 1 ether;
        uint256 initialProtocolBal = protocolTreasury.balance;
        uint256 initialDaoBal = daoOwner.balance;

        vm.prank(user);
        nft.mint{value: mintPrice}();

        assertEq(protocolTreasury.balance, initialProtocolBal + 0.05 ether, "Protocol fee incorrect");
        assertEq(daoOwner.balance, initialDaoBal + 0.95 ether, "DAO revenue incorrect");
        assertEq(nft.ownerOf(0), user, "NFT ownership incorrect");
    }

    // --- Multiple Consecutive Mints ---
    function test_MultipleConsecutiveMints_TokenIdIncrements() public {
        vm.prank(user);
        nft.mint{value: 1 ether}();

        vm.prank(user2);
        nft.mint{value: 2 ether}();

        vm.prank(user);
        nft.mint{value: 0.5 ether}();

        // Token IDs should be 0, 1, 2
        assertEq(nft.ownerOf(0), user);
        assertEq(nft.ownerOf(1), user2);
        assertEq(nft.ownerOf(2), user);

        // Total: 3.5 ether. 5% = 0.175 ether fee, 3.325 ether to DAO
        assertEq(protocolTreasury.balance, 0.175 ether);
        assertEq(daoOwner.balance, 3.325 ether);
    }

    // --- Change Fee Manager Mid-Life ---
    function test_NewFeeManagerAppliesOnMint() public {
        // Deploy a new fee manager with 10% NFT fee
        address newTreasury = address(0x999);
        vm.startPrank(daoOwner);
        ProtocolFeeManager newFeeManager = new ProtocolFeeManager(daoOwner, newTreasury);
        newFeeManager.setNFTFee(1000); // 10%
        nft.setFeeManager(address(newFeeManager));
        vm.stopPrank();

        uint256 mintPrice = 1 ether;
        vm.prank(user);
        nft.mint{value: mintPrice}();

        // 10% fee: 0.1 ether to new treasury, 0.9 ether to daoOwner
        assertEq(newTreasury.balance, 0.1 ether, "New treasury fee incorrect");
        assertEq(daoOwner.balance, 0.9 ether, "New DAO revenue incorrect");
    }

    // --- No Fee on Transfer ---
    function test_NoFeeOnTransfer() public {
        vm.prank(user);
        nft.mint{value: 1 ether}();
        assertEq(nft.ownerOf(0), user);

        uint256 daoBalBefore = daoOwner.balance;
        uint256 protocolBalBefore = protocolTreasury.balance;

        vm.prank(user);
        nft.transferFrom(user, user2, 0);

        assertEq(nft.ownerOf(0), user2);
        assertEq(daoOwner.balance, daoBalBefore, "No fee on transfer: DAO unchanged");
        assertEq(protocolTreasury.balance, protocolBalBefore, "No fee on transfer: protocol unchanged");
    }

    // --- Multiple Mints: Treasury Separation ---
    function test_MultipleMints() public {
        vm.prank(user);
        nft.mint{value: 1 ether}();

        vm.prank(user2);
        nft.mint{value: 2 ether}();

        assertEq(nft.ownerOf(0), user);
        assertEq(nft.ownerOf(1), user2);
        assertEq(protocolTreasury.balance, 0.15 ether);
        assertEq(daoOwner.balance, 2.85 ether);
    }

    // --- Reentrancy Mock Attack on Mint ---
    function test_ReentrancyAttackOnMint() public {
        // The ReentrantMinter pretends to be user; daoOwner receives proceeds
        // The NFT owner() is daoOwner, not the attacker — so the daoOwner
        // receives remainder, not attacker.receive(). No reentry path exists.
        // But we still test that it doesn't revert and tokenIds stay sequential.
        ReentrantMinter attacker = new ReentrantMinter(nft);
        vm.deal(address(attacker), 10 ether);
        
        // call attack — mint is nonReentrant, second attempt inside receive() of
        // daoOwner is not triggered since daoOwner != attacker
        attacker.attack{value: 1 ether}(); // Should succeed normally
        // First token minted to attacker
        assertEq(nft.ownerOf(0), address(attacker));
    }

    // --- setFeeManager access control ---
    function test_RevertIf_SetFeeManager_NotOwner() public {
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSignature("OwnableUnauthorizedAccount(address)", user));
        nft.setFeeManager(address(0x999));
    }
}
