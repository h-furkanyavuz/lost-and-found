// Public build-time configuration (Vite injects VITE_* variables). Nothing here is secret.
export const config = {
  clientId: import.meta.env.VITE_ENTRA_CLIENT_ID,
  tenantId: import.meta.env.VITE_ENTRA_TENANT_ID || "organizations",
  apiBaseUrl: (import.meta.env.VITE_API_BASE_URL || "").replace(/\/$/, ""),
  gaMeasurementId: import.meta.env.VITE_GA_MEASUREMENT_ID,
};

export const apiScope = `api://${config.clientId}/access_as_user`;

export const CATEGORIES = {
  electronics: "Electronics",
  keys: "Keys",
  wallet: "Wallet / purse",
  "id-card": "ID / student card",
  bag: "Bag",
  clothing: "Clothing",
  books: "Books & notes",
  jewellery: "Jewellery / watch",
  other: "Other",
};
