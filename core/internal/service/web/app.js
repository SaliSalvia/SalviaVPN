"use strict";

// SalviaVPN dashboard. All server data is rendered with textContent; no
// response value is ever interpreted as HTML.

const $ = (selector, root = document) => root.querySelector(selector);
const GiB = 1024 ** 3;
const LEVELS = { DEBUG: 0, INFO: 1, WARN: 2, ERROR: 3 };
const SVG_NS = "http://www.w3.org/2000/svg";

const PAGES = {
  overview: ["Overview", ""],
  locations: ["Servers", "Mozilla's exit locations"],
  accounts: ["Accounts", "Firefox Accounts used in rotation"],
  logs: ["Logs", "Live service log"],
  settings: ["Settings", "Stored in config.json in the data folder"],
  help: ["Help", "What this proxy can and cannot do"],
};

const state = {
  view: "overview",
  status: null,
  accounts: [],
  threshold: 95,
  settings: null,
  locations: [],
  pingedAt: null,
  sort: "latency",
  testing: false,
  logs: [],
  logSource: null,
  logTab: "log",
  conns: [],
  connsClearedAfter: 0,
  connTimer: null,
  signin: null,
  pollTimer: null,
};

// ---------------------------------------------------------------- helpers

class ApiError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

async function api(method, path, body) {
  const options = { method, headers: {}, credentials: "same-origin" };
  if (method !== "GET") {
    options.headers["Content-Type"] = "application/json";
    options.body = JSON.stringify(body ?? {});
  }
  const response = await fetch(path, options);
  let data = null;
  try { data = await response.json(); } catch { /* empty body */ }
  if (response.status === 401 && path !== "/api/session") {
    showLogin();
    throw new ApiError(401, "login required");
  }
  if (!response.ok) {
    throw new ApiError(response.status, (data && data.error) || response.statusText);
  }
  return data;
}

function el(tag, attrs = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs)) {
    if (value === undefined || value === null
 || value === false) continue;
    if (key === "class") node.className = value;
    else if (key === "text") node.textContent = value;
    else if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else node.setAttribute(key, value === true ? "" : value);
  }
  for (const child of children.flat()) {
    if (child === null || child === undefined || child === false) continue;
    node.append(child instanceof Node ? child : document.createTextNode(String(child)));
  }
  return node;
}

function icon(name) {
  const svg = document.createElementNS(SVG_NS, "svg");
  const use = document.createElementNS(SVG_NS, "use");
  use.setAttribute("href", "#i-" + name);
  svg.append(use);
  return svg;
}

function button(label, onclick, { cls = "btn sm", iconName, title, disabled } = {}) {
  return el("button", { class: cls, title, "aria-label": title, disabled, onclick },
    iconName ? icon(iconName) : null, label ? el("span", { text: label }) : null);
}

function fact(list, label, value, mono = false) {
  if (value === undefined || value === null || value === "") return;
  list.append(el("dt", { text: label }), el("dd", { class: mono ? "mono" : "", text: value }));
}

function gib(bytes) {
  return (bytes / GiB).toFixed(bytes >= 10 * GiB ? 1 : 2);
}

function validDate(value) {
  if (!value) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) || date.getFullYear() < 2000 ? null : date;
}

function formatTime(value) {
  const date = validDate(value);
  return date ? date.toLocaleString() : "";
}

function formatDate(value) {
  const date = validDate(value);
  return date ? date.toLocaleDateString() : "";
}

function relative(value) {
  const date = validDate(value);
  if (!date) return "";
  const seconds = Math.round((date.getTime() - Date.now()) / 1000);
  const abs = Math.abs(seconds);
  const unit = abs < 90 ? [seconds, "second"] : abs < 5400 ? [Math.round(seconds / 60), "minute"] : abs < 172800 ? [Math.round(seconds / 3600), 
"hour"] : [Math.round(seconds / 86400), "day"];
  return new Intl.RelativeTimeFormat(undefined, { numeric: "auto" }).format(unit[0], unit[1]);
}

