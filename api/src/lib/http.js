export class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export const json = (status, body) => ({
  status,
  jsonBody: body,
  headers: { "Cache-Control": "no-store" },
});

/**
 * Wraps a handler: converts HttpError into a JSON error response and hides
 * internal errors from the client.
 */
export function handle(fn) {
  return async (request, context) => {
    try {
      return await fn(request, context);
    } catch (err) {
      if (err instanceof HttpError) {
        return json(err.status, { error: err.message });
      }
      context.error("Unhandled error", err);
      return json(500, { error: "Internal server error" });
    }
  };
}

export async function readJson(request) {
  try {
    return await request.json();
  } catch {
    throw new HttpError(400, "Request body must be valid JSON");
  }
}
