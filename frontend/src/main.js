import "./style.css";
import { api, uploadToS3 } from "./api.js";
import { initAnalytics, track } from "./analytics.js";
import { initAuth, signIn, signOut } from "./auth.js";
import { CATEGORIES, config } from "./config.js";

const $ = (sel) => document.querySelector(sel);
const esc = (s) =>
  String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const fmtDate = (d) => (d ? new Date(d).toLocaleDateString(undefined, { day: "numeric", month: "short", year: "numeric" }) : "");
const MAX_PHOTO = 8 * 1024 * 1024;

let currentView = "browse";
let account = null;

function toast(message, kind = "info") {
  const t = $("#toast");
  t.textContent = message;
  t.className = `toast ${kind}`;
  t.hidden = false;
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => (t.hidden = true), 4000);
}

function fillCategories() {
  const opts = Object.entries(CATEGORIES).map(([v, l]) => `<option value="${v}">${esc(l)}</option>`).join("");
  $("#filter-category").insertAdjacentHTML("beforeend", opts);
  $("#form-category").innerHTML = opts;
  $("#form-category").value = "other";
}

// ---------------------------------------------------------------- views
function showView(view) {
  currentView = view;
  document.querySelectorAll(".tab").forEach((b) => b.classList.toggle("active", b.dataset.view === view));
  $("#view-landing").hidden = Boolean(account);
  $("#view-browse").hidden = !account || view === "report";
  $("#view-report").hidden = !account || view !== "report";
  if (account && view !== "report") loadReports();
}

function renderUser() {
  $("#btn-signin").hidden = Boolean(account);
  $("#btn-signout").hidden = !account;
  $("#tabs").hidden = !account;
  $("#user-name").textContent = account ? account.name || account.username : "";
}

// ---------------------------------------------------------------- browse
function cardHtml(r) {
  const img = r.image?.thumbnailUrl
    ? `<img src="${esc(r.image.thumbnailUrl)}" alt="${esc(r.title)}" loading="lazy" />`
    : `<div class="placeholder">${r.image?.status === "processing" ? "Processing photo…" : "No photo"}</div>`;
  return `
    <article class="card ${r.status}" data-id="${esc(r.id)}" tabindex="0">
      <div class="thumb">${img}
        <span class="badge ${r.type}">${r.type === "lost" ? "Lost" : "Found"}</span>
        ${r.status === "recovered" ? '<span class="badge recovered">Recovered</span>' : ""}
      </div>
      <div class="card-body">
        <h3>${esc(r.title)}</h3>
        <p class="muted">📍 ${esc(r.location)}</p>
        <p class="muted small">${esc(CATEGORIES[r.category] || "Other")} · ${fmtDate(r.eventDate || r.createdAt)}${r.isMine ? " · <strong>yours</strong>" : ""}</p>
      </div>
    </article>`;
}

async function loadReports() {
  const form = new FormData($("#filters"));
  const params = Object.fromEntries([...form.entries()].filter(([, v]) => v));
  if (currentView === "mine") {
    params.mine = "true";
    delete params.status;
  }
  $("#list-info").textContent = "Loading…";
  try {
    const { items } = await api.listReports(params);
    $("#cards").innerHTML = items.map(cardHtml).join("");
    $("#list-info").textContent = items.length
      ? `${items.length} report${items.length > 1 ? "s" : ""}`
      : currentView === "mine"
        ? "You have not posted anything yet."
        : "No reports match your search.";
    if (params.q) track("search_reports", { search_term: params.q, results: items.length });
  } catch (err) {
    $("#list-info").textContent = "";
    toast(err.message, "error");
  }
}

// ---------------------------------------------------------------- detail
async function openDetail(id) {
  const dlg = $("#detail");
  $("#detail-body").innerHTML = '<p class="muted">Loading…</p>';
  dlg.showModal();
  try {
    const r = await api.getReport(id);
    const img = r.image?.url || r.image?.thumbnailUrl;
    $("#detail-body").innerHTML = `
      ${img ? `<img class="detail-img" src="${esc(img)}" alt="${esc(r.title)}" />` : ""}
      <div class="detail-head">
        <span class="badge ${r.type}">${r.type === "lost" ? "Lost" : "Found"}</span>
        ${r.status === "recovered" ? '<span class="badge recovered">Recovered</span>' : ""}
      </div>
      <h2>${esc(r.title)}</h2>
      <dl>
        <dt>Where</dt><dd>${esc(r.location)}</dd>
        <dt>When</dt><dd>${fmtDate(r.eventDate || r.createdAt)}</dd>
        <dt>Category</dt><dd>${esc(CATEGORIES[r.category] || "Other")}</dd>
        <dt>Posted by</dt><dd>${esc(r.ownerName)} on ${fmtDate(r.createdAt)}</dd>
      </dl>
      ${r.description ? `<p class="desc">${esc(r.description)}</p>` : ""}
      <div id="contact-box"></div>
      <div class="actions">
        ${!r.isMine && r.status === "open" ? `<button class="btn primary" data-action="contact" data-id="${esc(r.id)}">Contact ${r.type === "lost" ? "owner" : "finder"}</button>` : ""}
        ${r.isMine && r.status === "open" ? `<button class="btn success" data-action="recovered" data-id="${esc(r.id)}">Mark as recovered</button>` : ""}
      </div>`;
  } catch (err) {
    $("#detail-body").innerHTML = `<p class="error">${esc(err.message)}</p>`;
  }
}

