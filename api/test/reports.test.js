import { test } from "node:test";
import assert from "node:assert/strict";
import { buildSearchQuery, toPublic, validateReportInput } from "../src/lib/reports.js";
import { hasScope, isValidIssuer, userFromClaims } from "../src/lib/auth.js";

test("validateReportInput accepts a valid report", () => {
  const r = validateReportInput({
    type: "lost",
    title: "  Blue water bottle ",
    location: "Library, 2nd floor",
    category: "other",
    eventDate: "2026-01-10",
  });
  assert.equal(r.title, "Blue water bottle");
  assert.equal(r.eventDate, "2026-01-10");
});

test("validateReportInput rejects a bad type and a missing title", () => {
  assert.throws(() => validateReportInput({ type: "stolen", title: "x", location: "y" }), /type/);
  assert.throws(() => validateReportInput({ type: "found", location: "y" }), /title/);
});

test("unknown category falls back to other", () => {
  const r = validateReportInput({ type: "found", title: "Keys", location: "Gym", category: "car" });
  assert.equal(r.category, "other");
});

test("buildSearchQuery uses parameters, never raw input", () => {
  const { query, parameters } = buildSearchQuery({ q: "x' OR 1=1 --", type: "found" }, "u1");
  assert.ok(!query.includes("OR 1=1"));
  assert.deepEqual(parameters.map((p) => p.name), ["@q", "@type"]);
});

test("buildSearchQuery ignores unknown filters", () => {
  const { query, parameters } = buildSearchQuery({ type: "bogus", status: "x" }, "u1");
  assert.equal(parameters.length, 0);
  assert.match(query, /^SELECT \* FROM c ORDER BY/);
});

test("toPublic hides owner id and contact", () => {
  const out = toPublic({ id: "1", ownerId: "u1", contact: "a@b.c", _etag: "x" }, "u1");
  assert.equal(out.isMine, true);
  assert.equal(out.ownerId, undefined);
  assert.equal(out.contact, undefined);
  assert.equal(out._etag, undefined);
});

test("token helpers", () => {
  assert.ok(hasScope({ scp: "User.Read access_as_user" }));
  assert.ok(!hasScope({ scp: "User.Read" }));
  assert.ok(isValidIssuer({ iss: "https://login.microsoftonline.com/t1/v2.0" }, "t1"));
  assert.ok(!isValidIssuer({ iss: "https://login.microsoftonline.com/t2/v2.0" }, "t1"));
  assert.ok(isValidIssuer({ iss: "https://login.microsoftonline.com/t9/v2.0", tid: "t9" }, "organizations"));
  assert.equal(userFromClaims({ oid: "o", preferred_username: "s@uni.edu" }).email, "s@uni.edu");
});
