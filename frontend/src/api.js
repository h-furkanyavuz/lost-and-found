import { getApiToken } from "./auth.js";
import { config } from "./config.js";

async function request(method, path, body) {
  const token = await getApiToken();
  const res = await fetch(`${config.apiBaseUrl}${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      ...(body ? { "Content-Type": "application/json" } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || `Request failed (${res.status})`);
  return data;
}

export const api = {
  listReports: (params) => request("GET", `/reports?${new URLSearchParams(params)}`),
  getReport: (id) => request("GET", `/reports/${id}`),
  createReport: (report) => request("POST", "/reports", report),
  uploadUrl: (id, contentType) => request("POST", `/reports/${id}/upload-url`, { contentType }),
  markRecovered: (id) => request("POST", `/reports/${id}/recovered`),
  contact: (id) => request("POST", `/reports/${id}/contact`),
};

/** Uploads the file straight to the private S3 bucket with the presigned URL. */
export async function uploadToS3(uploadUrl, file) {
  const res = await fetch(uploadUrl, {
    method: "PUT",
    headers: { "Content-Type": file.type },
    body: file,
  });
  if (!res.ok) throw new Error(`Upload failed (${res.status})`);
}
