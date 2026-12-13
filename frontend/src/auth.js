import { PublicClientApplication, InteractionRequiredAuthError } from "@azure/msal-browser";
import { apiScope, config } from "./config.js";

const msal = new PublicClientApplication({
  auth: {
    clientId: config.clientId,
    authority: `https://login.microsoftonline.com/${config.tenantId}`,
    redirectUri: `${window.location.origin}/`,
    postLogoutRedirectUri: `${window.location.origin}/`,
  },
  cache: { cacheLocation: "sessionStorage" },
});

const loginRequest = { scopes: ["openid", "profile", "email", apiScope] };

/** Must run once on page load: finishes a redirect sign-in if there is one. */
export async function initAuth() {
  await msal.initialize();
  const result = await msal.handleRedirectPromise();
  if (result?.account) msal.setActiveAccount(result.account);
  if (!msal.getActiveAccount() && msal.getAllAccounts().length) {
    msal.setActiveAccount(msal.getAllAccounts()[0]);
  }
  return { account: msal.getActiveAccount(), justSignedIn: Boolean(result?.account) };
}

export const signIn = () => msal.loginRedirect(loginRequest);
export const signOut = () => msal.logoutRedirect({ account: msal.getActiveAccount() });
export const currentAccount = () => msal.getActiveAccount();

/** Access token for the Lost & Found API (audience = our app registration). */
export async function getApiToken() {
  const account = msal.getActiveAccount();
  if (!account) throw new Error("Not signed in");
  try {
    const res = await msal.acquireTokenSilent({ scopes: [apiScope], account });
    return res.accessToken;
  } catch (err) {
    if (err instanceof InteractionRequiredAuthError) {
      await msal.acquireTokenRedirect({ scopes: [apiScope], account });
    }
    throw err;
  }
}
