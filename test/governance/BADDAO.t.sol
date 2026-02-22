// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test, console} from "forge-std/Test.sol";
import {BADDAO} from "../../contracts/governance/BADDAO.sol";
import {BADGovernanceNFT} from "../../contracts/governance/BADGovernanceNFT.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {IGovernor} from "@openzeppelin/contracts/governance/IGovernor.sol";

contract BADDAOTest is Test {
    ProtocolFeeManager public feeManager;
    BADGovernanceNFT public nft;
    TimelockController public timelock;
    BADDAO public dao;

    address public protocolTreasury = address(0x111);
    address public owner = address(this);
    address public voter = address(0x222);
    address public recipient = address(0x333);

    receive() external payable {}

    function setUp() public {
        feeManager = new ProtocolFeeManager(owner, protocolTreasury);
        nft = new BADGovernanceNFT(owner, address(feeManager), "BAD NFT", "BAD");

        // Mint NFT to voter and delegate to self to activate voting power
        vm.deal(voter, 10 ether);
        vm.startPrank(voter);
        nft.mint{value: 1 ether}();
        nft.delegate(voter);
        vm.stopPrank();
        vm.roll(block.number + 1);

        // Dummy timelock
        address[] memory proposers;
        address[] memory executors;
        timelock = new TimelockController(0, proposers, executors, owner);

        dao = new BADDAO(nft, timelock, feeManager);

        // Fund DAO treasury
        vm.deal(address(dao), 100 ether);
    }

    function test_ExecutionWithoutValue() public {
        address[] memory targets = new address[](1);
        targets[0] = recipient; // dummy target
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";
        
        string memory description = "Dummy Proposal";

        vm.startPrank(voter);
        uint256 proposalId = dao.propose(targets, values, calldatas, description);
        
        vm.roll(block.number + dao.votingDelay() + 1);
        dao.castVote(proposalId, 1); // 1 = For

        vm.roll(block.number + dao.votingPeriod() + 1);
        
        uint256 balBefore = protocolTreasury.balance;
        dao.execute(targets, values, calldatas, keccak256(bytes(description)));

        assertEq(protocolTreasury.balance, balBefore, "Fee should not be applied for 0 value");
        vm.stopPrank();
    }

    function test_ExecutionWithValueDeductsFee() public {
        address[] memory targets = new address[](1);
        targets[0] = recipient;
        uint256[] memory values = new uint256[](1);
        values[0] = 1 ether;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";
        
        string memory description = "Payout ETH";

        vm.startPrank(voter);
        uint256 proposalId = dao.propose(targets, values, calldatas, description);
        
        vm.roll(block.number + dao.votingDelay() + 1);
        dao.castVote(proposalId, 1);

        vm.roll(block.number + dao.votingPeriod() + 1);
        
        uint256 protocolBalBefore = protocolTreasury.balance;
        uint256 recipientBalBefore = recipient.balance;

        dao.execute(targets, values, calldatas, keccak256(bytes(description)));

        // 2% fee on 1 ether = 0.02 ether
        assertEq(protocolTreasury.balance, protocolBalBefore + 0.02 ether, "Protocol fee incorrect");
        // Remaining 98% = 0.98 ether
        assertEq(recipient.balance, recipientBalBefore + 0.98 ether, "Recipient amount incorrect");
        vm.stopPrank();
    }
}
