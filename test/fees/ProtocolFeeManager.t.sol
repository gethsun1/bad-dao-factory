// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test, console} from "forge-std/Test.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";

contract ProtocolFeeManagerTest is Test {
    ProtocolFeeManager public feeManager;
    address public owner = address(this);
    address public treasury = address(0x123);
    address public nonOwner = address(0x456);

    function setUp() public {
        feeManager = new ProtocolFeeManager(owner, treasury);
    }

    function test_InitialValues() public view {
        assertEq(feeManager.protocolFeeBps(), 200);
        assertEq(feeManager.nftPrimaryFeeBps(), 500);
        assertEq(feeManager.protocolTreasury(), treasury);
    }

    function test_CalculateProtocolFee_Exact2Percent() public view {
        uint256 amount = 1000;
        uint256 expectedFee = 20; // 2% of 1000
        assertEq(feeManager.calculateProtocolFee(amount), expectedFee);
    }

    function test_CalculateProtocolFee_EdgeCase1Wei() public view {
        uint256 amount = 1;
        uint256 expectedFee = 0; // 1 * 200 / 10000 = 0 (rounding down)
        assertEq(feeManager.calculateProtocolFee(amount), expectedFee);
    }

    function test_CalculateProtocolFee_LargeValues() public view {
        uint256 amount = 1_000_000 ether;
        uint256 expectedFee = 20_000 ether; // 2% of 1,000,000
        assertEq(feeManager.calculateProtocolFee(amount), expectedFee);
    }

    function test_CalculateProtocolFee_RoundingBehavior() public view {
        // Amount where division leaves a remainder
        // e.g., amount = 150. Fee = 150 * 200 / 10000 = 30000 / 10000 = 3
        uint256 amount = 150;
        uint256 expectedFee = 3;
        assertEq(feeManager.calculateProtocolFee(amount), expectedFee);

        // amount = 149. Fee = 149 * 200 / 10000 = 29800 / 10000 = 2
        amount = 149;
        expectedFee = 2;
        assertEq(feeManager.calculateProtocolFee(amount), expectedFee);
    }

    function test_SetProtocolFee() public {
        feeManager.setProtocolFee(300); // 3%
        assertEq(feeManager.protocolFeeBps(), 300);
    }

    function test_RevertIf_SetProtocolFee_ExceedsLimit() public {
        vm.expectRevert(abi.encodeWithSelector(ProtocolFeeManager.FeeExceedsLimit.selector, 1001));
        feeManager.setProtocolFee(1001); // 10.01%
    }

    function test_RevertIf_SetProtocolFee_NotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert(abi.encodeWithSignature("OwnableUnauthorizedAccount(address)", nonOwner));
        feeManager.setProtocolFee(300);
    }

    function test_SetNFTFee() public {
        feeManager.setNFTFee(600); // 6%
        assertEq(feeManager.nftPrimaryFeeBps(), 600);
    }

    function test_RevertIf_SetNFTFee_ExceedsLimit() public {
        vm.expectRevert(abi.encodeWithSelector(ProtocolFeeManager.FeeExceedsLimit.selector, 1001));
        feeManager.setNFTFee(1001);
    }

    function test_RevertIf_SetNFTFee_NotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert(abi.encodeWithSignature("OwnableUnauthorizedAccount(address)", nonOwner));
        feeManager.setNFTFee(600);
    }

    function test_SetTreasury() public {
        address newTreasury = address(0x789);
        feeManager.setTreasury(newTreasury);
        assertEq(feeManager.protocolTreasury(), newTreasury);
    }

    function test_RevertIf_SetTreasury_ZeroAddress() public {
        vm.expectRevert(ProtocolFeeManager.InvalidTreasury.selector);
        feeManager.setTreasury(address(0));
    }

    function test_RevertIf_SetTreasury_NotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert(abi.encodeWithSignature("OwnableUnauthorizedAccount(address)", nonOwner));
        feeManager.setTreasury(address(0x789));
    }
}
