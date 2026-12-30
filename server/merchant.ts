import { keccak256, toBytes, parseEventLogs, recoverMessageAddress } from "viem";
import { pub, addr, wallet, read, send, artifact, reason, proofText } from "./chain.ts";

export const shops: any = { A: wallet("MERCHANT_A_KEY", 2), B: wallet("MERCHANT_B_KEY", 3) };

export const ITEMS: any = {
  telemetry: { name: "SensorStream live reading", price: 2_000_000n, shop: "A", data: "temp=31.4C humidity=62%" },
  batch: { name: "SensorStream batch snippet", price: 8_000_000n, shop: "A", data: "[31.4, 31.6, 31.9, 32.0]" },
  report: { name: "UnverifiedBroker report", price: 15_000_000n, shop: "B", data: "Unverified market report" },
};

export async function handleItem(key: string, headers: any) {
  const item = ITEMS[key];
  if (!item) return { status: 404, body: { error: "no such item" } };
  const shop = shops[item.shop];
  const ref = keccak256(toBytes(key));
  const id = headers["x-intent-id"];

  if (!id) {
    const block = await pub.getBlock({ blockTag: "pending" });
    const hash = await send(shop, addr.checkout, "Checkout", "createIntent", [item.price, block.timestamp + 300n, ref]);
    const receipt = await pub.getTransactionReceipt({ hash });
    const [log]: any = parseEventLogs({ abi: artifact("Checkout").abi, logs: receipt.logs, eventName: "IntentCreated" });
    return { status: 402, body: { intentId: String(log.args.id), amount: String(item.price), hash } };
  }

  try {
    const it = await read(addr.checkout, "Checkout", "getIntent", [BigInt(id)]);
    // a cheap intent must not unlock an expensive item
    if (it.merchant !== shop.account.address || it.amount !== item.price || it.referenceId !== ref)
      return { status: 403, body: { error: "intent is for a different item" } };
    if (!it.paid) return { status: 402, body: { error: "not paid" } };

    const signer = await recoverMessageAddress({ message: proofText(id), signature: headers["x-signature"] });
    const allowed = await read(it.payer, "SpendingAccount", "agent").catch(() => it.payer);
    if (signer !== allowed) return { status: 403, body: { error: "not the buyer" } };

    // the contract rejects expired or already redeemed intents
    const hash = await send(shop, addr.checkout, "Checkout", "redeem", [BigInt(id)]);
    return { status: 200, body: { content: item.data, hash } };
  } catch (e) {
    return { status: 409, body: { error: reason(e) } };
  }
}
