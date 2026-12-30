import { createServer } from "node:http";
import { spawn, execSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { zeroAddress } from "viem";
import { LOCAL, pub, addr, wallet, read, send, artifact, reason } from "./chain.ts";
import { handleItem, shops, ITEMS } from "./merchant.ts";
import { buy } from "../agent/agent.ts";

const PORT = Number(process.env.PORT || 3000);
const owner = LOCAL ? wallet("OWNER_PRIVATE_KEY", 0) : null;
const agentAddress = LOCAL ? wallet("AGENT_KEY", 1).account.address : process.env.AGENT_ADDRESS;
let feed: any[] = [];
let snapshot: any;
let busy = false;
const log = (msg: string, hash?: string) => { feed.push({ msg, hash }); };
const rpc = (method: string, params: any[] = []) => pub.request({ method, params } as any);
const policy = (cap: bigint, daily: bigint) => send(owner, addr.account, "SpendingAccount", "setPolicy", [cap, daily]);

async function deploy(name: string, args: any[]) {
  const a = artifact(name);
  const hash = await owner!.deployContract({ abi: a.abi, bytecode: a.bytecode.object, args });
  return (await pub.waitForTransactionReceipt({ hash })).contractAddress;
}

async function setupLocal() {
  execSync("forge build", { stdio: "inherit" });
  const anvil = spawn("anvil", ["--silent"], { stdio: "inherit" });
  process.on("exit", () => anvil.kill());
  process.on("SIGINT", () => process.exit());
  await new Promise((r) => setTimeout(r, 1500));
  addr.usdc = await deploy("MockUSDC", []);
  addr.checkout = await deploy("Checkout", [addr.usdc, 100n]);
  addr.account = await deploy("SpendingAccount", [addr.checkout, agentAddress, 10_000_000n, 20_000_000n]);
  await send(owner, addr.usdc, "MockUSDC", "mint", [addr.account, 100_000_000n]);
  await send(owner, addr.account, "SpendingAccount", "setMerchant", [shops.A.account.address, true]);
  writeFileSync("deployment.json", JSON.stringify(addr));
  snapshot = await rpc("evm_snapshot");
}

const scenarios: any = {
  success: () => buy("telemetry", log),
  cap: async () => {
    await policy(5_000_000n, 20_000_000n);
    try { await buy("batch", log); } finally { await policy(10_000_000n, 20_000_000n); }
  },
  daily: async () => { for (let i = 0; i < 3; i++) await buy("batch", log); },
  merchant: () => buy("report", log),
  revoke: async () => {
    await send(owner, addr.account, "SpendingAccount", "setAgent", [zeroAddress]);
    log("owner revoked the agent");
    await buy("telemetry", log);
  },
  expired: () => buy("telemetry", log, async () => {
    await rpc("evm_increaseTime", [301]);
    await rpc("evm_mine");
    log("clock moved past expiry");
  }),
  double: async () => {
    const { url, proof } = await buy("telemetry", log);
    const body: any = await (await fetch(url, { headers: proof })).json();
    log(`second redeem refused: ${body.error}`);
  },
  reset: async () => {
    await rpc("evm_revert", [snapshot]);
    snapshot = await rpc("evm_snapshot");
    feed = [];
  },
};

async function state() {
  const acct = (fn: string, args: any[] = []) => read(addr.account, "SpendingAccount", fn, args);
  const bal = (a: any) => read(addr.usdc, "MockUSDC", "balanceOf", [a]);
  const now = (await pub.getBlock()).timestamp;

  const intents = [];
  const next = await read(addr.checkout, "Checkout", "nextIntentId");
  for (let id = next - 1n; id > 0n && id > next - 11n; id--) {
    const it = await read(addr.checkout, "Checkout", "getIntent", [id]);
    const status = it.redeemed ? "redeemed" : it.paid ? "paid" : it.cancelled ? "cancelled" : now >= it.expiry ? "expired" : "created";
    intents.push({ id, amount: it.amount, status });
  }

  const latest = await pub.getBlockNumber();
  const events: any[] = await pub.getContractEvents({
    address: addr.account, abi: artifact("SpendingAccount").abi,
    fromBlock: LOCAL ? 0n : latest > 2000n ? latest - 2000n : 0n,
  });

  const windowOver = now >= (await acct("windowStart")) + 86400n;
  return {
    local: LOCAL, feed, intents, items: ITEMS,
    policy: {
      cap: await acct("perTxCap"), daily: await acct("dailyLimit"),
      spent: windowOver ? 0n : await acct("spentInWindow"),
      paused: await acct("paused"), agent: await acct("agent"),
      shopA: await acct("allowedMerchant", [shops.A.account.address]),
      shopB: await acct("allowedMerchant", [shops.B.account.address]),
    },
    balances: {
      owner: await bal(await acct("owner")), agentKey: await bal(agentAddress), account: await bal(addr.account),
      merchantA: await bal(shops.A.account.address), merchantB: await bal(shops.B.account.address),
      checkout: await bal(addr.checkout),
    },
    history: events.map((e) => ({ name: e.eventName, args: e.args, hash: e.transactionHash })).reverse(),
  };
}

// Owner controls. Local demo only.
async function ownerAction(action: string, q: URLSearchParams) {
  const set = (fn: string, args: any[]) => send(owner, addr.account, "SpendingAccount", fn, args);
  if (action === "pause") return set("setPaused", [!(await read(addr.account, "SpendingAccount", "paused"))]);
  if (action === "revoke") return set("setAgent", [zeroAddress]);
  if (action === "restore") return set("setAgent", [agentAddress]);
  if (action === "limits") return policy(BigInt(Number(q.get("cap")) * 1e6), BigInt(Number(q.get("daily")) * 1e6));
  if (action === "allow") {
    const shop = shops[q.get("shop")!].account.address;
    return set("setMerchant", [shop, !(await read(addr.account, "SpendingAccount", "allowedMerchant", [shop]))]);
  }
}

if (LOCAL) await setupLocal();

createServer(async (req, res) => {
  const url = new URL(req.url!, "http://x");
  const [, a, b, c] = url.pathname.split("/");
  const reply = (status: number, body: any) => {
    res.writeHead(status, { "content-type": "application/json" });
    res.end(JSON.stringify(body, (_, v) => (typeof v === "bigint" ? String(v) : v)));
  };
  try {
    if (url.pathname === "/") {
      res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
      return res.end(readFileSync("frontend/index.html"));
    }
    if (a === "items") { const r = await handleItem(b, req.headers); return reply(r.status, r.body); }
    if (a === "tx") return reply(200, await pub.getTransactionReceipt({ hash: b as any }));
    if (url.pathname === "/api/state") return reply(200, await state());
    if (LOCAL && a === "api" && req.method === "POST") {
      if (busy) return reply(409, { error: "another action is running" });
      busy = true;
      try {
        if (b === "scenario") await scenarios[c]();
        if (b === "buy") await buy(c, log);
        if (b === "owner") await ownerAction(c, url.searchParams);
      } catch (e) { log(`REJECTED: ${reason(e)}`); }
      finally { busy = false; }
      return reply(200, { ok: true });
    }
    reply(404, { error: "not found" });
  } catch (e) { reply(500, { error: reason(e) }); }
}).listen(PORT, "127.0.0.1", () => console.log(`Market: http://127.0.0.1:${PORT}`));
