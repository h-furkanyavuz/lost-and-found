import { HttpError } from "./http.js";

export const TYPES = ["lost", "found"];
export const STATUSES = ["open", "recovered"];
export const CATEGORIES = [
  "electronics",
  "keys",
  "wallet",
  "id-card",
  "bag",
  "clothing",
  "books",
  "jewellery",
  "other",
];
export const IMAGE_TYPES = { "image/jpeg": "jpg", "image/png": "png" };

const LIMITS = { title: 80, description: 1000, location: 120, contact: 120 };

function text(value, field, { required = true } = {}) {
  const v = typeof value === "string" ? value.trim() : "";
  if (required && !v) throw new HttpError(400, `${field} is required`);
  if (v.length > LIMITS[field]) {
    throw new HttpError(400, `${field} must be at most ${LIMITS[field]} characters`);
  }
  return v;
}

/** Validates the body of POST /reports and returns a clean object. */
export function validateReportInput(body) {
  if (!body || typeof body !== "object") throw new HttpError(400, "Invalid body");
  if (!TYPES.includes(body.type)) throw new HttpError(400, "type must be 'lost' or 'found'");
  const category = CATEGORIES.includes(body.category) ? body.category : "other";

  let eventDate = null;
  if (body.eventDate) {
    const d = new Date(body.eventDate);
    if (Number.isNaN(d.getTime())) throw new HttpError(400, "eventDate is not a valid date");
    if (d.getTime() > Date.now() + 86_400_000) throw new HttpError(400, "eventDate is in the future");
    eventDate = d.toISOString().slice(0, 10);
  }

  return {
    type: body.type,
    title: text(body.title, "title"),
    description: text(body.description, "description", { required: false }),
    location: text(body.location, "location"),
    contact: text(body.contact, "contact", { required: false }),
    category,
    eventDate,
  };
}

/** Builds a parameterised Cosmos DB query for the search screen (no string concatenation of user input). */
export function buildSearchQuery({ q, type, status, category, mine } = {}, userId) {
  const where = [];
  const parameters = [];
  if (q && q.trim()) {
    parameters.push({ name: "@q", value: q.trim().slice(0, 60) });
    where.push(
      "(CONTAINS(c.title, @q, true) OR CONTAINS(c.description, @q, true) OR CONTAINS(c.location, @q, true))"
    );
  }
  if (TYPES.includes(type)) {
    parameters.push({ name: "@type", value: type });
    where.push("c.type = @type");
  }
  if (STATUSES.includes(status)) {
    parameters.push({ name: "@status", value: status });
    where.push("c.status = @status");
  }
  if (CATEGORIES.includes(category)) {
    parameters.push({ name: "@category", value: category });
    where.push("c.category = @category");
  }
  if (mine === "true" && userId) {
    parameters.push({ name: "@owner", value: userId });
    where.push("c.ownerId = @owner");
  }
  const query =
    "SELECT * FROM c" +
    (where.length ? ` WHERE ${where.join(" AND ")}` : "") +
    " ORDER BY c.createdAt DESC OFFSET 0 LIMIT 50";
  return { query, parameters };
}

/** Public view of a report: never leaks the owner id or contact details in lists. */
export function toPublic(report, userId, { includeContact = false } = {}) {
  const { ownerId, contact, _rid, _self, _etag, _attachments, _ts, ...rest } = report;
  const out = { ...rest, isMine: ownerId === userId };
  if (includeContact) out.contact = contact;
  return out;
}
