import type { FastifyInstance } from "fastify";
import { buildProduct, CatalogCodes } from "../catalog.js";
import { getRecord, putRecord, records, type Database, type RecordData } from "../db.js";
import { adjust, allow, audit, fail, id, integer, normalize, now, scoped, text, type Actor } from "../domain.js";
import { noTax } from "../settings.js";
import type { Post } from "./types.js";

const operators = ["owner", "manager", "inventory"];
const managers = ["owner", "manager"];
const shelfKind = "openingShelf";
const printerKind = "openingPrinter";
const jobKind = "openingLabelJob";

type Label = { productId: string; name: string; code: string; copies: number };
type Line = Label & { sku: string; quantity: number; serials: string[]; needsReview: boolean; posted?: boolean };

async function sellableBin(db: Database, actor: Actor, binId: string) {
  const bin = await scoped(db, actor, "location", binId);
  if (bin.kind !== "sellable") fail("Choose a sellable showcase bin.");
  return bin;
}

async function requireOpeningBalance(db: Database, actor: Actor, product: RecordData, binId: string) {
  if (product.type === "service" || product.onlineOnly) fail("Choose a physical shop product.");
  const { rows } = await db.query(
    `SELECT 1 WHERE EXISTS (SELECT 1 FROM stock WHERE organization_id=$1 AND branch_id=$2 AND bin_id=$3 AND product_id=$4 AND quantity<>0)
      OR EXISTS (SELECT 1 FROM stock_ledger WHERE organization_id=$1 AND branch_id=$2 AND bin_id=$3 AND product_id=$4)`,
    [actor.organizationId, actor.branchId, binId, product.id],
  );
  if (rows.length) fail(`${product.name} already has stock history in this bin. Use Stock counts to reconcile it.`, 409);
}

function printStatus(job: RecordData) {
  return job.status === "sending" && Date.now() - Date.parse(job.claimedAt) >= 120000 ? "check-printer" : job.status;
}

function jobSummary(job: RecordData) {
  return { id: job.id, status: printStatus(job), copies: job.copies, createdAt: job.createdAt, error: job.error };
}

async function shelfJobs(db: Database, actor: Actor, shelfId: string, recent = false) {
  const { rows } = await db.query(
    `SELECT data FROM records WHERE organization_id=$1 AND branch_id=$2 AND kind=$3 AND data->>'shelfId'=$4
       ORDER BY created_at DESC,id DESC${recent ? " LIMIT 30" : ""}`,
    [actor.organizationId, actor.branchId, jobKind, shelfId],
  );
  return rows.map(row => row.data as RecordData);
}

async function queueLabels(db: Database, actor: Actor, shelfId: string, labels: Label[], originalJobId?: string) {
  if (!labels.length) fail("There are no remaining shelf labels to queue.");
  const copies = labels.reduce((sum, line) => sum + line.copies, 0);
  const job = await putRecord(db, actor.organizationId, jobKind, {
    id: id("labels"), branchId: actor.branchId, shelfId, status: "queued", createdAt: now(), copies, originalJobId,
    labels: labels.map(({ productId, name, code, copies }) => ({ productId, name, code, copies })),
  }, actor.branchId);
  return jobSummary(job);
}