function duration(from) {
  const date = validDate(from);
  if (!date) return "–";
  let minutes = Math.max(0, Math.floor((Date.now() - date.getTime()) / 60000));
  if (minutes < 60) return `${minutes}m`;
  const hours = Math.floor(minutes / 60);
  minutes %= 60;
  if (hours < 48) return `${hours}h ${String(minutes).padStart(2, "0")}m`;
  return `${Math.floor(hours / 24)}d ${hours % 24}h`;
}

let toastTimer = null;
function toast(message, bad = false) {
  const node = $("#toast");
  node.replaceChildren(icon(bad ? "bolt" : "check"), el("span", { text: message }));
  node.className = bad ? "toast bad" : "toast";
  node.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { node.hidden = true; }, bad ? 6500 : 3200);
}

function reportError(error) {
  if (error instanceof ApiError && error.status === 401) return;
  toast(error.message || String(error), true);
}

async function busy(buttonNode, label, task) {
  const original = [...buttonNode.childNodes];
  buttonNode.disabled = true;
  buttonNode.replaceChildren(el("span", { class: "spinner" }), el("span", { text: label }));
  try {
    return await task();
  } finally {
    buttonNode.replaceChildren(...original);
    buttonNode.disabled = false;
  }
}

async function copyText(text, label = text) {
  try {
    await navigator.clipboard.writeText(text);
    toast(`Copied ${label}`);
  } catch {
    toast("Copy is not available on this connection", true);
  }
}

function usagePercent(usage) {
  if (!usage || usage.unlimited || !usage.limit_bytes) return null;
  return Math.min(100, ((usage.limit_bytes - (usage.remaining_bytes || 0)) * 100) / usage.limit_bytes);
}

function levelClass(percent, threshold) {
  return percent >= threshold ? "over" : percent >= threshold - 10 ? "near" : "";
}

function quotaBar(usage, threshold) {
  const wrap = el("div", { c
lass: "quota" });
  if (!usage) {
    wrap.append(el("div", { class: "quota-text" }, el("span", { text: "Quota unknown until first use" })));
    return wrap;
  }
  if (usage.unlimited) {
    wrap.append(el("div", { class: "quota-text" }, el("span", { text: "Unlimited quota" })));
    return wrap;
  }
  const limit = usage.limit_bytes || 0;
  const used = limit - (usage.remaining_bytes || 0);
  const percent = usagePercent(usage) ?? 0;
  const fill = el("div", { class: "quota-fill " + levelClass(percent, threshold) });
  fill.style.width = percent.toFixed(1) + "%";
  const mark = el("div", { class: "quota-mark", title: `Switches at ${threshold}%` });
  mark.style.left = Math.min(100, threshold) + "%";
  wrap.append(
    el("div", { class: "quota-bar" }, fill, mark),
    el("div", { class: "quota-text" },
      el("span", { text: `${gib(used)} / ${gib(limit)} GiB · ${percent.toFixed(0)}%` }),
      el("span", { text: usage.reset_at ? `resets ${formatDate(usage.reset_at)}` : "" })),
  );
  return wrap;
}

const STATUS_LABELS = {
  ready: "Ready",
  reserved: "Threshold reached",
  reauth_required: "Needs sign-in",
  unavailable: "Unavailable",
  disabled: "Disabled",
};
const PHASE_LABELS = { running: "Connected", waiting: "Waiting", starting: "Starting", error: "Error", off: "Off" };

// statusLabel names an account's status; a reserved account whose quota
// is spent says so instead of "Threshold reached".
function statusLabel(account, status = account.status) {
  if (status === "reserved" && account.reason_code === "quota_exhausted") return "Quota used up";
  return STATUS_LABELS[status] || status;
}

// placeName names where the proxy leaves from. Mozilla's recommended
// location names no place, so the public IP check's city and country are
// used for it when known.
function placeName(proxy, exit = state.status && state.status.exit) {
  if (!proxy) return "";
  // WARP alone has no location of Mozilla's: where WARP leaves, once known.
  if (proxy.selection_sourc
e === "warp_only") {
    if (!exit || !exit.country_code) return "WARP";
    const country = exit.country_name || countryName(exit.country_code);
    return [country, exit.city].filter(Boolean).join(" · ");
  }
  if ((proxy.country_code || "").toUpperCase() === "REC") {
    if (!exit || !exit.country_code) return "Recommended location";
    const country = exit.country_name || countryName(exit.country_code);
    return [country, exit.city].filter(Boolean).join(" · ") + " (recommended)";
  }
  const country = proxy.country_name || proxy.country_code || "";
  const city = proxy.city_name && proxy.city_name !== country ? proxy.city_name : "";
  return [country, city].filter(Boolean).join(" · ");
}

