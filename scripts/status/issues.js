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

async function loadPublishingAttempt() {
  const outcomes = {
    blocked: "Publication blocked",
    published: "Changes published",
    noChanges: "No changes to publish",
    passed: "Validation passed",
    failed: "Publishing run failed",
    inProgress: "Publishing run in progress"
  };
  try {
    const response = await fetch("./publishing-attempt.json", {cache: "no-store"});
    if (!response.ok) return;
    const attempt = await response.json();
    if (!Object.hasOwn(outcomes, attempt.outcome)) return;
    const panel = document.querySelector("#attempt");
    const result = panel.querySelector("#attempt-result");
    result.textContent = outcomes[attempt.outcome];
    const metric = document.querySelector("#attempt-kpi");
    metric.textContent = {blocked: "Blocked", published: "Published", noChanges: "No changes", passed: "Passed", failed: "Failed", inProgress: "Running"}[attempt.outcome];
    metric.dataset.outcome = attempt.outcome;
    panel.dataset.outcome = attempt.outcome;
    const date = new Date(attempt.checkedAt || attempt.startedAt);
    if (!Number.isNaN(date.valueOf())) {
      const time = document.createElement("time");
      time.dateTime = date.toISOString();
      time.textContent = date.toLocaleString("en-US", {timeZone:"America/New_York", month:"short", day:"numeric", year:"numeric", hour:"numeric", minute:"2-digit", timeZoneName:"short"});
      panel.querySelector("#attempt-date").append(time);
    }
    if (attempt.runUrl && new URL(attempt.runUrl).origin === "https://github.com") {
      const link = panel.querySelector("#run-link");
      link.href = attempt.runUrl;
      link.textContent = "View scheduled check ↗";
    }
    if (attempt.problems?.length) {
      const issues = panel.querySelector("#attempt-issues");
      const detail = document.createElement("p");
      issues.querySelector("summary").after(detail);
      showIssues(attempt.problems.map(problem => ({message: problem.issue, source: problem.source || problem.record})),
        issues.querySelector("ul"), issues, issues.querySelector("summary"), detail);
    }
  } catch {
    // Keep the server-rendered fallback and workflow link when the run is unavailable.
  }
}
