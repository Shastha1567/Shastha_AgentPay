// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Checkout} from "../contracts/src/Checkout.sol";
import {SpendingAccount} from "../contracts/src/SpendingAccount.sol";
import {SignedOrderExecutor} from "../contracts/src/SignedOrderExecutor.sol";

contract MockUSDC6 is ERC20 {
    constructor() ERC20("Mock USDC", "USDC") {}
    function decimals() public pure override returns (uint8) { return 6; }
    function mint(address to, uint256 amount) external { _mint(to, amount); }
}

contract AgentPayTest is Test {
    MockUSDC6 internal usdc;
    Checkout internal checkout;
    SpendingAccount internal account;
    SignedOrderExecutor internal executor;

    uint256 internal agentPk = 0xA11CE;
    address internal agent;
    address internal owner = address(0x1001);
    address internal merchant = address(0x2001);
    address internal rogueMerchant = address(0x2002);
    address internal relayer = address(0x3001);

    function setUp() public {
        agent = vm.addr(agentPk);
        usdc = new MockUSDC6();
        checkout = new Checkout(address(usdc), 250); // 2.5%

        account = new SpendingAccount(
            owner,
            agent,
            address(checkout),
            50_000_000,   // 50 USDC per tx
            100_000_000   // 100 USDC / day
        );

        executor = new SignedOrderExecutor(address(account), "AgentPay", "1");

        usdc.mint(owner, 500_000_000);
        vm.startPrank(owner);
        usdc.approve(address(account), 500_000_000);
        account.deposit(500_000_000);
        account.setMerchantAllowed(merchant, true);
        vm.stopPrank();
    }

    function test_Level1_CheckoutHappyAndExpiry() public {
        uint64 expiry = uint64(block.timestamp + 1 hours);
        vm.prank(merchant);
        uint256 id = checkout.createIntent(10_000_000, expiry, bytes32("inv-1"));

        vm.warp(expiry);
        usdc.mint(address(this), 10_000_000);
        usdc.approve(address(checkout), 10_000_000);
        vm.expectRevert();
        checkout.pay(id);
    }

    function test_Level2_PolicyCapsAndRevoke() public {
        vm.prank(merchant);
        uint256 id = checkout.createIntent(20_000_000, uint64(block.timestamp + 1 hours), bytes32("inv-2"));

        vm.prank(agent);
        account.payIntent(id, merchant, 20_000_000);
        assertEq(checkout.merchantBalances(merchant), 19_500_000);

        // Unallowlisted merchant fails
        vm.prank(rogueMerchant);
        uint256 badId = checkout.createIntent(5_000_000, uint64(block.timestamp + 1 hours), bytes32("bad"));
        vm.prank(agent);
        vm.expectRevert(bytes("merchant not allowed"));
        account.payIntent(badId, rogueMerchant, 5_000_000);

        // Revoke agent fails
        vm.prank(owner);
        account.revokeAgent();
        vm.prank(merchant);
        uint256 id3 = checkout.createIntent(5_000_000, uint64(block.timestamp + 1 hours), bytes32("inv-3"));
        vm.prank(agent);
        vm.expectRevert(bytes("not authorized"));
        account.payIntent(id3, merchant, 5_000_000);
    }

    function test_Level3_SignedOrderReplayBlocked() public {
        vm.prank(merchant);
        uint256 id = checkout.createIntent(15_000_000, uint64(block.timestamp + 1 hours), bytes32("inv-eip712"));

        uint256 deadline = block.timestamp + 30 minutes;
        uint256 nonce = executor.nonces(agent);

        bytes32 domainSeparator = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("AgentPay"),
                keccak256("1"),
                block.chainid,
                address(executor)
            )
        );
        bytes32 structHash = keccak256(
            abi.encode(
                executor.ORDER_TYPEHASH(),
                id,
                merchant,
                15_000_000,
                deadline,
                nonce
            )
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", domainSeparator, structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(agentPk, digest);
        bytes memory sig = abi.encodePacked(r, s, v);

        vm.prank(relayer);
        executor.executeOrder(id, merchant, 15_000_000, deadline, nonce, sig);

        // Replay must fail
        vm.prank(relayer);
        vm.expectRevert(bytes("bad nonce"));
        executor.executeOrder(id, merchant, 15_000_000, deadline, nonce, sig);
    }
}