function locationName(loc) {
  return loc.recommended ? "Recommended (anycast)" : loc.name;
}

// Secret fields. The SOCKS5 password, the new dashboard password, and the
// Firefox Account password are text fields masked with CSS (class
// "secret"), not type=password, so the browser's password manager neither
// offers saved passwords nor a generated one for them; browsers without
// -webkit-text-security fall back to type=password. Every secret, the login
// page's too, gets a button that shows and hides it.
const TEXT_SECURITY = CSS.supports("-webkit-text-security", "disc");

function setupSecrets() {
  for (const input of document.querySelectorAll("input[data-reveal]")) {
    if (input.classList.contains("secret") && !TEXT_SECURITY) input.type = "password";
    const toggle = el("button", { type: "button", class: "reveal" });
    toggle.addEventListener("click", (event) => {
      event.preventDefault();
      setRevealed(input, !input.dataset.revealed);
      input.focus();
    });
    const wrap = el("span", { class: "secret-wrap" });
    input.replaceWith(wrap);
    wrap.append(input, toggle);
    setRevealed(input, false);
  }
}

function setRevealed(input, shown) {
  input.dataset.revealed = shown ? "1" : "";
  if (input.classList.contains("secret") && TEXT_SECURITY
) input.classList.toggle("revealed", shown);
  else input.type = shown ? "text" : "password";
  const toggle = input.nextElementSibling;
  toggle.title = shown ? "Hide" : "Show";
  toggle.setAttribute("aria-label", shown ? "Hide the password" : "Show the password");
  toggle.replaceChildren(icon(shown ? "eye-off" : "eye"));
}

// hideSecrets masks every secret in root again.
function hideSecrets(root) {
  for (const input of root.querySelectorAll("input[data-reveal]")) setRevealed(input, false);
}

// The public IP is the address websites see: Mozilla's exit, as reported
// by the public IP check, IPv4 and IPv6 separately (api-ipv4/api-ipv6.ip.sb,
// else Cloudflare's trace). Sites reachable over IPv6 see the IPv6 one.
const REGION_NAMES = typeof Intl.DisplayNames === "function" ? new Intl.DisplayNames(["en"], { type: "region" }) : null;

function countryName(code) {
  try {
    return (REGION_NAMES && code && REGION_NAMES.of(code.toUpperCase())) || code || "";
  } catch {
    return code || "";
  }
}

// ipPlace describes where a public IP is: "Brussels, Belgium · Network".
function ipPlace(country, city, network) {
  const where = [city, countryName(country)].filter(Boolean).join(", ");
  return [where, network].filter(Boolean).join(" · ");
}

// ipChip is the hero's public IP: flag and the IPv4 address (IPv6 without
// one); the place is in the hero's title and the chip's tooltip.
function ipChip(exit) {
  const ip = exit.ipv4 || exit.ipv6;
  const both = [exit.ipv4 && `IPv4 ${exit.ipv4}`, exit.ipv6 && `IPv6 ${exit.ipv6}`].filter(Boolean).join(", ");
  return el("span", {
    class: "chip copy ip-chip",
    title: `Public IP, the address websites see: ${both} (${ipPlace(exit.country_code, exit.city, exit.network)}). Click to copy.`,
    onclick: () => copyText(ip),
  }, flag(exit.country_code), el("span", { class: "muted", text: "Public IP" }), ip);
}

// ipBox is the connection test's public IPv4 and IPv6 address with their
// place; a click on an address copies
 it.
function ipBox(ipv4, ipv6, country, city, network) {
  const row = (family, ip) => el("div", { class: "ip-row", title: "Click to copy", onclick: () => copyText(ip) },
    el("span", { class: "ip-family", text: family }), el("span", { class: "ip-addr", text: ip }));
  return el("div", { class: "ip-box" },
    flag(country),
    el("div", { class: "ip-text" },
      el("div", { class: "ip-label", text: "Public IP · what websites see" }),
      ipv4 ? row("IPv4", ipv4) : null,
      ipv6 ? row("IPv6", ipv6) : null,
      el("div", { class: "muted small", text: ipPlace(country, city, network) })));
}

