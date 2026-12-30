import { pub, addr, wallet, read, send, artifact, reason, usd, proofText } from "../server/chain.ts";

export async function buy(item: string, log: (msg: string, hash?: string) => void, beforePay?: () => Promise<void>) {
  const agent = wallet("AGENT_KEY", 1);
  const url = `http://127.0.0.1:${process.env.PORT || 3000}/items/${item}`;

  const first = await fetch(url);
  const offer: any = await first.json();
  if (first.status !== 402) throw new Error(offer.error || "expected HTTP 402");
  log(`402: intent #${offer.intentId} for ${usd(offer.amount)} USDC`, offer.hash);
  if (beforePay) await beforePay();

  const balance = await read(addr.usdc, "MockUSDC", "balanceOf", [addr.account]);
  if (balance < BigInt(offer.amount)) throw new Error(`not enough USDC: have ${usd(balance)}`);

  // estimating runs the contract's policy checks without sending anything
  const gas = await pub.estimateContractGas({
    account: agent.account, address: addr.account, abi: artifact("SpendingAccount").abi,
    functionName: "pay", args: [BigInt(offer.intentId)],
  });
  const eth = await pub.getBalance({ address: agent.account.address });
  if (eth < gas * (await pub.getGasPrice()) * 2n) throw new Error("not enough ETH for gas");
  log("budget, policy and gas checks passed");

  const hash = await send(agent, addr.account, "SpendingAccount", "pay", [BigInt(offer.intentId)]);
  log("paid through SpendingAccount", hash);

  const signature = await agent.signMessage({ message: proofText(offer.intentId) });
  const proof = { "x-intent-id": offer.intentId, "x-signature": signature };
  const res = await fetch(url, { headers: proof });
  const body: any = await res.json();
  if (!res.ok) throw new Error(body.error);
  log(`verified on-chain, content: ${body.content}`, body.hash);
  return { url, proof };
}

if (process.argv[1]?.endsWith("agent.ts")) {
  buy(process.argv[2] || "telemetry", (m, h) => console.log(m, h || ""))
    .catch((e) => { console.error("STOPPED:", reason(e)); process.exit(1); });
}
