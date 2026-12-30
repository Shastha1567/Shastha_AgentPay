# Test, record, defend

## Test
`forge test` (17 pass), `npm start`, then each button, pressing reset between them.
Expected: success delivers; cap "over tx cap"; daily "over daily limit"; merchant "merchant not allowed"; revoke "not agent"; expired "expired"; double "already redeemed".

## Video (3-4 min)
Architecture 30s, success with tx links and state panel, each failure, then `forge test`.

## Likely PI questions (practise aloud)
- Why read the amount from Checkout? The agent could lie about it.
- What happens at the expiry second? Rejected: the check is `<`.
- Revoke while a payment is pending? Whichever is mined first wins.
- Why pull withdrawals? One blocked merchant can't stop payments.
- Why approve the exact amount? Nothing extra is left to be pulled.
- Why sign the proof? Intent ids are public.
- Malicious huge intent? Caps and allowlist stop it.
- Where is reentrancy a risk? Token calls; state is updated first and guarded.
- What would you improve? Refunds, rolling window.

## Likely live changes (where to edit)
- Minimum amount: `createIntent`.
- Per-merchant cap: mapping + check in `SpendingAccount.pay`.
- New item: `ITEMS` in server/merchant.ts.
- New scenario: `scenarios` in server/index.ts, plus the button list in index.html.
- New owner button: `ownerAction` and the Owner panel.
After each, run `forge test`.

## Good to improve yourself
UI layout, clearer messages, more tests (withdrawFees access, unredeemed expiry), README wording.
## Don't loosen
Payment checks in `pay`, redeem-once, the signature check, keys kept in .env.