// flag returns the bundled flag of a two-letter country code, or a badge
// for the recommended location and unknown codes.
function flag(code, recommended = false) {
  code = (code || "").toUpperCase();
  if (recommended || code === "REC") return el("span", { class: "flag rec", title: "Recommended" }, icon("star"));
  if (!/^[A-Z]{2}$/.test(code)) return el("span", { class: "code", text: code || "?" });
  const img = el("img", { class: "flag", src: `flags/${code.toLowerCase()}.svg`, alt: code, title: code, loading: "lazy" });
  img.addEventListener("error", () => img.replaceWith(el("span", { class: "code", text: code })));
  return img;
}

// ------------------------------------------------------------- theming

function applyTheme(theme) {
  document.documentElement.dataset.theme = theme;
  $("#theme-toggle").replaceChildren(icon(theme === "dark" ? "sun" : "moon"));
}

function initTheme() {
  let theme = null;
  try { theme = localStorage.getItem("fvpn-theme"); } catch { /* storage unavailable */ }
  if (theme !== "light" && theme !== "dark") {
    theme = window.matchMedia && window.matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark";
  }
  applyTheme(theme);
}

$("#theme-toggle").addEventListener("click", () => {
  const next = document.documentElement.dataset.theme === "dark" ? "light" : "dark";
  applyTheme(next);
  try { localStorage.setIte
m("fvpn-theme", next); } catch { /* storage unavailable */ }
});

// ------------------------------------------------------------ navigation

function showView(name) {
  if (!document.getElementById("view-" + name)) name = "overview";
  state.view = name;
  if (location.hash !== "#" + name) history.replaceState(null, "", "#" + name);
  for (const item of document.querySelectorAll(".nav-item")) item.classList.toggle("active", item.dataset.view === name);
  for (const view of document.querySelectorAll(".view")) view.hidden = view.id !== "view-" + name;
  const [title, sub] = PAGES[name];
  $("#page-title").textContent = title;
  $("#page-sub").textContent = sub;
  $("#page-sub").hidden = !sub;
  document.title = `${title} · SalviaVPN`;
  if (name === "settings") loadSettings().catch(reportError);
  if (name === "accounts") loadAccounts().catch(reportError);
  if (name === "locations") loadLocations().catch(reportError);
  if (name === "logs") renderLogs(true);
  syncConnections();
  if (name === "help") renderHelp();
}

// --------------------------------------------------------------- session

async function checkSession() {
  const info = await api("GET", "/api/session");
  $("#logout").hidden = !info.login_required;
  if (!info.authenticated) {
    showLogin(info.app_only);
    return false;
  }
  $("#login-view").hidden = true;
  $("#app").hidden = false;
  return true;
}

// The warnings above every page: a dashboard without a password, and a
// proxy open to the network without one, each with a button to the field.
function renderWarnings(s) {
  const warnings = [];
  if (!s.dashboard.login_required) {
    warnings.push([s.dashboard.exposed_without_login
      ? "This dashboard is open to other devices and has no password."
      : "This dashboard is not protected by a password.",
    "Set a password", "set-dashboard", 'input[name="dashboard.username"]']);
  }
  if (s.dashboard.socks_exposed_without_login) {
    warnings.push(["The proxy is open to other devices
 and has no password.",
      "Set a login", "set-local", 'input[name="proxy.username"]']);
  }
  const banner = $("#banner");
  banner.hidden = warnings.length === 0;
  // Rebuilt only when it changes: the status is read every few seconds.
  const key = warnings.map((w) => w[0]).join("|");
  if (banner.dataset.key === key) return;
  banner.dataset.key = key;
  banner.replaceChildren(...warnings.map(([text, action, section, field]) =>
    el("div", { class: "banner-row" },
      icon("alert"),
      el("span", { text }),
      el("button", { type: "button", class: "btn sm", text: action, onclick: () => openSettingsSection(section, field) }))));
}

