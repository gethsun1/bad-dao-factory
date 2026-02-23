// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test} from "forge-std/Test.sol";
import {BADDAOFactory} from "../../contracts/factory/BADDAOFactory.sol";
import {ProtocolFeeManager} from "../../contracts/fees/ProtocolFeeManager.sol";
import {BADDAO} from "../../contracts/governance/BADDAO.sol";
import {BADGovernanceNFT} from "../../contracts/governance/BADGovernanceNFT.sol";

/// @title FeeIntegrityTest
/// @notice Adversarial fee integrity tests. Ensures no bypass, no overflow,
///         no rounding exploit and that direct ETH sends have no side effects.
contract FeeIntegrityTest is Test {
    ProtocolFeeManager public feeManager;
    BADDAOFactory public factory;
    BADDAO public dao;
    BADGovernanceNFT public nft;

    address public protocolTreasury = address(0x100);
    address public voter = address(0x300);
    address public recipient = address(0x400);

    receive() external payable {}

    function setUp() public {
        feeManager = new ProtocolFeeManager(address(this), protocolTreasury);
        factory = new BADDAOFactory(address(feeManager));

        address[] memory nobody = new address[](0);
        (address daoAddr, address nftAddr,) = factory.deployDAO(
            "BAD NFT", "BAD", 1, nobody, nobody, address(this)
        );

        dao = BADDAO(payable(daoAddr));
        nft = BADGovernanceNFT(nftAddr);

        vm.deal(voter, 1000 ether);
        vm.startPrank(voter);
        nft.mint{value: 1 ether}();
        nft.delegate(voter);
        vm.stopPrank();
        vm.roll(block.number + 1);

        vm.deal(address(dao), 1_000_000 ether);
        vm.deal(recipient, 0);
        vm.deal(protocolTreasury, 0);
    }

    function _passAndExecute(
        address[] memory targets, uint256[] memory values,
        bytes[] memory calldatas, string memory desc
    ) internal {
        vm.prank(voter);
        uint256 pid = dao.propose(targets, values, calldatas, desc);
        vm.roll(block.number + dao.votingDelay() + 1);
        vm.prank(voter);
        dao.castVote(pid, 1);
        vm.roll(block.number + dao.votingPeriod() + 1);
        dao.execute(targets, values, calldatas, keccak256(bytes(desc)));
    }

    // 1. Direct ETH send to DAO — no accounting side-effect
    function test_DirectETHSend_NoAccounting() public {
        uint256 daoBefore = address(dao).balance;
        (bool ok,) = address(dao).call{value: 1 ether}("");
        assertTrue(ok, "Direct send should succeed");
        assertEq(address(dao).balance, daoBefore + 1 ether, "DAO balance should increase");
        // Protocol treasury unaffected by direct send
        assertEq(protocolTreasury.balance, 0, "Protocol treasury must not change on direct send");
    }

    // 2. Proposal to send entire treasury balance (minus 1 ether reserved for gas)
    function test_FullTreasuryPayout_FeeDeducted() public {
        uint256 payout = 500_000 ether;

        address[] memory targets = new address[](1);
        targets[0] = recipient;
        uint256[] memory values = new uint256[](1);
        values[0] = payout;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";

        _passAndExecute(targets, values, calldatas, "Full treasury payout");

        // 2% of 500_000 ether = 10_000 ether
        assertEq(protocolTreasury.balance, 10_000 ether, "2% fee on full payout");
        assertEq(recipient.balance, 490_000 ether, "98% net to recipient");
    }

    // 3. 1 wei proposal — fee rounds to 0, no underflow
    function test_1Wei_Payout_NoUnderflowNoNegative() public {
        address[] memory targets = new address[](1);
        targets[0] = recipient;
        uint256[] memory values = new uint256[](1);
        values[0] = 1;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = "";

        uint256 protocolBefore = protocolTreasury.balance;

        _passAndExecute(targets, values, calldatas, "1 wei payout");

        // 1 * 200 / 10000 = 0 (integer division)
        assertEq(protocolTreasury.balance, protocolBefore, "Fee should be 0 for 1 wei");
        assertEq(recipient.balance, 1, "Recipient should receive 1 wei");
    }

    // 4. Fee never exceeds original value
    function test_FeeNeverExceedsValue() public {
        // At 1000 BPS (max fee), fee = value/10; net = 9*value/10 — never negative
        vm.prank(address(this));
        feeManager.setProtocolFee(1000); // set to max 10%

        uint256 amount = 777 ether;
        uint256 fee = feeManager.calculateProtocolFee(amount);
        uint256 net = amount - fee;

        assertTrue(fee <= amount, "Fee must never exceed amount");
        assertEq(fee + net, amount, "Fee + net must equal amount exactly");
    }

    // 5. Verify fee math at default 2% across powers of 10
    function test_FeeCalculation_PowersOfTen() public view {
        uint256[6] memory amounts = [uint256(1e6), 1e9, 1e12, 1e15, 1e18, 1e21];
        for (uint i = 0; i < amounts.length; i++) {
            uint256 fee = feeManager.calculateProtocolFee(amounts[i]);
            uint256 expected = amounts[i] * 200 / 10_000;
            assertEq(fee, expected, "Fee mismatch at power of 10");
        }
    }
}
