// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {Base} from "./Base.t.sol";
import {SpendingAccount} from "../contracts/src/SpendingAccount.sol";

contract SpendingAccountTest is Base {
    SpendingAccount account;
    address agent = makeAddr("agent");

    function setUp() public override {
        super.setUp();
        account = new SpendingAccount(checkout, agent, 10e6, 20e6);
        account.setMerchant(shop, true);
        usdc.mint(address(account), 100e6);
    }

    function _pay(uint256 amount, string memory err) internal {
        uint256 id = _intent(amount);
        if (bytes(err).length > 0) vm.expectRevert(bytes(err));
        vm.prank(agent);
        account.pay(id);
    }

    function test_agentPays() public {
        _pay(8e6, "");
        assertEq(account.spentInWindow(), 8e6);
    }

    function test_txCap() public { _pay(10e6 + 1, "over tx cap"); }

    function test_dailyLimitAndRollover() public {
        _pay(10e6, "");
        _pay(10e6, "");
        _pay(1, "over daily limit");
        vm.warp(account.windowStart() + 1 days - 1);
        _pay(1, "over daily limit");
        vm.warp(account.windowStart() + 1 days);
        _pay(10e6, "");
    }

    function test_allowlist() public {
        account.setMerchant(shop, false);
        _pay(1e6, "merchant not allowed");
    }

    function test_pause() public {
        account.setPaused(true);
        _pay(1e6, "paused");
    }

    function test_revoke() public {
        account.setAgent(address(0));
        _pay(1e6, "not agent");
    }

    function test_onlyOwner() public {
        vm.prank(agent);
        vm.expectRevert("not owner");
        account.setPolicy(type(uint256).max, type(uint256).max);
    }

    function testFuzz_limits(uint256 a, uint256 b, uint256 c) public {
        uint256[3] memory amounts = [bound(a, 1, 30e6), bound(b, 1, 30e6), bound(c, 1, 30e6)];
        for (uint256 i; i < 3; i++) {
            uint256 id = _intent(amounts[i]);
            vm.prank(agent);
            try account.pay(id) {
                assertLe(amounts[i], 10e6);
            } catch {}
            assertLe(account.spentInWindow(), 20e6);
            assertEq(usdc.balanceOf(address(account)), 100e6 - account.spentInWindow());
        }
    }
}
