import { createPublicClient, createWalletClient, http } from "viem";
import { privateKeyToAccount, mnemonicToAccount } from "viem/accounts";
import { baseSepolia, foundry } from "viem/chains";
import { readFileSync, existsSync } from "node:fs";

export const LOCAL = !process.env.CHECKOUT_ADDRESS;
export const chain = LOCAL ? foundry : baseSepolia;
const rpc = LOCAL ? "http://127.0.0.1:8545" : process.env.RPC_URL;
export const pub = createPublicClient({ chain, transport: http(rpc), pollingInterval: 500 });

export const addr: any = LOCAL
  ? existsSync("deployment.json") ? JSON.parse(readFileSync("deployment.json", "utf8")) : {}
  : { checkout: process.env.CHECKOUT_ADDRESS, account: process.env.ACCOUNT_ADDRESS, usdc: process.env.USDC_ADDRESS };

// Local mode uses Anvil's well-known test mnemonic, so no keys live in the repo.
export function wallet(envName: string, index: number) {
  const key = LOCAL ? undefined : process.env[envName];
  if (!LOCAL && !key) throw new Error(`missing ${envName} in .env`);
  const account = key
    ? privateKeyToAccount(key as `0x${string}`)
    : mnemonicToAccount("test test test test test test test test test test test junk", { addressIndex: index });
  return createWalletClient({ account, chain, transport: http(rpc) });
}

export const artifact = (name: string) => JSON.parse(readFileSync(`out/${name}.sol/${name}.json`, "utf8"));

export const read = (address: any, name: string, functionName: string, args: any[] = []): Promise<any> =>
  pub.readContract({ address, abi: artifact(name).abi, functionName, args });

export async function send(w: any, address: any, name: string, functionName: string, args: any[] = []) {
  const { request } = await pub.simulateContract({ account: w.account, address, abi: artifact(name).abi, functionName, args });
  const hash = await w.writeContract(request);
  const receipt = await pub.waitForTransactionReceipt({ hash });
  if (receipt.status !== "success") throw new Error(`${functionName} reverted: ${hash}`);
  return hash;
}

export const reason = (e: any): string => e?.cause?.reason || e?.shortMessage || e.message;
export const usd = (v: any) => (Number(v) / 1e6).toFixed(2);
export const proofText = (id: any) => `AgentPay:${chain.id}:${addr.checkout}:${id}`;
