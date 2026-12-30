# AgentPay
A stablecoin payment rail: HTTP 402 server, Checkout contract, spending-limited agent wallet, local market.

## Deployed (Base Sepolia)
Checkout: `TODO` | SpendingAccount: `TODO`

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