// Opens Settings at a section and puts the cursor in a field there.
function openSettingsSection(section, field) {
  showView("settings");
  setTimeout(() => {
    const target = document.getElementById(section);
    if (target) target.scrollIntoView({ behavior: "smooth", block: "start" });
    const input = field && document.querySelector(`#settings-form ${field}`);
    if (input) input.focus({ preventScroll: true });
  }, 400);
}

// appOnly: no password exists (the phone); only the app's sign-in link
// opens the dashboard, so the form gives way to that hint.
function showLogin(appOnly = false) {
  $("#app").hidden = true;
  $("#login-view").hidden = false;
  for (const node of $("#login-form").querySelectorAll("input, button, label")) node.hidden = appOnly;
  $("#login-error").textContent = appOnly ? "Open the web dashboard from the app (About, Web dashboard): it signs you in." : "";
  stopPolling();
}

$("#login-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const form = event.target;
  $("#login-error").textContent = "";
  try {
    await api("POST", "/api/session", { username: form.username.value, password: form.password.value });
    form.password.value = "";
    await start();
  } catch (error) {
    $("#login-error").textContent = error.message;
  }
});

$("#logout").addEventLis
tener("click", async () => {
  try { await api("DELETE", "/api/session"); } catch { /* ignore */ }
  showLogin();
});

// ---------------------------------------------------------------- status

async function loadStatus() {
  state.status = await api("GET", "/api/status");
  state.threshold = state.status.switch_threshold_percent || 95;
  renderStatus();
}

