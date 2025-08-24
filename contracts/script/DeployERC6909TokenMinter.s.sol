// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import "forge-std/Script.sol";
import "../src/ERC6909.sol";
import "../src/EthBackedTokenMinter.sol";

contract DeployERC6909TokenMinter is Script {
    function run() public {
        vm.startBroadcast();
        ERC6909 erc6909 = new ERC6909();
        new ETHBackedTokenMinter(address(erc6909), 0x63420A1a11733c5596EA4C4E652f8006069075df);
        vm.stopBroadcast();
    }
}
