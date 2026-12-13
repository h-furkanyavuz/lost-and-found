import { test } from "node:test";
import assert from "node:assert/strict";

process.env.S3_REGION = "eu-north-1";
process.env.S3_BUCKET = "test-bucket";
process.env.S3_ACCESS_KEY_ID = "test";
process.env.S3_SECRET_ACCESS_KEY = "test";
const { presignUpload } = await import("../src/lib/s3.js");

test("presigned upload URL does not sign a checksum of an empty body", async () => {
  const url = new URL(await presignUpload("uploads/id/photo.jpg", "image/jpeg"));
  assert.equal(url.host, "test-bucket.s3.eu-north-1.amazonaws.com");
  assert.equal(url.pathname, "/uploads/id/photo.jpg");
  const checksumParams = [...url.searchParams.keys()].filter((k) => k.includes("checksum"));
  assert.deepEqual(checksumParams, []);
});