async function contactPoster(id) {
  try {
    const { contact, ownerName, title } = await api.contact(id);
    track("contact_poster", { report_id: id });
    const isEmail = /@/.test(contact);
    const href = isEmail
      ? `mailto:${encodeURIComponent(contact)}?subject=${encodeURIComponent(`Lost & Found: ${title}`)}`
      : `tel:${contact.replace(/[^+\d]/g, "")}`;
    $("#contact-box").innerHTML = `
      <div class="contact">Contact <strong>${esc(ownerName)}</strong>:
        <a href="${esc(href)}">${esc(contact)}</a></div>`;
  } catch (err) {
    toast(err.message, "error");
  }
}

async function markRecovered(id) {
  try {
    await api.markRecovered(id);
    track("item_recovered", { report_id: id });
    toast("Great news! The report is now marked as recovered.", "success");
    $("#detail").close();
    loadReports();
  } catch (err) {
    toast(err.message, "error");
  }
}

// ---------------------------------------------------------------- create
async function waitForThumbnail(id, tries = 10) {
  for (let i = 0; i < tries; i++) {
    await new Promise((r) => setTimeout(r, 2000));
    const r = await api.getReport(id).catch(() => null);
    if (r?.image?.status === "ready" || r?.image?.status === "failed") return r.image.status;
  }
  return "processing";
}

async function submitReport(e) {
  e.preventDefault();
  const form = e.target;
  const data = Object.fromEntries(new FormData(form).entries());
  const photo = form.photo.files[0];
  if (photo && !["image/jpeg", "image/png"].includes(photo.type)) return toast("Only JPEG or PNG photos.", "error");
  if (photo && photo.size > MAX_PHOTO) return toast("The photo is larger than 8 MB.", "error");

  const status = $("#form-status");
  const btn = $("#btn-submit");
  btn.disabled = true;
  try {
    status.textContent = "Saving report…";
    const { photo: _ignored, ...body } = data;
    const report = await api.createReport(body);
    track("report_created", { report_type: report.type, category: report.category, has_photo: Boolean(photo) });

    if (photo) {
      status.textContent = "Uploading photo to secure storage…";
      const { uploadUrl } = await api.uploadUrl(report.id, photo.type);
      await uploadToS3(uploadUrl, photo);
      track("upload_photo", { report_id: report.id, file_type: photo.type, file_size_kb: Math.round(photo.size / 1024) });
      status.textContent = "Generating thumbnail…";
      const thumb = await waitForThumbnail(report.id);
      if (thumb === "failed") toast("The photo could not be processed.", "error");
    }

    form.reset();
    $("#photo-preview").hidden = true;
    status.textContent = "";
    toast("Your report is published.", "success");
    showView("mine");
  } catch (err) {
    status.textContent = "";
    toast(err.message, "error");
  } finally {
    btn.disabled = false;
  }
}

function prefillContact() {
  const input = $("#report-form").contact;
  if (account && !input.value) input.value = account.username || "";
}

// ---------------------------------------------------------------- boot
async function main() {
  fillCategories();
  initAnalytics();

  if (!config.clientId || !config.apiBaseUrl) {
    toast("App is not configured: set VITE_ENTRA_CLIENT_ID and VITE_API_BASE_URL.", "error");
  }

  try {
    const auth = await initAuth();
    account = auth.account;
    if (auth.justSignedIn) track("login", { method: "Microsoft Entra ID" });
  } catch (err) {
    console.error(err);
    toast(`Sign-in failed: ${err.message}`, "error");
  }

  renderUser();
  showView("browse");
  prefillContact();

  $("#btn-signin").addEventListener("click", signIn);
  $("#btn-signin-hero").addEventListener("click", signIn);
  $("#btn-signout").addEventListener("click", signOut);
  $("#tabs").addEventListener("click", (e) => {
    const view = e.target.dataset?.view;
    if (view) showView(view);
  });
  $("#filters").addEventListener("submit", (e) => {
    e.preventDefault();
    loadReports();
  });
  $("#cards").addEventListener("click", (e) => {
    const card = e.target.closest(".card");
    if (card) openDetail(card.dataset.id);
  });
  $("#cards").addEventListener("keydown", (e) => {
    const card = e.target.closest(".card");
    if (card && e.key === "Enter") openDetail(card.dataset.id);
  });
  $("#detail-body").addEventListener("click", (e) => {
    const { action, id } = e.target.dataset || {};
    if (action === "contact") contactPoster(id);
    if (action === "recovered") markRecovered(id);
  });
  $("#report-form").addEventListener("submit", submitReport);
  $("#report-form").photo.addEventListener("change", (e) => {
    const file = e.target.files[0];
    const img = $("#photo-preview");
    if (file) {
      img.src = URL.createObjectURL(file);
      img.hidden = false;
    } else img.hidden = true;
  });
}

main();
