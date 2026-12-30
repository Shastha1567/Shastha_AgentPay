// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {Script, console} from "forge-std/Script.sol";
import {Checkout} from "../contracts/src/Checkout.sol";
import {SpendingAccount} from "../contracts/src/SpendingAccount.sol";

contract Deploy is Script {
    function run() external {
        vm.startBroadcast(vm.envUint("OWNER_PRIVATE_KEY"));
        Checkout checkout = new Checkout(vm.envAddress("USDC_ADDRESS"), 100);
        SpendingAccount account = new SpendingAccount(checkout, vm.envAddress("AGENT_ADDRESS"), 10e6, 20e6);
        account.setMerchant(vm.envAddress("MERCHANT_ADDRESS"), true);
        vm.stopBroadcast();
        console.log("Checkout", address(checkout));
        console.log("SpendingAccount", address(account));
    }
}
