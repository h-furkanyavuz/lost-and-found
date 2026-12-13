import { test } from "node:test";
import assert from "node:assert/strict";
import { Jimp } from "jimp";
import { makeThumbnail, parseUploadKey } from "./thumbnail.mjs";

test("parseUploadKey extracts the report id", () => {
  const id = "3f2b6a3c-1d2e-4f50-9a7b-0c1d2e3f4a5b";
  assert.deepEqual(parseUploadKey(`uploads/${id}/abc-123.jpg`), { reportId: id, baseName: "abc-123" });
  assert.equal(parseUploadKey("thumbnails/x/y.jpg"), null);
  assert.equal(parseUploadKey(`uploads/${id}/../../evil.jpg`), null);
});

test("makeThumbnail shrinks a large image to fit 400px", async () => {
  const big = new Jimp({ width: 1600, height: 1200, color: 0x3366ccff });
  const png = await big.getBuffer("image/png");
  const thumb = await makeThumbnail(png, 400);
  const out = await Jimp.read(thumb);
  assert.equal(out.width, 400);
  assert.equal(out.height, 300);
});