async function createProduct(db: Database, actor: Actor, input: RecordData, shelfId: string, requireSaleReady = false) {
  const barcode = text(input.barcode ?? "", "barcode", false, 100);
  const settings = await getRecord(db, actor.organizationId, "settings", "settings");
  const active = await records(db, actor.organizationId, "product");
  const partNumber = normalize(input.partNumber);
  const brand = normalize(input.brand);
  const match = partNumber && active.find(p =>
    [p.partNumber, p.sku, ...(p.oemReferences ?? []), ...(p.supplierReferences ?? [])].some(code => normalize(code) === partNumber) &&
    (!brand || !p.brand || normalize(p.brand) === brand));
  if (match) fail(`${match.name} already uses this part number. Select it from the product search.`, 409);
  if (active.some(p => normalize(p.name) === normalize(input.name) && (requireSaleReady || normalize(p.brand) === brand) &&
    (!partNumber || !p.partNumber)))
    fail("A product with this name and brand already exists. Search for it or enter a distinct part number.", 409);
  const product = buildProduct({
    name: input.name, partNumber: input.partNumber, brand: input.brand, category: input.category,
    cost: input.cost, retailPrice: input.retailPrice, wholesalePrice: requireSaleReady ? input.retailPrice : undefined,
    hsnSac: input.hsnSac, serialTracked: input.serialTracked === true,
    taxRate: noTax(settings) ? 0 : input.taxRate, barcodes: barcode ? [barcode] : [],
  }, undefined, noTax(settings) ? 0 : 1800);
  if (!barcode) product.barcodes = [product.sku];
  new CatalogCodes([...active, ...await records(db, actor.organizationId, "removedProduct")]).check(product);
  if (!product.retailPrice || (settings?.taxScheme === "india-gst" && (!product.hsnSac || input.taxRate == null)))
    product.salesStopped = true;
  if (requireSaleReady && product.salesStopped)
    fail("Enter a selling price and the required tax details before saving and printing.");
  await putRecord(db, actor.organizationId, "product", product);
  await audit(db, actor, "product", product.id, "Created during opening stock", { shelfId });
  return product;
}

