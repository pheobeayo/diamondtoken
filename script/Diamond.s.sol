// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import "../src/DiamondToken.sol";

contract DeployCompleteDiamond is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        console.log("Deploying with account:", deployer);
        console.log("Account balance:", deployer.balance);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // Deploy all facets
        console.log("\n=== Deploying Facets ===");
        
        DiamondCutFacet diamondCutFacet = new DiamondCutFacet(deployer);
        console.log("DiamondCutFacet:", address(diamondCutFacet));
        
        DiamondLoupeFacet diamondLoupeFacet = new DiamondLoupeFacet();
        console.log("DiamondLoupeFacet:", address(diamondLoupeFacet));
        
        ERC20Facet erc20Facet = new ERC20Facet();
        console.log("ERC20Facet:", address(erc20Facet));
        
        AdminFacet adminFacet = new AdminFacet(deployer);
        console.log("AdminFacet:", address(adminFacet));
        
        SwapFacet swapFacet = new SwapFacet();
        console.log("SwapFacet:", address(swapFacet));
        
        MultiSigFacet multiSigFacet = new MultiSigFacet();
        console.log("MultiSigFacet:", address(multiSigFacet));
        
        LogoFacet logoFacet = new LogoFacet();
        console.log("LogoFacet:", address(logoFacet));
        
        // Deploy Diamond with updated constructor (without mint)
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
        
        console.log("Diamond deployed:", address(diamond));
        
        // Add new facets via diamond cut
        console.log("\n=== Adding New Facets ===");
        
        // Prepare selectors for SwapFacet
        bytes4[] memory swapSelectors = new bytes4[](8);
        swapSelectors[0] = SwapFacet.initializeSwap.selector;
        swapSelectors[1] = SwapFacet.swapETHForTokens.selector;
        swapSelectors[2] = SwapFacet.setSwapRate.selector;
        swapSelectors[3] = SwapFacet.setSwapEnabled.selector;
        swapSelectors[4] = SwapFacet.getSwapRate.selector;
        swapSelectors[5] = SwapFacet.getTotalETHSwapped.selector;
        swapSelectors[6] = SwapFacet.getUserSwapped.selector;
        swapSelectors[7] = SwapFacet.isSwapEnabled.selector;
        
        // Prepare selectors for MultiSigFacet
        bytes4[] memory multiSigSelectors = new bytes4[](15);
        multiSigSelectors[0] = MultiSigFacet.initializeMultiSig.selector;
        multiSigSelectors[1] = MultiSigFacet.submitTransaction.selector;
        multiSigSelectors[2] = MultiSigFacet.confirmTransaction.selector;
        multiSigSelectors[3] = MultiSigFacet.executeTransaction.selector;
        multiSigSelectors[4] = MultiSigFacet.revokeConfirmation.selector;
        multiSigSelectors[5] = MultiSigFacet.addOwner.selector;
        multiSigSelectors[6] = MultiSigFacet.removeOwner.selector;
        multiSigSelectors[7] = MultiSigFacet.changeConfirmationRequirement.selector;
        multiSigSelectors[8] = MultiSigFacet.getOwners.selector;
        multiSigSelectors[9] = MultiSigFacet.getTransactionCount.selector;
        multiSigSelectors[10] = MultiSigFacet.getTransaction.selector;
        multiSigSelectors[11] = MultiSigFacet.isConfirmed.selector;
        multiSigSelectors[12] = MultiSigFacet.getConfirmationCount.selector;
        multiSigSelectors[13] = MultiSigFacet.getNumConfirmationsRequired.selector;
        multiSigSelectors[14] = MultiSigFacet.isMultiSigOwner.selector;
        
        // Prepare selectors for LogoFacet
        bytes4[] memory logoSelectors = new bytes4[](2);
        logoSelectors[0] = LogoFacet.tokenURI.selector;
        logoSelectors[1] = LogoFacet.getLogo.selector;
        
        // Build diamond cut
        IDiamondCut.FacetCut[] memory cut = new IDiamondCut.FacetCut[](3);
        
        cut[0] = IDiamondCut.FacetCut({
            facetAddress: address(swapFacet),
            action: IDiamondCut.FacetCutAction.Add,
            functionSelectors: swapSelectors
        });
        
        cut[1] = IDiamondCut.FacetCut({
            facetAddress: address(multiSigFacet),
            action: IDiamondCut.FacetCutAction.Add,
            functionSelectors: multiSigSelectors
        });
        
        cut[2] = IDiamondCut.FacetCut({
            facetAddress: address(logoFacet),
            action: IDiamondCut.FacetCutAction.Add,
            functionSelectors: logoSelectors
        });
        
        // Execute diamond cut
        IDiamondCut(address(diamond)).diamondCut(cut, address(0), "");
        console.log("New facets added to Diamond");
        
        // Initialize SwapFacet
        console.log("\n=== Initializing Facets ===");
        
        SwapFacet diamondAsSwap = SwapFacet(address(diamond));
        uint256 swapRate = 1000 * (10 ** 18); // 1 ETH = 1000 tokens
        diamondAsSwap.initializeSwap(swapRate);
        console.log("SwapFacet initialized. Rate: 1 ETH = 1000 DMD");
        
        // Initialize MultiSigFacet
        // IMPORTANT: Update these addresses with your actual multisig owners
        address[] memory owners = new address[](3);
        owners[0] = deployer;
        owners[1] = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8; // Example address
        owners[2] = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC; // Example address
        
        uint256 requiredConfirmations = 2;
        
        MultiSigFacet diamondAsMultiSig = MultiSigFacet(address(diamond));
        diamondAsMultiSig.initializeMultiSig(owners, requiredConfirmations);
        console.log("MultiSigFacet initialized. Owners:", owners.length, "Required:", requiredConfirmations);
        
        vm.stopBroadcast();
        
        // Verification
        console.log("\n=== Deployment Verification ===");
        
        DiamondLoupeFacet loupe = DiamondLoupeFacet(address(diamond));
        IDiamondLoupe.Facet[] memory facets = loupe.facets();
        console.log("Total facets:", facets.length);
        
        ERC20Facet diamondAsERC20 = ERC20Facet(address(diamond));
        console.log("\nToken Details:");
        console.log("Name:", diamondAsERC20.name());
        console.log("Symbol:", diamondAsERC20.symbol());
        console.log("Decimals:", diamondAsERC20.decimals());
        console.log("Total Supply:", diamondAsERC20.totalSupply());
        
        console.log("\nSwap Details:");
        console.log("Swap Rate:", diamondAsSwap.getSwapRate());
        console.log("Swap Enabled:", diamondAsSwap.isSwapEnabled());
        
        console.log("\nMultiSig Details:");
        console.log("Owners:", diamondAsMultiSig.getOwners().length);
        console.log("Required Confirmations:", diamondAsMultiSig.getNumConfirmationsRequired());
        
        // Print summary
        console.log("\n=== Deployment Complete ===");
        console.log("Save these addresses:\n");
        console.log("Diamond:", address(diamond));
        console.log("DiamondCutFacet:", address(diamondCutFacet));
        console.log("DiamondLoupeFacet:", address(diamondLoupeFacet));
        console.log("ERC20Facet:", address(erc20Facet));
        console.log("AdminFacet:", address(adminFacet));
        console.log("SwapFacet:", address(swapFacet));
        console.log("MultiSigFacet:", address(multiSigFacet));
        console.log("LogoFacet:", address(logoFacet));
        
        console.log("\n=== Features ===");
        console.log("1. ERC20 Token: Transfer, approve, allowance");
        console.log("2. Token Swapping: Swap ETH for DMD tokens");
        console.log("3. MultiSig Wallet: Multisignature governance");
        console.log("4. On-chain Logo: SVG logo accessible on-chain");
        console.log("5. Admin Functions: Withdraw tokens, sweep ETH");
        console.log("6. Diamond Standard: Upgradeable via diamondCut");
        
        console.log("\n=== Quick Start ===");
        console.log("To swap ETH for tokens:");
        console.log('cast send', address(diamond), '"swapETHForTokens()" --value 0.1ether');
        console.log("\nTo view your balance:");
        console.log('cast call', address(diamond), '"balanceOf(address)"', deployer);
        console.log("\nTo view the logo:");
        console.log('cast call', address(diamond), '"getLogo()"');
    }
}

// Helper script to display all addresses
contract DisplayAddresses is Script {
    address constant DIAMOND = 0x0000000000000000000000000000000000000000; // UPDATE
    
    function run() external view {
        require(DIAMOND != address(0), "Update DIAMOND address!");
        
        console.log("=== Diamond Contract Addresses ===\n");
        
        DiamondLoupeFacet loupe = DiamondLoupeFacet(DIAMOND);
        IDiamondLoupe.Facet[] memory facets = loupe.facets();
        
        console.log("Diamond:", DIAMOND);
        console.log("Total Facets:", facets.length);
        console.log("\nFacet Addresses:");
        
        for (uint i = 0; i < facets.length; i++) {
            console.log("Facet", i + 1, ":", facets[i].facetAddress);
            console.log("  Functions:", facets[i].functionSelectors.length);
        }
    }
}