import { createRemoteJWKSet, jwtVerify } from "jose";
import { HttpError } from "./http.js";

const REQUIRED_SCOPE = "access_as_user";
const MULTI_TENANT = new Set(["common", "organizations"]);

let jwks;
function getJwks(tenant) {
  if (!jwks) {
    const keyTenant = MULTI_TENANT.has(tenant) ? "common" : tenant;
    jwks = createRemoteJWKSet(
      new URL(`https://login.microsoftonline.com/${keyTenant}/discovery/v2.0/keys`)
    );
  }
  return jwks;
}

/** Issuer check. Single tenant: exact match. Multi tenant: issuer must match the token's own tid. */
export function isValidIssuer(payload, tenant) {
  if (MULTI_TENANT.has(tenant)) {
    return payload.iss === `https://login.microsoftonline.com/${payload.tid}/v2.0`;
  }
  return payload.iss === `https://login.microsoftonline.com/${tenant}/v2.0`;
}

export function hasScope(payload, scope = REQUIRED_SCOPE) {
  return typeof payload.scp === "string" && payload.scp.split(" ").includes(scope);
}

export function userFromClaims(payload) {
  return {
    id: payload.oid || payload.sub,
    name: payload.name || payload.preferred_username || "Student",
    email: payload.email || payload.preferred_username || payload.upn || "",
  };
}

/**
 * Validates the Microsoft Entra ID access token sent by the SPA
 * (signature via JWKS, audience, issuer, expiry, scope) and returns the user.
 */
export async function authenticate(request) {
  const clientId = process.env.ENTRA_CLIENT_ID;
  const tenant = process.env.ENTRA_TENANT_ID;
  if (!clientId || !tenant) throw new HttpError(500, "Authentication is not configured");

  const header = request.headers.get("authorization") || "";
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) throw new HttpError(401, "Missing bearer token");

  let payload;
  try {
    ({ payload } = await jwtVerify(match[1], getJwks(tenant), {
      audience: [clientId, `api://${clientId}`],
      algorithms: ["RS256"],
      clockTolerance: 60,
    }));
  } catch {
    throw new HttpError(401, "Invalid or expired token");
  }

  if (!isValidIssuer(payload, tenant)) throw new HttpError(401, "Invalid token issuer");
  if (!hasScope(payload)) throw new HttpError(403, "Token is missing the access_as_user scope");

  return userFromClaims(payload);
}
