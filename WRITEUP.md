AgentPay, My Design Decisions and Technical Considerations

A. Design Decisions

1. Spending limits are enforced by the contract. I designed the SpendingAccount file so that it gets the merchant and payment amount directly from the Checkout. This means that the agent doesn't get to decide how much to spend or who to pay. It only needs to provide the required intent ID.
2. All payments require exact approval. Instead of giving the contract unlimited or broad spending approval, I made it approve only the exact amount associated with only what's intended to being paid.
3. Withdrawals are handled separately, now, merchants can withdraw their own earnings and the fee owner can withdraw the collected fees(This keeps the payment process separate from withdrawing funds).
4. Transaction fee. The fee is fixed at deployment to 1%, with a maximum allowed fee of 10%(I chose 1% as a small fee and capped it at 10% to stop any excessive ones). I also used rounding down when calculating fees to avoid charging fractions of the smallest token unit.
5. Intents cannot be reused. Redemption is recorded on-chain. This ensures that restarting the server or application doesn't make an already used intent valid again.
6. Proof of purchase with every intent linked to a specific item, and the buyer has to sign the purchase request. This helps prevent someone else from using an intent without the buyer's authorisation.

B. Edge Cases I Considered

1. Intent expiry: If a transaction happens exactly at the expiry timestamp, it is rejected. Both payment and redemption are allowed only before the expiry time.(I've blocked double use seperately by the paid and redeemed flags)
2. Very large intents: Anyone can technically create an intent for a large amount. However, the SpendingAccount still checks the per-payment limit, daily spending limit and merchant allowlist before allowing payment.
3. Revoking an agent during a pending payment: If the owner revokes the agent while a payment transaction is pending, the outcome depends on which transaction gets processed first. The blockchain transaction order will always get to determine the result.
4. Token decimals, the system uses base units for tokens with 6 decimals. Since the fee calculation rounds down, payments below 100 base units won't generate a fee at 1%.
5. Blacklisted addresses: A blacklisted merchant cannot withdraw their funds, but other merchants can continue operating normally. However, blacklisting Checkout or the SpendingAccount itself would prevent payments from going through.

C. Threat Models
So, I also considered a few situations where things could go wrong:

1. If the agent's private key gets stolen: The attacker would still be restricted by the merchant allowlist and spending limits. The owner can also revoke the agent to prevent further authorised payments.
2. If the server or merchant is dishonest: The agent relies on the intent ID provided to it, so there is still some trust involved in the process. However, the SpendingAccount's limits help restrict how much can be lost.
3. If someone steals an intent ID, simply having the ID alone isn't enough to make a purchase. The buyer's signature is also required.
4. If the owner's private key gets stolen: This is something the current design does not protect against. An attacker with access to the owner's key could potentially take control of the account. This gives the person who has stole the key full control, including withdrawl of the account's funds

D. Known Limitations:
And there are still a many limitations in the current implementation, here's what I've found....

1. The daily spending limit uses a fixed time window. Because of this, spending can reach almost twice the configured daily limit around a window reset. (example spending right before the window closes and right after it opens again)
2. Refunds are not currently supported. If an intent is paid but never redeemed before expiry, the buyer loses access to those funds. 
3. If the agent is revoked after making a payment but before redemption, the redemption process is blocked.
4. The current implementation uses a single server process to hold merchant keys. The demo controls are also local, so this isn't yet designed for a distributed production environment.

E. What I'd Like to Improve Next
There are a few things I'd like to work on in the next iteration:

1. Refund support: Allow buyers to recover funds from intents that were paid for but never redeemed.
2. Rolling spending limits: Replace the fixed daily window with a rolling window to avoid the possibility of spending nearly twice the daily limit around a reset.
3. Gasless transactions: Introduce signed gasless orders so users don't have to handle gas fees for every interaction.

These improvements would make AgentPay more flexible and bring it closer to something that could be used beyond a controlled demo environment.


## Deployed (Base Sepolia)
- Checkout: `0x4b5Fd7DabCE6E00Cc06Ccf6396395c066a3cD1D6` (tx: `0xbb03669099cdfc867caf63fd57a57eff80300108ed8fcb469bfef3d76bbdbfcf`)
- SpendingAccount: `0x8348B88a53Ac510F035998f266cfaabFFa5f1165` (tx: `0x05acc8862768a485b990d1855a82d40590578c212302c56bb9ffa1d03b919412`)
- `setMerchant` tx: `0x7a6982d37879988566193af8aa06efb78c4e301bac933085fa7aa257938eb094`
- USDC (Base Sepolia): `0x036CbD53842c5426634e7929541eC2318f3dCF7e`
