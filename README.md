# AgentPay
A stablecoin payment rail: HTTP 402 server, Checkout contract, spending-limited agent wallet, local market.

## Deployed (Base Sepolia)
Checkout: `0x4b5Fd7DabCE6E00Cc06Ccf6396395c066a3cD1D6` | SpendingAccount: `0x8348B88a53Ac510F035998f266cfaabFFa5f1165`
USDC (Base Sepolia): `0x036CbD53842c5426634e7929541eC2318f3dCF7e`
Tx hashes: Checkout `0xbb03669099cdfc867caf63fd57a57eff80300108ed8fcb469bfef3d76bbdbfcf`, SpendingAccount `0x05acc8862768a485b990d1855a82d40590578c212302c56bb9ffa1d03b919412`, setMerchant `0x7a6982d37879988566193af8aa06efb78c4e301bac933085fa7aa257938eb094`

## Run locally
Needs Node 20.6+ and Foundry. `npm install`, then `npm start`, then open http://127.0.0.1:3000

## Base Sepolia
1. Copy `.env.example` to `.env` and fill it (throwaway keys only). `MERCHANT_ADDRESS` is merchant A's address.
2. `set -a; source .env; set +a`
3. `forge script script/Deploy.s.sol --rpc-url $RPC_URL --broadcast --verify --etherscan-api-key <key>`
4. Put both addresses in `.env`. Send USDC to the SpendingAccount, and test ETH to the agent and both merchants.
5. `forge build`, `npm run server`, then in another terminal `npm run agent:testnet -- telemetry`

The market's buttons work locally only.

## Design and threat model
The contract enforces limits using Checkout's amount and merchant. Intents are bound to an item, and the buyer signs a proof so a public intent id is useless to others.
Known limits: fixed daily window allows up to 2x around a reset; no refunds; revoking after payment blocks redemption; one server process; demo API is local only.
Next: refunds, rolling window, signed orders.

AI tools were used to build this, as the task permits.
