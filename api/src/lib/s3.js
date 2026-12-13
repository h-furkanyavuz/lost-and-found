import { S3Client, PutObjectCommand, GetObjectCommand } from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";

let client;

/** S3 client using the restricted IAM user whose keys come from Azure Key Vault. */
function s3() {
  if (!client) {
    client = new S3Client({
      region: process.env.S3_REGION,
      // By default the SDK signs the CRC32 of an empty body into presigned PUT URLs,
      // so S3 would reject the photo the browser sends.
      requestChecksumCalculation: "WHEN_REQUIRED",
      credentials: {
        accessKeyId: process.env.S3_ACCESS_KEY_ID,
        secretAccessKey: process.env.S3_SECRET_ACCESS_KEY,
      },
    });
  }
  return client;
}

const bucket = () => process.env.S3_BUCKET;

/** Short-lived URL that lets the browser PUT exactly one object. */
export function presignUpload(key, contentType) {
  return getSignedUrl(
    s3(),
    new PutObjectCommand({ Bucket: bucket(), Key: key, ContentType: contentType }),
    { expiresIn: 300 }
  );
}

/** Short-lived URL to view a private object. */
export function presignDownload(key) {
  return getSignedUrl(s3(), new GetObjectCommand({ Bucket: bucket(), Key: key }), {
    expiresIn: 900,
  });
}