function renderStatus() {
  const s = state.status;
  if (!s) return;
  const phase = s.state.phase;
  const label = PHASE_LABELS[phase] || phase;

  $("#version-tag").textContent = s.version ? `SalviaVPN ${s.version}` : "";
  const pill = $("#state-pill");
  const asleep = phase === "running" && s.proxy && s.proxy.sleeping_since;
  // A sleeping proxy has its own look everywhere: it is not connected.
  const look = asleep ? "sleeping" : phase;
  pill.className = "pill " + look;
  pill.textContent = asleep ? "Sleeping" : label;
  $("#mini-status").className = "mini-status " + look;
  // The recommended location shows the flag of the country it leaves from.
  // So does WARP alone, which has no location of Mozilla's; before the
  // exit is known it shows no flag.
  const warpOnly = Boolean(s.proxy && s.proxy.selection_source === "warp_only");
  const exitCode = s.exit && s.exit.country_code;
  const placeCode = warpOnly ? exitCode : s.proxy && (s.proxy.country_code || "").toUpperCase() === "REC" && exitCode ? exitCode : s.proxy && s.proxy.country_code;
  const placeFlag = s.proxy && placeCode ? [flag(placeCode)] : [];
  $("#mini-flag").replaceChildren(...placeFlag, el("span", { class: "dot" }));
  $("#hero-flag").replaceChildren(...(phase === "running" ? placeFlag : []));
  $("#mini-title").textContent = asleep ? "Sleeping" : label;
  $("#mini-sub").textContent = s.proxy ? (asleep ? "wakes on use · " : "") + placeName(s.proxy) : s.state.message;

  renderWarnings(s);

  const needSignIn = (s.accounts.reauth_required || 0) + (s.accounts.unavailable || 0);
  $("#nav-accounts-badge").hidden = needSignIn === 0;
  $(
"#nav-accounts-badge").textContent = String(needSignIn);

  // Hero.
  $("#hero-pulse").className = "pulse " + look;
  const sleeping = asleep;
  const viaWarp = Boolean(s.warp && s.warp.active);
  $("#hero-eyebrow").textContent = sleeping ? "Sleeping: wakes on the next connection"
    : phase !== "running" ? "Proxy status"
    : warpOnly ? "Connected through WARP, without Mozilla"
    : viaWarp ? "Connected through Mozilla VPN, by way of WARP"
    : "Connected through Mozilla VPN";
  $("#hero-title").textContent = phase === "running" ? placeName(s.proxy) || "Connected" : label;
  let message = phase === "running" ? (warpOnly ? "Cloudflare WARP" : s.proxy ? s.proxy.upstream : "") : s.state.message;
  if (s.state.retry_at && phase !== "running") message += ` · next attempt ${relative(s.state.retry_at)}`;
  if (s.pass && s.pass.last_error) message += ` · last renewal error: ${s.pass.last_error}`;
  if (phase === "off") message = "Turned off: the proxy port is closed and nothing connects to Mozilla. Turn it on here or in the app.";
  if (sleeping) message = `No connection through Mozilla since ${relative(s.proxy.sleeping_since)}: the session is closed and the account is not used. The next connection, a connection test, or a real-delay test wakes it in a few seconds.`;
  $("#hero-message").textContent = message;
  const chips = $("#hero-chips");
  chips.replaceChildren();
  if (s.proxy) {
    // Node.append writes null as the text "null"; leave absent chips out.
    chips.append(...[
      el("span", { class: "chip copy", title: "Copy the proxy address (SOCKS5 and HTTP)", onclick: () => copyText(s.proxy.listen) }, icon("copy"), "Proxy " + s.proxy.listen),
      s.proxy.login_required ? el("span", { class: "chip ok", title: "Clients need the SOCKS5 username and password" }, icon("lock"), "Login required") : null,
      el("span", { class: "chip accent", text: { h3: "HTTP/3 · QUIC", h1: "HTTP/1.1 · TLS" }[s.proxy.transport] || "HTTP/2 · TLS" }),
      s.exit ? ipChip(s.ex
it) : null,
    ].filter(Boolean));
  }
  if (s.upstream_proxy) chips.append(el("span", { class: "chip ok", title: `Connections to Mozilla go through ${s.upstream_proxy}` }, icon("lan"), "Upstream proxy on"));
  if (s.warp && s.warp.only) chips.append(el("span", { class: "chip warn", title: "Everything goes through WARP, without Mozilla" }, icon("cloud"), "WARP only"));
  else if (s.warp && s.warp.active) chips.append(el("span", { class: "chip ok", title: "Connections to Mozilla go through WARP" }, icon("cloud"), "Through WARP"));
  $("#run-test").disabled = phase !== "running" || state.testing;
  $("#power span").textContent = phase === "off" ? "Turn on" : "Turn off";
  $("#power").classList.toggle("primary", phase === "off");
  $("#restart-proxy").disabled = phase === "off";

  // KPIs.
  const active = s.active_account;
  const percent = active ? usagePercent(active.usage) : null;
  const gauge = $("#gauge-fill");
  const circumference = 2 * Math.PI * 17;
  gauge.setAttribute("stroke-dasharray", `${((percent ?? 0) / 100) * circumference} ${circumference}`);
  gauge.setAttribute("class", "gauge-fill " + (percent === null ? "" : levelClass(percent, state.threshold)));
  $("#kpi-usage").textContent = percent === null ? (active && active.usage && active.usage.unlimited ? "∞" : "–") : `${percent.toFixed(0)}%`;
  $("#kpi-usage-sub").textContent = active ? active.name : s.accounts.total ? "No active account" : "Add an account to start";
  $("#kpi-account").title = s.accounts.total ? `${s.accounts.ready || 0} of ${s.accounts.total} accounts ready · the next one takes over at ${state.threshold}%` : "";
  const test = s.last_test;
  $("#kpi-latency").textContent = test && test.ok ? `${test.total_ms} ms` : "–";
  $("#kpi-latency-sub").textContent = test ? (test.ok ? `tested ${relative(test.at)}` : "last test failed") : "Run a connection test";
  renderSpeed(s.traffic);
  $("#kpi-uptime-label").textContent = asleep ? "Asleep for" : "Uptime";
  $("#kpi-uptime").textContent = 
s.proxy ? duration(asleep ? s.proxy.sleeping_since : s.proxy.started_at) : "–";
  $("#kpi-uptime-sub").textContent = asleep ? `no session · up ${duration(s.proxy.started_at)} in all`
    : s.pass && s.pass.proxy_pass_expires_at ? `pass renews ${relative(s.pass.proxy_pass_expires_at)}` : "";

  // Active account card.
  const box = $("#active-account");
  box.replaceChildren();
  if (active) {
    box.append(
      el("div", { class: "account-hero" },
        el("div", { class: "avatar", text: (active.name || "?").charAt(0).toUpperCase() }),
        el("div", {},
          el("div", { class: "account-name", text: active.name }),
          el("div", { class: "account-meta" },
            el("span", { class: "chip " + active.status, text: statusLabel(active) }),
            active.email && active.email !== active.name ? el("span", { text: active.email }) : null))),
      quotaBar(active.usage, state.threshold),
    );
  } else {
    box.append(el("p", { class: "muted", text: s.accounts.total ? "No account is active right now." : "No accounts yet. Add one on the Accounts page." }));
  }

  // Proxy facts.
  const facts = $("#proxy-facts");
  facts.replaceChildren();
  if (s.proxy) {
    fact(facts, "SOCKS5", s.proxy.listen + (s.proxy.login_required ? " (username and password required)" : ""), true);
    fact(facts, "Location", placeName(s.proxy) || "Unknown");
    fact(facts, "Server", s.proxy.upstream, true);
    fact(facts, "Selected by", (s.proxy.selection_source || "").replaceAll("_", " "));
    fact(facts, "Running since", formatTime(s.proxy.started_at));
  } else {
    fact(facts, "State", s.state.message);
  }
  if (s.pass) fact(facts, "Proxy pass", `${s.pass.accepting ? "valid" : "not accepting"}, renews before ${formatTime(s.pass.proxy_pass_expires_at)}`);
  fact(facts, "Data folder", s.data_dir, true);

  renderNotices(s.notices);
  renderTest(test);
  renderRecentLog();
}

