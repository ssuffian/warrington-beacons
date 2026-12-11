// Read-only view of the live master Sheet for the status page's Sheet tab.

function csvRows(text) {
  if (/^\s*</.test(text)) throw Error("Received a web page instead of CSV. Check the Sheet is shared publicly.");
  text = text.replace(/^﻿/, "");
  const rows = []; let row = [], field = "", quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (c === '"') {
      if (quoted && text[i + 1] === '"') { field += '"'; i++; }
      else if (quoted || field === "") quoted = !quoted;
      else throw Error("Invalid quote in CSV.");
    } else if (c === "," && !quoted) { row.push(field); field = ""; }
    else if ((c === "\n" || c === "\r") && !quoted) {
      row.push(field); if (row.some(v => v !== "")) rows.push(row);
      row = []; field = ""; if (c === "\r" && text[i + 1] === "\n") i++;
    } else field += c;
  }
  if (quoted) throw Error("CSV has an unclosed quoted field.");
  row.push(field); if (row.some(v => v !== "")) rows.push(row);
  return rows;
}

// Columns with a blank header (empty trailing columns in the export) are dropped.
// Each row keeps its Sheet row number so it can link back to the Sheet.
function sheetTable(text) {
  const [head = [], ...body] = csvRows(text);
  const keep = head.map((h, i) => [h.trim(), i]).filter(([h]) => h);
  return {
    headers: keep.map(([h]) => h),
    rows: body
      .map((values, index) => ({ sheetRow: index + 2, cells: keep.map(([, i]) => (values[i] ?? "").trim()) }))
      .filter(row => row.cells.some(Boolean)),
  };
}

const sheetView = { tables: {}, errors: {}, tab: null, loading: null, loadedAt: null };

function ensureSheetLoaded() {
  if (sheetView.loading) return sheetView.loading;
  return sheetView.loadedAt ? Promise.resolve() : loadSheet();
}

// Rows of one tab as objects keyed by header, each with its Sheet row number.
function sheetRecords(tab) {
  const data = sheetView.tables[tab];
  if (!data) return [];
  return data.rows.map(row => Object.assign(
    { sheetRow: row.sheetRow },
    Object.fromEntries(data.headers.map((header, i) => [header, row.cells[i]]))
  ));
}

async function loadSheet() {
  const panel = document.querySelector("#sheet");
  const status = panel.querySelector("#sheet-status");
  const refresh = panel.querySelector("#sheet-refresh");
  const urls = JSON.parse(panel.dataset.tabs);
  refresh.disabled = true;
  status.textContent = "Loading the live Sheet…";
  let done;
  sheetView.loading = new Promise(resolve => { done = resolve; });
  await Promise.all(Object.entries(urls).map(async ([tab, url]) => {
    try {
      const response = await fetch(url, { cache: "no-store", signal: AbortSignal.timeout(15000) });
      if (!response.ok) throw Error(`HTTP ${response.status}`);
      sheetView.tables[tab] = sheetTable(await response.text());
      delete sheetView.errors[tab];
    } catch (error) {
      // Keep the last good copy of this tab, if any, and say it failed.
      sheetView.errors[tab] = error.message || "Could not load this tab.";
    }
  }));
  sheetView.loading = null;
  sheetView.loadedAt = new Date();
  sheetView.tab ??= Object.keys(urls).find(tab => sheetView.tables[tab]) ?? Object.keys(urls)[0];
  refresh.disabled = false;
  try {
    renderSheet();
    if (mapView.map) drawMap(false);
  } finally { done(); }
}

function renderSheet() {
  const panel = document.querySelector("#sheet");
  const urls = JSON.parse(panel.dataset.tabs);
  const tabs = panel.querySelector("#sheet-tabs");
  const query = panel.querySelector("#sheet-search").value.trim().toLowerCase();
  const status = panel.querySelector("#sheet-status");
  const table = panel.querySelector("#sheet-table");

  tabs.replaceChildren(...Object.keys(urls).map(tab => {
    const button = document.createElement("button");
    button.type = "button";
    const count = sheetView.tables[tab]?.rows.length;
    button.textContent = count == null ? tab : `${tab} (${count})`;
    button.setAttribute("aria-pressed", String(tab === sheetView.tab));
    if (sheetView.errors[tab]) button.classList.add("failed");
    button.addEventListener("click", () => { sheetView.tab = tab; renderSheet(); });
    return button;
  }));

  const data = sheetView.tables[sheetView.tab];
  const error = sheetView.errors[sheetView.tab];
  const time = sheetView.loadedAt?.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
  const head = table.querySelector("thead"), body = table.querySelector("tbody");
  if (!data) {
    head.replaceChildren(); body.replaceChildren();
    status.textContent = `${sheetView.tab} could not be loaded: ${error}`;
    return;
  }
  const rows = data.rows.filter(row => !query || row.cells.some(cell => cell.toLowerCase().includes(query)));
  status.textContent = (error ? `Showing the last copy; refresh failed: ${error}. ` : "") +
    `${rows.length} of ${data.rows.length} rows · loaded at ${time}`;

  const headRow = document.createElement("tr");
  for (const label of ["Row", ...data.headers]) {
    const th = document.createElement("th");
    th.scope = "col";
    th.textContent = label;
    headRow.append(th);
  }
  head.replaceChildren(headRow);
  body.replaceChildren(...rows.map(row => {
    const tr = document.createElement("tr");
    const number = document.createElement("th");
    number.scope = "row";
    const href = sheetRow(`${sheetView.tab} row ${row.sheetRow}`);
    if (href) {
      const link = document.createElement("a");
      link.href = href; link.target = "_blank"; link.rel = "noopener";
      link.textContent = row.sheetRow;
      number.append(link);
    } else number.textContent = row.sheetRow;
    tr.append(number);
    for (const cell of row.cells) {
      const td = document.createElement("td");
      if (/^https:\/\/\S+$/.test(cell)) {
        const link = document.createElement("a");
        link.href = cell; link.target = "_blank"; link.rel = "noopener";
        link.textContent = cell.replace(/^https:\/\/(trails\.warringtoneac\.org)?/, "");
        td.append(link);
      } else td.textContent = cell;
      tr.append(td);
    }
    return tr;
  }));
}
