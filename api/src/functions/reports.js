import { app } from "@azure/functions";
import { randomUUID } from "node:crypto";
import { authenticate } from "../lib/auth.js";
import { reports } from "../lib/cosmos.js";
import { HttpError, handle, json, readJson } from "../lib/http.js";
import { presignDownload, presignUpload } from "../lib/s3.js";
import {
  IMAGE_TYPES,
  buildSearchQuery,
  toPublic,
  validateReportInput,
} from "../lib/reports.js";

async function loadReport(id) {
  if (!/^[0-9a-f-]{36}$/i.test(id)) throw new HttpError(404, "Report not found");
  const { resource } = await reports().item(id, id).read();
  if (!resource) throw new HttpError(404, "Report not found");
  return resource;
}

async function withImageUrls(report, { full = false } = {}) {
  const image = report.image;
  if (!image) return report;
  const out = { ...report, image: { status: image.status } };
  if (image.thumbnailKey) out.image.thumbnailUrl = await presignDownload(image.thumbnailKey);
  if (full && image.key && image.status !== "failed") out.image.url = await presignDownload(image.key);
  return out;
}

// GET /api/health - anonymous, used by the pipeline smoke test
app.http("health", {
  methods: ["GET"],
  route: "health",
  authLevel: "anonymous",
  handler: async () => json(200, { status: "ok", time: new Date().toISOString() }),
});

// GET /api/reports?q=&type=&status=&category=&mine=true
app.http("listReports", {
  methods: ["GET"],
  route: "reports",
  authLevel: "anonymous",
  handler: handle(async (request) => {
    const user = await authenticate(request);
    const params = Object.fromEntries(request.query.entries());
    const { resources } = await reports().items.query(buildSearchQuery(params, user.id)).fetchAll();
    const items = await Promise.all(resources.map((r) => withImageUrls(toPublic(r, user.id))));
    return json(200, { items });
  }),
});

// POST /api/reports
app.http("createReport", {
  methods: ["POST"],
  route: "reports",
  authLevel: "anonymous",
  handler: handle(async (request, context) => {
    const user = await authenticate(request);
    const input = validateReportInput(await readJson(request));
    const now = new Date().toISOString();
    const report = {
      id: randomUUID(),
      ...input,
      contact: input.contact || user.email,
      status: "open",
      ownerId: user.id,
      ownerName: user.name,
      contactRequests: 0,
      image: null,
      createdAt: now,
      updatedAt: now,
    };
    await reports().items.create(report);
    context.log(`Report ${report.id} created (${report.type})`);
    return json(201, toPublic(report, user.id, { includeContact: true }));
  }),
});

// GET /api/reports/{id}
app.http("getReport", {
  methods: ["GET"],
  route: "reports/{id}",
  authLevel: "anonymous",
  handler: handle(async (request) => {
    const user = await authenticate(request);
    const report = await loadReport(request.params.id);
    return json(200, await withImageUrls(toPublic(report, user.id), { full: true }));
  }),
});

// POST /api/reports/{id}/upload-url  { contentType }  -> presigned S3 PUT URL (owner only)
app.http("createUploadUrl", {
  methods: ["POST"],
  route: "reports/{id}/upload-url",
  authLevel: "anonymous",
  handler: handle(async (request) => {
    const user = await authenticate(request);
    const report = await loadReport(request.params.id);
    if (report.ownerId !== user.id) throw new HttpError(403, "Only the author can add a photo");

    const { contentType } = await readJson(request);
    const ext = IMAGE_TYPES[contentType];
    if (!ext) throw new HttpError(400, "Only JPEG and PNG images are allowed");

    // The S3 key carries the report id, so the Lambda knows which report to update.
    const key = `uploads/${report.id}/${randomUUID()}.${ext}`;
    const uploadUrl = await presignUpload(key, contentType);

    await reports()
      .item(report.id, report.id)
      .patch([
        { op: "set", path: "/image", value: { key, status: "processing" } },
        { op: "set", path: "/updatedAt", value: new Date().toISOString() },
      ]);
    return json(200, { uploadUrl, key, expiresIn: 300 });
  }),
});

// POST /api/reports/{id}/recovered  (owner only)
app.http("markRecovered", {
  methods: ["POST"],
  route: "reports/{id}/recovered",
  authLevel: "anonymous",
  handler: handle(async (request) => {
    const user = await authenticate(request);
    const report = await loadReport(request.params.id);
    if (report.ownerId !== user.id) throw new HttpError(403, "Only the author can close a report");
    const now = new Date().toISOString();
    const { resource } = await reports()
      .item(report.id, report.id)
      .patch([
        { op: "set", path: "/status", value: "recovered" },
        { op: "set", path: "/recoveredAt", value: now },
        { op: "set", path: "/updatedAt", value: now },
      ]);
    return json(200, toPublic(resource, user.id));
  }),
});

// POST /api/reports/{id}/contact  -> reveals the poster's contact details to a signed-in user
app.http("contactPoster", {
  methods: ["POST"],
  route: "reports/{id}/contact",
  authLevel: "anonymous",
  handler: handle(async (request, context) => {
    const user = await authenticate(request);
    const report = await loadReport(request.params.id);
    if (report.status !== "open") throw new HttpError(409, "This item has already been recovered");
    await reports()
      .item(report.id, report.id)
      .patch([{ op: "incr", path: "/contactRequests", value: 1 }]);
    context.log(`User ${user.id} requested contact for report ${report.id}`);
    return json(200, { contact: report.contact, ownerName: report.ownerName, title: report.title });
  }),
});
