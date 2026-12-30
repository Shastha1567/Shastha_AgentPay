// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {Test} from "forge-std/Test.sol";
import {Checkout} from "../contracts/src/Checkout.sol";
import {SpendingAccount} from "../contracts/src/SpendingAccount.sol";
import {MockUSDC} from "./mocks/MockUSDC.sol";

abstract contract Base is Test {
    MockUSDC usdc;
    Checkout checkout;
    address shop = makeAddr("shop");
    address buyer = makeAddr("buyer");

    function setUp() public virtual {
        usdc = new MockUSDC();
        checkout = new Checkout(address(usdc), 100); // 1%
        usdc.mint(buyer, 1000e6);
        vm.prank(buyer);
        usdc.approve(address(checkout), type(uint256).max);
    }

    function _intent(uint256 amount) internal returns (uint256) {
        vm.prank(shop);
        return checkout.createIntent(amount, block.timestamp + 1 hours, "ref");
    }
}
