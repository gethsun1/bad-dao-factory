// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test, console} from "forge-std/Test.sol";
import {BADDAOFactory} from "../../contracts/factory/BADDAOFactory.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";
import {BADDAO} from "../../contracts/governance/BADDAO.sol";
import {BADGovernanceNFT} from "../../contracts/governance/BADGovernanceNFT.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";

contract BADDAOFactoryTest is Test {
    ProtocolFeeManager public feeManager;
    BADDAOFactory public factory;

    address public protocolTreasury = address(0x100);
    address public globalAdmin = address(0x200);

    function setUp() public {
        vm.prank(globalAdmin);
        feeManager = new ProtocolFeeManager(globalAdmin, protocolTreasury);

        factory = new BADDAOFactory(address(feeManager));
    }

    function test_DeployMultipleDAOsAndVerifySeparation() public {
        address[] memory proposers = new address[](1);
        proposers[0] = address(0x300);
        
        address[] memory executors = new address[](1);
        executors[0] = address(0x400);

        // Deploy DAO 1
        (address dao1, address nft1, address timelock1) = factory.deployDAO(
            "DAO One NFT", "D1", 1 days, proposers, executors, globalAdmin
        );

        // Deploy DAO 2
        (address dao2, address nft2, address timelock2) = factory.deployDAO(
            "DAO Two NFT", "D2", 2 days, proposers, executors, globalAdmin
        );

        // Verify instances are independent
        assertTrue(dao1 != dao2, "DAOs should be different");
        assertTrue(nft1 != nft2, "NFTs should be different");
        assertTrue(timelock1 != timelock2, "Timelocks should be different");

        // Verify global fee manager is shared
        assertEq(address(BADDAO(payable(dao1)).feeManager()), address(feeManager));
        assertEq(address(BADDAO(payable(dao2)).feeManager()), address(feeManager));
        
        assertEq(address(BADGovernanceNFT(nft1).feeManager()), address(feeManager));
        assertEq(address(BADGovernanceNFT(nft2).feeManager()), address(feeManager));

        // Verify independent treasury separation
        vm.deal(dao1, 10 ether);
        vm.deal(dao2, 5 ether);
        assertEq(dao1.balance, 10 ether, "DAO 1 balance incorrect");
        assertEq(dao2.balance, 5 ether, "DAO 2 balance incorrect");

        // Minting from NFT1 sends proceeds to DAO1
        vm.deal(address(0x999), 100 ether);
        vm.startPrank(address(0x999));
        
        // Mint NFT1
        BADGovernanceNFT(nft1).mint{value: 1 ether}();
        assertEq(dao1.balance, 10 ether + 0.95 ether); // + 95%
        assertEq(dao2.balance, 5 ether); // unchanged

        // Mint NFT2
        BADGovernanceNFT(nft2).mint{value: 2 ether}();
        assertEq(dao2.balance, 5 ether + 1.9 ether); // + 95%
        assertEq(dao1.balance, 10.95 ether); // unchanged
        vm.stopPrank();

        // Check protocol treasury
        // 5% of 3 ether = 0.15 ether
        assertEq(protocolTreasury.balance, 0.15 ether, "Protocol treasury balance incorrect");
        
        // Verify NFT ownership is properly delegated
        assertEq(BADGovernanceNFT(nft1).owner(), dao1, "DAO 1 should own NFT 1");
        assertEq(BADGovernanceNFT(nft2).owner(), dao2, "DAO 2 should own NFT 2");

        // Verify timelock roles
        TimelockController t1 = TimelockController(payable(timelock1));
        assertTrue(t1.hasRole(t1.DEFAULT_ADMIN_ROLE(), dao1));
        assertTrue(t1.hasRole(t1.DEFAULT_ADMIN_ROLE(), globalAdmin));
        assertFalse(t1.hasRole(t1.DEFAULT_ADMIN_ROLE(), address(factory)));
    }
}
