// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import "../src/DiamondToken.sol";

contract DeployDiamond is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        console.log("Deploying with account:", deployer);
        console.log("Account balance:", deployer.balance);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // Deploy facets
        console.log("\n=== Deploying Facets ===");
        
        DiamondCutFacet diamondCutFacet = new DiamondCutFacet(deployer);
        console.log("DiamondCutFacet:", address(diamondCutFacet));
        
        DiamondLoupeFacet diamondLoupeFacet = new DiamondLoupeFacet();
        console.log("DiamondLoupeFacet:", address(diamondLoupeFacet));
        
        ERC20Facet erc20Facet = new ERC20Facet();
        console.log("ERC20Facet:", address(erc20Facet));
        
        AdminFacet adminFacet = new AdminFacet(deployer);
        console.log("AdminFacet:", address(adminFacet));
        
        // Deploy Diamond
        console.log("\n=== Deploying Diamond ===");
        
        Diamond diamond = new Diamond(
            deployer,
            address(diamondCutFacet),
            address(diamondLoupeFacet),
            address(erc20Facet),
            address(adminFacet),
            "Diamond Token",
            "DMD",
            18
        );
        
        console.log("Diamond:", address(diamond));
        
        vm.stopBroadcast();
        
        // Print summary
        console.log("\n=== Deployment Complete ===");
        console.log("Save these addresses:");
        console.log("Diamond:", address(diamond));
        console.log("DiamondCutFacet:", address(diamondCutFacet));
        console.log("DiamondLoupeFacet:", address(diamondLoupeFacet));
        console.log("ERC20Facet:", address(erc20Facet));
        console.log("AdminFacet:", address(adminFacet));
    }
}