// Notices explain requests refused in the last five minutes because of a
// limit (a p
ort Mozilla's proxy refuses, UDP); the server sends only those.
// Each one shows the latest destinations and can be closed on its own;
// closing hides it until the next refusal of the same kind.
const NOTICE_TEXT = {
  port: (n) => [`Mozilla's proxy refused port ${n.detail}`, "It connects to ports 80, 443, 8080, and 8443 only; sites on other ports do not open through it.", "help-ports"],
  command: (n) => [`An application asked for ${n.detail}`, "This type of connection isn't supported by the VPN.", "help-udp"],
  loop: () => ["This program's own connections come back to it", "Another program sends this program's traffic into its proxy, so nothing connects: in PassWall2, turn Localhost Proxy off.", "help-loop"],
};

function noticeKey(n) {
  return `${n.kind}:${n.detail}`;
}

function noticesClosed() {
  try {
    return JSON.parse(localStorage.getItem("fvpn-notices-closed") || "{}") || {};
  } catch {
    return {};
  }
}

function closeNotice(n) {
  const closed = noticesClosed();
  closed[noticeKey(n)] = n.last;
  try { localStorage.setItem("fvpn-notices-closed", JSON.stringify(closed)); } catch { /* storage unavailable */ }
  renderNotices(state.status && state.status.notices);
}

function renderNotices(notices) {
  const box = $("#notices");
  const closed = noticesClosed();
  const shown = (notices || []).filter((n) => NOTICE_TEXT[n.kind] && Date.parse(n.last) > (Date.parse(closed[noticeKey(n)]) || 0));
  box.hidden = shown.length === 0;
  box.replaceChildren(...shown.slice(0, 3).map((n) => {
    const [title, text, anchor] = NOTICE_TEXT[n.kind](n);
    const times = n.count > 1 ? `${n.count} times, last ${relative(n.last)}` : relative(n.last);
    const hosts = n.hosts && n.hosts.length ? el("div", { class: "notice-hosts" },
      el("span", { class: "muted", text: n.hosts.length > 1 ? "Destinations: " : "Destination: " }),
      ...n.hosts.map((h) => el("code", { text: n.kind === "port" ? hostPort(h, n.detail) : h }))) : null;
    return el("div", { class:
 "notice" },
      icon("alert"),
      el("div", { class: "notice-body" },
        el("div", {}, el("strong", { text: title }), el("span", { class: "muted", text: ` · ${times}` })),
        hosts,
        el("div", { class: "muted" }, text + " ",
          el("a", { href: "#help", onclick: (event) => { event.preventDefault(); openHelp(anchor); }, text: "Help" }))),
      el("button", { type: "button", class: "btn ghost icon sm notice-close", title: "Hide", "aria-label": "Hide this note", onclick: () => closeNotice(n) },
        el("span", { text: "×" })));
  }));
}

// hostPort joins a destination and port, with brackets for IPv6.
function hostPort(host, port) {
  return host.includes(":") ? `[${host}]:${port}` : `${host}:${port}`;
}

