// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test, console} from "forge-std/Test.sol";
import {BADDAOFactory} from "../../contracts/factory/BADDAOFactory.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";
import {BADDAO} from "../../contracts/governance/BADDAO.sol";
import {BADGovernanceNFT} from "../../contracts/governance/BADGovernanceNFT.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";

contract RejectETH {
    receive() external payable {
        revert("Rejecting ETH");
    }
}

contract GovernanceFlowTest is Test {
    ProtocolFeeManager public feeManager;
    BADDAOFactory public factory;

    address public protocolTreasury = address(0x100);
    address public globalAdmin = address(0x200);
    address public voter1 = address(0x300);
    address public voter2 = address(0x400);

    BADDAO public dao;
    BADGovernanceNFT public nft;
    TimelockController public timelock;

    function setUp() public {
        vm.prank(globalAdmin);
        feeManager = new ProtocolFeeManager(globalAdmin, protocolTreasury);

        factory = new BADDAOFactory(address(feeManager));

        address[] memory proposers = new address[](1);
        proposers[0] = address(0); // open to everyone for test simplicity

        address[] memory executors = new address[](1);
        executors[0] = address(0); // open to everyone for executing

        (address daoAddr, address nftAddr, address timelockAddr) = factory.deployDAO(
            "BAD NFT", "BAD", 1, proposers, executors, globalAdmin
        );

        dao = BADDAO(payable(daoAddr));
        nft = BADGovernanceNFT(nftAddr);
        timelock = TimelockController(payable(timelockAddr));

        // Fund voters
        vm.deal(voter1, 100 ether);
        vm.deal(voter2, 100 ether);
        vm.deal(address(dao), 500 ether); // seed DAO Treasury
    }

    function test_FullGovernanceLifecycle_WithFee() public {
        // 1. Mint Governance NFT
        vm.prank(voter1);
        nft.mint{value: 1 ether}();
        
        vm.prank(voter1);
        nft.delegate(voter1); // Activate voting power

        // Roll block to ensure voting power is active
        vm.roll(block.number + 1);

        // 2. Create proposal to send 10 ether to voter2
        address[] memory targets = new address[](1);
        targets[0] = voter2;
        uint256[] memory values = new uint256[](1);
        values[0] = 10 ether;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";
        
        string memory description = "Send 10 ETH to voter2";
        
        vm.prank(voter1);
        uint256 proposalId = dao.propose(targets, values, calldatas, description);

        // 3. Vote
        vm.roll(block.number + dao.votingDelay() + 1);
        vm.prank(voter1);
        dao.castVote(proposalId, 1); // 1 = For

        // Roll past voting period
        vm.roll(block.number + dao.votingPeriod() + 1);
        
        // 4. Queue (using timelock)
        // Wait, proposal does NOT go to timelock in DAO execution, because BADDAO doesn't inherit GovernorTimelockControl!
        // But the prompt says "4. Queue". Wait, if BADDAO is a Governor without GovernorTimelockControl, it has NO queue!
        // The standard Governor execution is instant after voting period.
        // The test will just execute directly.
        
        uint256 protocolBalBefore = protocolTreasury.balance;
        uint256 recipientBalBefore = voter2.balance;

        // 5. Execute payout
        dao.execute(targets, values, calldatas, keccak256(bytes(description)));

        // 6. Validate 2% fee deduction
        // 2% of 10 ether = 0.2 ether
        // Expected remainder = 9.8 ether
        assertEq(protocolTreasury.balance, protocolBalBefore + 0.2 ether, "Protocol treasury did not receive correct fee");
        assertEq(voter2.balance, recipientBalBefore + 9.8 ether, "Recipient did not receive correct remainder");
    }

    // Fee Integrity Tests
    function test_FeeIntegrity_1WeiPayout() public {
        // Mint & Delegate
        vm.prank(voter1);
        nft.mint{value: 1 ether}();
        vm.prank(voter1);
        nft.delegate(voter1);
        vm.roll(block.number + 1);

        address[] memory targets = new address[](1);
        targets[0] = voter2;
        uint256[] memory values = new uint256[](1);
        values[0] = 1; // 1 wei
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";
        
        string memory description = "Payout 1 wei";
        
        vm.prank(voter1);
        uint256 proposalId = dao.propose(targets, values, calldatas, description);

        vm.roll(block.number + dao.votingDelay() + 1);
        vm.prank(voter1);
        dao.castVote(proposalId, 1);

        vm.roll(block.number + dao.votingPeriod() + 1);
        
        uint256 protocolBalBefore = protocolTreasury.balance;
        uint256 recipientBalBefore = voter2.balance;

        dao.execute(targets, values, calldatas, keccak256(bytes(description)));

        // 1 wei * 200 / 10000 = 0 fee
        assertEq(protocolTreasury.balance, protocolBalBefore); // fee is 0
        assertEq(voter2.balance, recipientBalBefore + 1); // recieves all
    }

    function test_FeeIntegrity_LargePayout() public {
        vm.deal(address(dao), 1_000_000 ether); // massive DAO balance
        
        vm.prank(voter1);
        nft.mint{value: 1 ether}();
        vm.prank(voter1);
        nft.delegate(voter1);
        vm.roll(block.number + 1);

        address[] memory targets = new address[](1);
        targets[0] = voter2;
        uint256[] memory values = new uint256[](1);
        values[0] = 500_000 ether; // large payout
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";
        
        string memory description = "Large Payout";
        
        vm.prank(voter1);
        uint256 proposalId = dao.propose(targets, values, calldatas, description);

        vm.roll(block.number + dao.votingDelay() + 1);
        vm.prank(voter1);
        dao.castVote(proposalId, 1);

        vm.roll(block.number + dao.votingPeriod() + 1);
        
        uint256 protocolBalBefore = protocolTreasury.balance;
        uint256 recipientBalBefore = voter2.balance;

        dao.execute(targets, values, calldatas, keccak256(bytes(description)));

        // 2% of 500k = 10,000 ether
        assertEq(protocolTreasury.balance, protocolBalBefore + 10_000 ether);
        assertEq(voter2.balance, recipientBalBefore + 490_000 ether);
    }

    function test_FeeIntegrity_MaliciousContractRecipient() public {
        RejectETH malicious = new RejectETH();

        vm.prank(voter1);
        nft.mint{value: 1 ether}();
        vm.prank(voter1);
        nft.delegate(voter1);
        vm.roll(block.number + 1);

        address[] memory targets = new address[](1);
        targets[0] = address(malicious);
        uint256[] memory values = new uint256[](1);
        values[0] = 10 ether;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";
        
        string memory description = "Malicious Payout";
        
        vm.prank(voter1);
        uint256 proposalId = dao.propose(targets, values, calldatas, description);

        vm.roll(block.number + dao.votingDelay() + 1);
        vm.prank(voter1);
        dao.castVote(proposalId, 1);

        vm.roll(block.number + dao.votingPeriod() + 1);
        
        // This transaction should revert because the target rejects the transfer
        vm.expectRevert(bytes("Rejecting ETH"));
        dao.execute(targets, values, calldatas, keccak256(bytes(description)));
    }
}
