// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {Base} from "./Base.t.sol";

contract CheckoutTest is Base {
    function _pay(uint256 id) internal {
        vm.prank(buyer);
        checkout.pay(id);
    }

    function test_payAndWithdraw() public {
        _pay(_intent(10e6));
        vm.prank(shop);
        checkout.withdraw();
        checkout.withdrawFees();
        assertEq(usdc.balanceOf(shop), 9_900_000);
        assertEq(usdc.balanceOf(address(this)), 100_000);
    }

    function test_oneSecondBeforeExpiryWorks() public {
        uint256 id = _intent(1e6);
        vm.warp(block.timestamp + 1 hours - 1);
        _pay(id);
    }

    function test_exactExpiryFails() public {
        uint256 id = _intent(1e6);
        vm.warp(block.timestamp + 1 hours);
        vm.expectRevert("expired");
        _pay(id);
    }

    function test_doublePayFails() public {
        uint256 id = _intent(1e6);
        _pay(id);
        vm.expectRevert("already paid");
        _pay(id);
    }

    function test_tooLittleAllowanceFails() public {
        uint256 id = _intent(2e6);
        vm.prank(buyer);
        usdc.approve(address(checkout), 1e6);
        vm.expectRevert();
        _pay(id);
    }

    function test_feeRoundsDown() public {
        _pay(_intent(99));
        assertEq(checkout.accruedFees(), 0);
        assertEq(checkout.merchantBalances(shop), 99);
    }

    function test_cancel() public {
        uint256 id = _intent(1e6);
        vm.expectRevert("not merchant");
        checkout.cancelIntent(id);
        vm.prank(shop);
        checkout.cancelIntent(id);
        vm.expectRevert("cancelled");
        _pay(id);
    }

    function test_redeemOnlyOnceByMerchant() public {
        uint256 id = _intent(1e6);
        _pay(id);
        vm.expectRevert("not merchant");
        checkout.redeem(id);
        vm.startPrank(shop);
        checkout.redeem(id);
        vm.expectRevert("already redeemed");
        checkout.redeem(id);
    }

    function test_feeCap() public {
        vm.expectRevert("fee too high");
        new CheckoutHarness(address(usdc));
    }
}

import {Checkout} from "../contracts/src/Checkout.sol";
contract CheckoutHarness is Checkout {
    constructor(address u) Checkout(u, 1001) {}
}
