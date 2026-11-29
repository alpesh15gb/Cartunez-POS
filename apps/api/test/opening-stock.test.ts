import { test } from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { createApp } from "../src/app.js";
import { connectDatabase, migrate } from "../src/db.js";
import { seed } from "../src/seed.js";

test("phone drafts and confirms opening stock, then a paired Windows station prints the requested labels", async () => {
  const db = await connectDatabase({ memory: true });
  await migrate(db);
  await seed(db);
  const app = await createApp(db);
  try {
    const login = await app.inject({ method: "POST", url: "/api/v1/auth/login",
      payload: { email: "owner@motorline.local", password: "MotorlineDemo123!" } });
    assert.equal(login.statusCode, 200, login.body);
    const headers = { authorization: "Bearer " + login.json().token };
    async function request(path: string, body?: object, status = 200) {
      const reply = await app.inject({ method: body ? "POST" : "GET", url: "/api/v1/" + path, payload: body, headers });
      assert.equal(reply.statusCode, status, path + ": " + reply.body);
      return reply.json();
    }
    const shelf = "opening-stock/bin-a1";
    await request("opening-stock/start", { binId: "bin-a1" });
    const entry = { quantity: 6, product: { name: "Showcase Lamp", partNumber: "SHOW-55W" }, transactionId: randomUUID() };
    const { product, line } = await request(shelf + "/line", entry);
    assert.equal(line.code, product.sku);
    assert.deepEqual(product.barcodes, [line.code]);
    assert.equal(line.copies, 6);
    assert.equal(product.salesStopped, true);
    assert.equal((await request(shelf + "/line", entry)).product.id, product.id);
    await request(shelf + "/line", { ...entry, transactionId: randomUUID() }, 409);
    assert.equal((await request(shelf)).shelf.lines.length, 1);
    const movements = async () => (await db.query(
      "SELECT quantity FROM stock_ledger WHERE product_id=$1 AND bin_id='bin-a1'", [product.id],
    )).rows.map(row => Number(row.quantity));
    assert.deepEqual(await movements(), []);
    await request(shelf + "/print", { transactionId: randomUUID() }, 400);
    const first = { productId: product.id, copies: 1, transactionId: randomUUID() };
    const single = await request(shelf + "/print", first);
    assert.equal((await request(shelf + "/print", first)).id, single.id);
    await request(shelf + "/confirm", {});
    await request(shelf + "/confirm", {});
    assert.deepEqual(await movements(), [6]);
    const batch = await request(shelf + "/print", { transactionId: randomUUID() });
    assert.equal(batch.copies, 5);
    await request(shelf + "/print", { transactionId: randomUUID() }, 400);
    await request("opening-stock/printer", { device: "windows-1", name: "ZDesigner GT800 (ZPL)" });
    await request("opening-stock/printer/claim", { device: "other-pc" }, 409);
    const { job } = await request("opening-stock/printer/claim", { device: "windows-1" });
    assert.equal(job.id, single.id);
    assert.equal(job.labels[0].code, line.code);
    const next = await request("opening-stock/printer/claim", { device: "windows-1" });
    assert.equal(next.job.id, batch.id);
    assert.equal((await request("opening-stock/printer/claim", { device: "windows-1" })).job, null);
    await request("opening-stock/printer/finish", { device: "other-pc", jobId: job.id, status: "sent" }, 403);
    await request("opening-stock/printer/finish", { device: "windows-1", jobId: job.id, status: "sent" });
    await request("opening-stock/printer/finish", { device: "windows-1", jobId: batch.id, status: "failed", error: "Offline" });
    assert.ok((await request(shelf)).jobs.some((j: any) => j.id === job.id && j.status === "sent"));
    const retry = await request(shelf + "/print", { jobId: batch.id, transactionId: randomUUID() });
    assert.equal(retry.copies, 5);
    await request(shelf + "/print", { transactionId: randomUUID() }, 400);
    assert.deepEqual(await movements(), [6]);
  } finally {
    await app.close();
    await db.close();
  }
});
