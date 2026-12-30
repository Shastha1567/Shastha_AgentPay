# Study notes

## Rules the code must never break
- An intent is paid once, before expiry, for its stored amount.
- Funds leave Checkout only when a merchant or fee owner pulls them.
- The agent supplies only an id; limits use the amount read from Checkout.

## Limits to admit in the PI
- Fixed window: up to 2x the daily limit can be spent around a reset.
- Revoke cannot undo a payment already included in a block.
- Intent ids are public: the server must make the agent sign its request and compare with account.agent().
- A paid intent that expires unredeemed is not refunded.
- A USDC-blacklisted merchant cannot withdraw; others can.

## Practise these changes yourself (run `forge test` after each)
1. Add a minimum payment amount.
2. Make expiry inclusive. Which test fails, and why?
3. Let the merchant extend an unpaid intent's expiry.
4. Add a per-merchant cap.
5. Let the owner change the fee within the cap. What risk does this add?
