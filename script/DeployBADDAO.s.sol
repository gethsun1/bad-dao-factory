// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Script, console} from "forge-std/Script.sol";
import {BADDAOFactory} from "../contracts/factory/BADDAOFactory.sol";
import {ProtocolFeeManager} from "../contracts/fees/ProtocolFeeManager.sol";

contract DeployBADDAOScript is Script {
    function run() public {
        uint256 deployerPrivateKey = vm.envOr("PRIVATE_KEY", uint256(0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80));
        address deployer = vm.addr(deployerPrivateKey);

        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy Global Fee Manager
        ProtocolFeeManager feeManager = new ProtocolFeeManager(deployer, deployer);
        console.log("ProtocolFeeManager deployed at:", address(feeManager));

        // 2. Deploy Factory
        BADDAOFactory factory = new BADDAOFactory(address(feeManager));
        console.log("BADDAOFactory deployed at:", address(factory));

        // 3. Deploy an initial DAO
        address[] memory proposers = new address[](0);
        address[] memory executors = new address[](0);

        (address dao, address nft, address timelock) = factory.deployDAO(
            "BAD Degen NFT",
            "BAD",
            1 minutes,
            proposers,
            executors,
            deployer
        );

        console.log("Deployed DAO suite:");
        console.log("- DAO:", dao);
        console.log("- NFT:", nft);
        console.log("- Timelock:", timelock);

        vm.stopBroadcast();
    }
}
