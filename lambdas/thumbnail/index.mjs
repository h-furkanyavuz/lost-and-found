// AWS SDK v3 clients are provided by the nodejs22.x Lambda runtime.
import { S3Client, GetObjectCommand, PutObjectCommand } from "@aws-sdk/client-s3";
import { SecretsManagerClient, GetSecretValueCommand } from "@aws-sdk/client-secrets-manager";
import { CosmosClient } from "@azure/cosmos";
import { MAX_BYTES, makeThumbnail, parseUploadKey } from "./thumbnail.mjs";

const s3 = new S3Client({});
const secrets = new SecretsManagerClient({});
let container; // reused between warm invocations

async function reportsContainer() {
  if (!container) {
    // Cosmos DB credentials live in AWS Secrets Manager, never in env vars or code.
    const { SecretString } = await secrets.send(
      new GetSecretValueCommand({ SecretId: process.env.COSMOS_SECRET_ARN })
    );
    const { endpoint, key } = JSON.parse(SecretString);
    container = new CosmosClient({ endpoint, key })
      .database(process.env.COSMOS_DATABASE)
      .container(process.env.COSMOS_CONTAINER);
  }
  return container;
}

async function updateReport(reportId, uploadKey, fields) {
  const reports = await reportsContainer();
  const item = reports.item(reportId, reportId);
  const { resource } = await item.read();
  if (!resource) {
    console.warn(`Report ${reportId} not found - skipping`);
    return;
  }
  // Ignore stale uploads (the user may have uploaded another photo meanwhile).
  if (resource.image?.key !== uploadKey) {
    console.warn(`Upload ${uploadKey} is not the current image of ${reportId} - skipping`);
    return;
  }
  const ops = Object.entries(fields).map(([k, value]) => ({ op: "set", path: `/image/${k}`, value }));
  ops.push({ op: "set", path: "/updatedAt", value: new Date().toISOString() });
  await item.patch(ops);
}

async function processRecord(record) {
  const bucket = record.s3.bucket.name;
  const key = decodeURIComponent(record.s3.object.key.replace(/\+/g, " "));
  const parsed = parseUploadKey(key);
  if (!parsed) {
    console.warn(`Ignoring unexpected key ${key}`);
    return;
  }
  const { reportId, baseName } = parsed;

  try {
    if (record.s3.object.size > MAX_BYTES) throw new Error(`Image too large (${record.s3.object.size} bytes)`);

    const original = await s3.send(new GetObjectCommand({ Bucket: bucket, Key: key }));
    const input = Buffer.from(await original.Body.transformToByteArray());
    const thumb = await makeThumbnail(input, Number(process.env.THUMBNAIL_SIZE || 400));

    const thumbnailKey = `${process.env.THUMBNAIL_PREFIX || "thumbnails/"}${reportId}/${baseName}.jpg`;
    await s3.send(
      new PutObjectCommand({
        Bucket: bucket,
        Key: thumbnailKey,
        Body: thumb,
        ContentType: "image/jpeg",
        CacheControl: "private, max-age=86400",
      })
    );

    await updateReport(reportId, key, {
      thumbnailKey,
      status: "ready",
      processedAt: new Date().toISOString(),
    });
    console.log(JSON.stringify({ msg: "thumbnail created", reportId, key, thumbnailKey, bytes: thumb.length }));
  } catch (err) {
    console.error(`Failed to process ${key}`, err);
    await updateReport(reportId, key, { status: "failed", error: String(err.message).slice(0, 200) });
  }
}

export const handler = async (event) => {
  for (const record of event.Records ?? []) {
    await processRecord(record);
  }
  return { processed: event.Records?.length ?? 0 };
};
