import { Jimp } from "jimp";

export const MAX_BYTES = 10 * 1024 * 1024;

/** "uploads/<reportId>/<file>.jpg" -> { reportId, baseName } or null */
export function parseUploadKey(key) {
  const m = /^uploads\/([0-9a-f-]{36})\/([A-Za-z0-9-]+)\.(jpg|jpeg|png)$/i.exec(key);
  return m ? { reportId: m[1], baseName: m[2] } : null;
}

/** Resizes an image so it fits in size x size and returns a JPEG buffer. */
export async function makeThumbnail(buffer, size = 400) {
  const image = await Jimp.read(buffer);
  image.scaleToFit({ w: size, h: size });
  return image.getBuffer("image/jpeg", { quality: 80 });
}
