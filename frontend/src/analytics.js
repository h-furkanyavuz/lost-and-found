import { config } from "./config.js";

/** Loads Google Analytics 4 (gtag.js). */
export function initAnalytics() {
  const id = config.gaMeasurementId;
  window.dataLayer = window.dataLayer || [];
  window.gtag = function gtag() {
    window.dataLayer.push(arguments);
  };
  if (!id) {
    console.info("[analytics] VITE_GA_MEASUREMENT_ID not set - events are only logged to the console");
    return;
  }
  const s = document.createElement("script");
  s.async = true;
  s.src = `https://www.googletagmanager.com/gtag/js?id=${encodeURIComponent(id)}`;
  document.head.appendChild(s);
  window.gtag("js", new Date());
  window.gtag("config", id);
}

/**
 * Sends a GA4 custom event. Custom events used by the app:
 *   login, report_created, upload_photo, search_reports, contact_poster, item_recovered
 */
export function track(eventName, params = {}) {
  console.debug("[analytics]", eventName, params);
  window.gtag?.("event", eventName, params);
}
