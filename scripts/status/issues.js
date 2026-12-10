const sheetTabs = {"Beacons": "18360526", "Locations": "953824124", "Trails": "88076197", "Stop Content": "1173233211"};

function sheetRow(source) {
  const match = /^(Beacons|Locations|Trails|Stop Content) rows? (\d+)\b/.exec(source);
  if (!match) return null;
  const url = new URL(document.querySelector("#sheet-link").href);
  url.hash = "gid=" + sheetTabs[match[1]] + "&range=A" + match[2];
  return url.href;
}

function showIssues(errors, list, disclosure, summary, description, context = '') {
  const groups = new Map();
  for (const error of errors) {
    const group = groups.get(error.source) || [];
    group.push(error.message);
    groups.set(error.source, group);
  }
  const uuidOnly = errors.every(error => /^Invalid (iBeaconUUID|altBeaconUUID)$/.test(error.message));
  const count = errors.length;
  summary.textContent = count + (count === 1 ? " validation issue" : " validation issues");
  if (uuidOnly) {
    description.textContent = context || "The validator flagged UUID fields on the listed rows.";
    summary.textContent += " across " + groups.size + (groups.size === 1 ? " source" : " sources");
  } else {
    description.textContent = errors[0].message;
  }
  for (const [source, messages] of groups) {
    const item = document.createElement("li");
    const row = sheetRow(source);
    const label = document.createElement(row ? "a" : "strong");
    if (row) label.href = row;
    label.textContent = source || "App data";
    const detail = document.createElement("div");
    detail.textContent = messages.map(message => message.replace(/^Invalid iBeaconUUID$/, "Invalid iBeacon UUID")
      .replace(/^Invalid altBeaconUUID$/, "Invalid AltBeacon UUID")).join(" · ");
    item.append(label, detail);
    list.append(item);
  }
  disclosure.hidden = false;
}

const PUBLISHING_WORKFLOW = "https://github.com/ssuffian/warrington-beacons/actions/workflows/prepare-data-release.yml";
const PUBLISHING_RUNS = "https://api.github.com/repos/ssuffian/warrington-beacons/actions/workflows/prepare-data-release.yml/runs?branch=main&event=workflow_dispatch&per_page=1";

async function jsonOrEmpty(url) {
  try {
    const response = await fetch(url, {cache: "no-store", signal: AbortSignal.timeout(7000)});
    return response.ok ? await response.json() : {};
  } catch {
    return {};
  }
}

async function loadPublishingAttempt() {
  const [snapshot, feed] = await Promise.all([
    jsonOrEmpty("./publishing-attempt.json"),
    jsonOrEmpty(PUBLISHING_RUNS)
  ]);
  const run = feed.workflow_runs?.[0];
  const newer = run && (!snapshot.runId || run.id > snapshot.runId ||
    (run.id === snapshot.runId && run.status === "completed" && snapshot.outcome === "inProgress"));
  const attempt = newer ? {
    runUrl: run.html_url,
    startedAt: run.run_started_at || run.created_at,
    outcome: run.status !== "completed" ? (run.status === "queued" ? "queued" : "inProgress")
      : run.conclusion === "cancelled" ? "cancelled" : "completed"
  } : snapshot;

  const outcomes = {
    blocked: ["Validation failed", "Validation blocked this run"],
    appUpdateRequired: ["App update needed", "App update required"],
    merged: ["Merged", "Release pull request merged"],
    review: ["In review", "Release pull request open"],
    closed: ["Review closed", "Release pull request closed"],
    noChanges: ["Up to date", "No changes to publish"],
    completed: ["Completed", "Run completed"],
    failed: ["Failed", "Publishing run failed"],
    cancelled: ["Cancelled", "Publishing run cancelled"],
    queued: ["Queued", "Publishing run queued"],
    inProgress: ["Running", "Publishing run in progress"]
  };
  if (!Object.hasOwn(outcomes, attempt.outcome)) return;

  const panel = document.querySelector("#attempt");
  const metric = document.querySelector("#attempt-kpi");
  const runLink = panel.querySelector("#run-link");
  const review = panel.querySelector("#review-link");
  const issues = panel.querySelector("#attempt-issues");
  const list = issues.querySelector("ul");
  const note = panel.querySelector("#attempt-note");
  const date = new Date(attempt.checkedAt || attempt.startedAt);
  const api = (attempt.versions || []).join(", ");
  const previousAPI = api && !attempt.versions.includes(panel.dataset.currentApi);
  const options = {timeZone:"America/New_York", month:"short", day:"numeric", year:"numeric",
    hour:"numeric", minute:"2-digit", timeZoneName:"short"};

  metric.dataset.outcome = attempt.outcome;
  panel.dataset.outcome = attempt.outcome;
  metric.textContent = outcomes[attempt.outcome][0];
  panel.querySelector("#attempt-result").textContent = outcomes[attempt.outcome][1];
  panel.querySelector("#attempt-date").textContent = [
    api && "API " + api,
    !Number.isNaN(date.valueOf()) && date.toLocaleString("en-US", options)
  ].filter(Boolean).join(" · ");
  document.querySelector("#attempt-kpi-meta").textContent = api ? "API " + api : "";
  note.hidden = !previousAPI && attempt.outcome !== "appUpdateRequired" && !(newer && attempt.outcome === "completed");
  note.textContent = previousAPI ? "This run checked an earlier API. See Live validation for the current Sheet."
    : attempt.outcome === "appUpdateRequired" ? APP_UPDATE_REQUIRED : "Open the run for its result while the dashboard refreshes.";
  runLink.href = githubLink(attempt.runUrl) || PUBLISHING_WORKFLOW;
  runLink.textContent = "View publishing run ↗";
  const reviewHref = githubLink(attempt.pullUrl);
  review.hidden = !reviewHref;
  if (reviewHref) {
    review.href = reviewHref;
    review.textContent = "View release pull request ↗";
  }
  list.replaceChildren();
  issues.hidden = true;
  if (attempt.problems?.length) {
    showIssues(attempt.problems.map(problem => ({message: problem.issue, source: problem.source || problem.record})),
      list, issues, issues.querySelector("summary"), panel.querySelector("#attempt-description"));
  }
}

function githubLink(value) {
  return typeof value === "string" && value.startsWith("https://github.com/ssuffian/warrington-beacons/") ? value : null;
}