export function openingStockRoutes(app: FastifyInstance, db: Database, post: Post) {
  app.get("/api/v1/opening-stock", async (request: any) => {
    const actor: Actor = request.actor;
    allow(actor, operators);
    const shelves = await records(db, actor.organizationId, shelfKind, actor.branchId);
    const printer = await getRecord(db, actor.organizationId, printerKind, actor.branchId);
    return {
      shelves: shelves.map(shelf => ({ id: shelf.id, status: shelf.status, count: shelf.lines.length,
        pending: shelf.status === "confirmed" ? 0 : (shelf.lines as Line[]).filter(line => !line.posted).length })),
      printer: printer ? { name: printer.name, lastSeen: printer.lastSeen } : null,
    };
  });

  app.get("/api/v1/opening-stock/:id", async (request: any) => {
    const actor: Actor = request.actor;
    allow(actor, operators);
    return db.readSnapshot(async tx => ({
      shelf: await scoped(tx, actor, shelfKind, request.params.id),
      jobs: (await shelfJobs(tx, actor, request.params.id, true)).map(jobSummary),
    }));
  });

  post("opening-stock/start", async (tx, actor, body) => {
    allow(actor, operators);
    const bin = await sellableBin(tx, actor, body.binId);
    const existing = await getRecord(tx, actor.organizationId, shelfKind, bin.id);
    return existing ?? putRecord(tx, actor.organizationId, shelfKind, {
      id: bin.id, branchId: actor.branchId, status: "draft", startedAt: now(), lines: [],
    }, actor.branchId);
  });

  post("opening-stock/:id/save-print", async (tx, actor, body, { id: shelfId }) => {
    allow(actor, managers);
    text(body.transactionId, "transaction ID", true, 100);
    const shelf = await scoped(tx, actor, shelfKind, shelfId);
    await sellableBin(tx, actor, shelfId);
    const quantity = integer(body.quantity, "Quantity", 1, 99999);
    const retailPrice = integer(body.retailPrice, "Selling price", 1);
    const product = await createProduct(tx, actor, {
      name: body.name, retailPrice, hsnSac: body.hsnSac, taxRate: body.taxRate,
    }, shelfId, true);
    const line: Line = {
      productId: product.id, name: product.name, sku: product.sku, code: product.barcodes[0],
      quantity, copies: quantity, serials: [], needsReview: false, posted: true,
    };
    await adjust(tx, actor, product.id, shelfId, quantity, "Opening stock", "opening:" + shelfId);
    await audit(tx, actor, "opening-stock", shelfId, "Saved opening stock and queued labels", { productId: product.id, quantity });
    await putRecord(tx, actor.organizationId, shelfKind, { ...shelf, lines: [...shelf.lines, line] }, actor.branchId);
    return { product, line, job: await queueLabels(tx, actor, shelfId, [line]) };
  });

  post("opening-stock/:id/line", async (tx, actor, body, { id: shelfId }) => {
    allow(actor, operators);
    text(body.transactionId, "transaction ID", true, 100);
    const shelf = await scoped(tx, actor, shelfKind, shelfId);
    if (shelf.status !== "draft") fail("This shelf is already confirmed.", 409);
    await sellableBin(tx, actor, shelfId);
    const lines = shelf.lines as Line[];
    const current = lines.find(line => line.productId === body.productId);
    if (current?.posted) fail("This product’s opening stock is already posted. Use Stock counts to reconcile it.", 409);
    if ((current?.quantity ?? null) !== (body.previousQuantity ?? null))
      fail("This line changed. Refresh the shelf or open the saved line to edit it.", 409);
    if (body.remove === true)
      return putRecord(tx, actor.organizationId, shelfKind,
        { ...shelf, lines: lines.filter(line => line !== current) }, actor.branchId);
    const quantity = integer(body.quantity, "Quantity", 1, 100000);
    const rawSerials = body.serials ?? [];
    if (!Array.isArray(rawSerials) || rawSerials.length > 1000) fail("Enter up to 1,000 serials on one line.");
    const serials: string[] = rawSerials.map(serial => text(serial, "serial", true, 100));
    const product = body.productId
      ? await scoped(tx, actor, "product", body.productId)
      : await createProduct(tx, actor, body.product ?? {}, shelfId);
    await requireOpeningBalance(tx, actor, product, shelfId);
    if (serials.length !== (product.serialTracked ? quantity : 0) || new Set(serials).size !== serials.length)
      fail("Enter one distinct serial number per unit for a serial-tracked product.");
    const copies = integer(body.copies ?? (!body.productId && !body.product?.barcode ? quantity : 0), "Label copies", 0, 99999);
    const line: Line = { productId: product.id, name: product.name, sku: product.sku,
      code: product.barcodes?.[0] || product.sku, quantity, copies, serials, needsReview: Boolean(product.salesStopped) };
    await putRecord(tx, actor.organizationId, shelfKind,
      { ...shelf, lines: current ? lines.map(item => item === current ? line : item) : [...lines, line] }, actor.branchId);
    return { line, product };
  });

  post("opening-stock/:id/confirm", async (tx, actor, _body, { id: shelfId }) => {
    allow(actor, managers);
    const shelf = await scoped(tx, actor, shelfKind, shelfId);
    if (shelf.status === "confirmed") return shelf;
    await sellableBin(tx, actor, shelfId);
    const lines = (shelf.lines as Line[]).filter(line => !line.posted);
    if (!lines.length) fail("Add at least one product to this shelf.");
    for (const line of lines) {
      const product = await scoped(tx, actor, "product", line.productId);
      await requireOpeningBalance(tx, actor, product, shelfId);
      if (line.serials.length !== (product.serialTracked ? line.quantity : 0))
        fail(`${line.name} changed serial tracking. Edit its shelf line before confirming.`, 409);
      for (const serial of line.serials) {
        const serialId = product.id + ":" + serial;
        if (await getRecord(tx, actor.organizationId, "serial", serialId))
          fail(`Serial ${serial} already exists for ${line.name}.`, 409);
        await putRecord(tx, actor.organizationId, "serial", {
          id: serialId, productId: product.id, binId: shelfId, serial, status: "available", branchId: actor.branchId,
        }, actor.branchId);
      }
      await adjust(tx, actor, product.id, shelfId, line.quantity, "Opening stock", "opening:" + shelfId);
    }
    await audit(tx, actor, "opening-stock", shelfId, "Confirmed shelf opening stock", { products: lines.length });
    return putRecord(tx, actor.organizationId, shelfKind,
      { ...shelf, status: "confirmed", confirmedBy: actor.id, confirmedAt: now() }, actor.branchId);
  });

  post("opening-stock/:id/print", async (tx, actor, body, { id: shelfId }) => {
    allow(actor, operators);
    text(body.transactionId, "transaction ID", true, 100);
    const shelf = await scoped(tx, actor, shelfKind, shelfId);
    const lines = shelf.lines as Line[];
    if (!body.productId && !body.jobId && shelf.status !== "confirmed") fail("Confirm this shelf before batch printing.");
    const jobs = await shelfJobs(tx, actor, shelfId);
    let labels: Label[];
    let originalJobId: string | undefined;
    if (body.jobId) {
      const prior = jobs.find(job => job.id === body.jobId);
      if (!prior || !["sent", "failed", "check-printer"].includes(printStatus(prior)))
        fail("Wait for the original print job before reprinting.", 409);
      labels = prior.labels;
      originalJobId = prior.originalJobId ?? prior.id;
    } else if (body.productId) {
      const line = lines.find(item => item.productId === body.productId);
      if (!line) fail("Save the shelf product before printing.");
      labels = [{ ...line, copies: integer(body.copies, "Label copies", 1, 99999) }];
    } else {
      const scheduled = new Map<string, number>();
      const originals = new Set<string>();
      for (const job of jobs) {
        const original = job.originalJobId ?? job.id;
        if (job.status === "failed" || originals.has(original)) continue;
        originals.add(original);
        for (const line of job.labels as Label[])
          scheduled.set(line.productId, (scheduled.get(line.productId) ?? 0) + line.copies);
      }
      labels = lines.map(line => ({ ...line, copies: Math.max(0, line.copies - (scheduled.get(line.productId) ?? 0)) }))
        .filter(line => line.copies > 0);
    }
    return queueLabels(tx, actor, shelfId, labels, originalJobId);
  });

  post("opening-stock/printer", async (tx, actor, body) => {
    allow(actor, managers);
    const device = text(body.device, "printer station ID", true, 100);
    const name = text(body.name, "Windows printer name", true, 150);
    await putRecord(tx, actor.organizationId, printerKind,
      { id: actor.branchId, branchId: actor.branchId, device, name, lastSeen: now() }, actor.branchId);
    return { name };
  });
  post("opening-stock/printer/claim", async (tx, actor, body) => {
    allow(actor, managers);
    const printer = await getRecord(tx, actor.organizationId, printerKind, actor.branchId);
    if (!printer || printer.device !== body.device) fail("This PC is not the branch's opening stock printer.", 409);
    if (Date.now() - Date.parse(printer.lastSeen) >= 30000)
      await putRecord(tx, actor.organizationId, printerKind, { ...printer, lastSeen: now() }, actor.branchId);
    const result = await tx.query(
      "SELECT data FROM records WHERE organization_id=$1 AND branch_id=$2 AND kind=$3 AND data->>'status'='queued' ORDER BY created_at,id LIMIT 1",
      [actor.organizationId, actor.branchId, jobKind],
    );
    const job = result.rows[0]?.data;
    if (!job) return { job: null };
    return { job: await putRecord(tx, actor.organizationId, jobKind,
      { ...job, status: "sending", device: printer.device, claimedAt: now() }, actor.branchId) };
  });
  post("opening-stock/printer/finish", async (tx, actor, body) => {
    allow(actor, managers);
    const job = await scoped(tx, actor, jobKind, body.jobId);
    if (!job.device || job.device !== body.device) fail("This job belongs to another printer station.", 403);
    if (job.status !== "sending") return jobSummary(job);
    if (!["sent", "failed", "check-printer"].includes(body.status)) fail("Choose a print result.");
    const error = text(body.error ?? "", "print result", false, 300);
    return jobSummary(await putRecord(tx, actor.organizationId, jobKind,
      { ...job, status: body.status, error, finishedAt: now() }, actor.branchId));
  });
}
