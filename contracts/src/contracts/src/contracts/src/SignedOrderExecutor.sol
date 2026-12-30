// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

interface ISpendingAccount {
    function agent() external view returns (address);
    function payIntent(uint256 intentId, address merchant, uint256 amount) external;
}

contract SignedOrderExecutor is EIP712 {
    using ECDSA for bytes32;

    bytes32 public constant ORDER_TYPEHASH =
        keccak256("PaymentOrder(uint256 intentId,address merchant,uint256 amount,uint256 deadline,uint256 nonce)");

    ISpendingAccount public immutable account;
    mapping(address => uint256) public nonces;

    event OrderExecuted(address indexed signer, uint256 indexed intentId, uint256 nonce, address relayer);

    constructor(address _account, string memory name, string memory version) EIP712(name, version) {
        require(_account != address(0), "zero account");
        account = ISpendingAccount(_account);
    }

    function executeOrder(
        uint256 intentId,
        address merchant,
        uint256 amount,
        uint256 deadline,
        uint256 nonce,
        bytes calldata signature
    ) external {
        require(block.timestamp <= deadline, "expired order");
        address signer = account.agent();
        require(signer != address(0), "agent revoked");
        require(nonce == nonces[signer], "bad nonce");

        bytes32 structHash = keccak256(abi.encode(ORDER_TYPEHASH, intentId, merchant, amount, deadline, nonce));
        bytes32 digest = _hashTypedDataV4(structHash);
        address recovered = ECDSA.recover(digest, signature);
        require(recovered == signer, "bad signature");

        nonces[signer] = nonce + 1;
        account.payIntent(intentId, merchant, amount);

        emit OrderExecuted(signer, intentId, nonce, msg.sender);
    }
}