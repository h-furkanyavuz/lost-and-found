import { CosmosClient } from "@azure/cosmos";

let container;

/** Lazily created Cosmos DB container client (COSMOS_KEY comes from Key Vault). */
export function reports() {
  if (!container) {
    const client = new CosmosClient({
      endpoint: process.env.COSMOS_ENDPOINT,
      key: process.env.COSMOS_KEY,
    });
    container = client
      .database(process.env.COSMOS_DATABASE || "lostfound")
      .container(process.env.COSMOS_CONTAINER || "reports");
  }
  return container;
}