// Routing settings: the rule lists are textareas (one rule per line) and
// the update interval is edited in days.
function fillRoutingFields(routing) {
  $("#routing-direct").value = (routing.direct || []).join("\n");
  $("#routing-block").value = (routing.block || []).join("\n");
  const hours = parseInt((String(routing.update_interval || "").match(/(\d+)h/) || [])[1] || "240", 10);
  $("#routing-days").value = Math.max(1, Math.round(hours / 24));
  syncAdsSwitch();
}

// "Block ads" is a shortcut for one Block rule, which the list shows too.
const ADS_RULE = "geosite:category-ads-all";

function blockLines() {
  return $("#routing-block").value.split("\n").map((line) => line.trim()).filter(Boolean);
}

function syncAdsSwitch() {
  $("#routing-ads").checked = blockLines().some((rule) => rule.toLowerCase() === ADS_RULE);
}

$("#routing-ads").addEventListener("change", (event) => {
  const others = blockLines().filter((rule) => rule.toLowerCase() !== ADS_RULE);
  $("#routing-block").value = (event.target.checked ? [...others, ADS_RULE] : others).join("\n");
});
$("#routing-block").addEventListener("input", syncAdsSwitch);

function routingFromForm(config) {
  const lines = (selector) => $(selector).value.split("\n").map((line) => lin
e.trim()).filter(Boolean);
  config.routing = config.routing || {};
  config.routing.direct = lines("#routing-direct");
  config.routing.block = lines("#routing-block");
  const days = Math.min(365, Math.max(1, parseInt($("#routing-days").value, 10) || 10));
  config.routing.update_interval = `${days * 24}h`;
}

async function loadRoutingStatus() {
  renderRoutingStatus(await api("GET", "/api/routing"));
}

function renderRoutingStatus(view) {
  state.regionRules = view.region_rules || [];
  renderSourceSelect(view.sources || []);
  const [label, cls, note] = !view.enabled ? ["Off", "", "Everything goes through Mozilla"]
    : view.active ? ["On", "ok", ""]
    : ["Not working", "bad", `Everything goes through Mozilla: ${view.error || "the files are loading"}`];
  // Node.replaceChildren writes null as the text "null"; leave it out.
  $("#routing-state").replaceChildren(...[
    el("span", { class: `chip ${cls}`, text: view.updating ? "Downloading…" : label }),
    note ? el("span", { class: "muted small", text: note }) : null,
  ].filter(Boolean));
  const files = view.files || [];
  // The oldest file says when the files were last brought up to date.
  const oldest = files.map((f) => validDate(f.updated_at)).filter(Boolean).sort((a, b) => a - b)[0];
  $("#routing-files").replaceChildren(...[
    files.length
      ? el("span", { text: `Updated ${relative(oldest)}` })
      : el("span", { text: "Not downloaded yet" }),
    files.length ? el("span", { class: "muted", text: files.map((f) => `${f.name} ${(f.size / 1048576).toFixed(1)} MB`).join(" · ") }) : null,
    view.last_error ? el("span", { class: "form-error", text: `The last update failed: ${view.last_error}` }) : null,
  ].filter(Boolean));
}

// The list source fills the two URL fields; URLs typed by hand make it
// "Set by hand".
function renderSourceSelect(sources) {
  state.listSources = sources;
  const select = $("#routing-source");
  if (select.options.length !== sources.length + 1) {
    select.replac
eChildren(el("option", { value: "", text: "Set by hand (the URLs below)" }), ...sources.map((s) => el("option", { value: s.id, text: s.name })));
  }
  syncSourceSelect();
}

function syncSourceSelect() {
  const site = $('#settings-form input[name="routing.geosite_url"]').value.trim();
  const ip = $('#settings-form input[name="routing.geoip_url"]').value.trim();
  const match = (state.listSources || []).find((s) => s.geosite_url === site && s.geoip_url === ip);
  $("#routing-source").value = match ? match.id : "";
}

$("#routing-source").addEventListener("change", (event) => {
  const src = (state.listSources || []).find((s) => s.id === event.target.value);
  if (!src) return;
  $('#settings-form input[name="routing.geosite_url"]').value = 

... [Content truncated]