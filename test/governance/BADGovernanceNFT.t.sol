// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test, console} from "forge-std/Test.sol";
import {BADGovernanceNFT} from "../../contracts/governance/BADGovernanceNFT.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";

contract BADGovernanceNFTTest is Test {
    ProtocolFeeManager public feeManager;
    BADGovernanceNFT public nft;

    address public protocolTreasury = address(0x100);
    address public daoOwner = address(0x200);
    address public user = address(0x300);
    address public user2 = address(0x400);

    function setUp() public {
        vm.prank(daoOwner);
        feeManager = new ProtocolFeeManager(daoOwner, protocolTreasury);

        vm.prank(daoOwner);
        nft = new BADGovernanceNFT(daoOwner, address(feeManager), "BAD DAO Voting Token", "BADV");
        
        vm.deal(user, 100 ether);
        vm.deal(user2, 100 ether);
    }

    function test_MintFeeRouting() public {
        uint256 mintPrice = 1 ether;
        
        uint256 initialProtocolBal = protocolTreasury.balance;
        uint256 initialDaoBal = daoOwner.balance;
        
        vm.prank(user);
        nft.mint{value: mintPrice}();

        // 5% fee manager is default
        uint256 expectedFee = 0.05 ether;
        uint256 expectedRemainder = 0.95 ether;

        assertEq(protocolTreasury.balance, initialProtocolBal + expectedFee, "Protocol fee incorrect");
        assertEq(daoOwner.balance, initialDaoBal + expectedRemainder, "DAO revenue incorrect");
        assertEq(nft.ownerOf(0), user, "NFT ownership incorrect");
    }

    function test_RevertIf_MintWithZeroValue() public {
        vm.prank(user);
        vm.expectRevert(BADGovernanceNFT.InvalidPayment.selector);
        nft.mint{value: 0}();
    }

    function test_NoFeeOnTransfer() public {
        uint256 mintPrice = 1 ether;
        
        vm.prank(user);
        nft.mint{value: mintPrice}();
        assertEq(nft.ownerOf(0), user);

        uint256 daoBalBefore = daoOwner.balance;
        uint256 protocolBalBefore = protocolTreasury.balance;

        // Transfer NFT from user to user2
        vm.prank(user);
        nft.transferFrom(user, user2, 0);

        assertEq(nft.ownerOf(0), user2);

        // Assert balances haven't changed
        assertEq(daoOwner.balance, daoBalBefore, "No fee on transfer DAO");
        assertEq(protocolTreasury.balance, protocolBalBefore, "No fee on transfer protocol");
    }

    function test_MultipleMints() public {
        vm.prank(user);
        nft.mint{value: 1 ether}();
        
        vm.prank(user2);
        nft.mint{value: 2 ether}();

        assertEq(nft.ownerOf(0), user);
        assertEq(nft.ownerOf(1), user2);

        // Total msg.value = 3 ether
        // 5% of 3 ether = 0.15 ether
        // Remainder = 2.85 ether
        assertEq(protocolTreasury.balance, 0.15 ether);
        assertEq(daoOwner.balance, 2.85 ether);
    }
}
