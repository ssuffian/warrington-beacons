// Bound to the Warrington Talking Trails master Google Sheet.
function onOpen() {
  SpreadsheetApp.getUi().createMenu('Trail data')
    .addItem('Check beacon rows', 'checkBeaconRows')
    .addToUi();
}

function onEdit(event) {
  const range = event.range;
  if (range.getSheet().getName() !== 'Beacons') return;

  const first = range.getRow();
  const last = range.getLastRow();
  const errors = beaconIssuesFromSheet(range.getSheet()).filter(
    ({row, duplicateOf}) => (row >= first && row <= last) ||
      (duplicateOf >= first && duplicateOf <= last),
  );
  if (errors.length) {
    const more = errors.length > 1 ? ' More in Trail data → Check beacon rows.' : '';
    event.source.toast(formatBeaconIssue(errors[0]) + more, 'Check Beacons', 10);
  }
}

function checkBeaconRows() {
  const sheet = SpreadsheetApp.getActive().getSheetByName('Beacons');
  const ui = SpreadsheetApp.getUi();
  if (!sheet) {
    ui.alert('The Beacons tab is missing.');
    return;
  }
  const issues = beaconIssuesFromSheet(sheet);
  if (!issues.length) {
    ui.alert('The Beacons tab passed its in-Sheet checks.');
    return;
  }
  const entries = issues.slice(0, 20).map(formatBeaconIssue);
  if (issues.length > entries.length) {
    entries.push('', 'Fix these rows and check again to see the remaining issues.');
  }
  ui.alert('Beacon issues (' + issues.length + ')', entries.join('\n'), ui.ButtonSet.OK);
}

function formatBeaconIssue({row, key, message}) {
  const label = key ? ' (' + key + ')' : '';
  return 'Beacons row ' + row + label + ' — ' + message;
}

function beaconIssuesFromSheet(sheet) {
  return findBeaconIssues(sheet.getDataRange().getDisplayValues());
}

function findBeaconIssues(values) {
  const [headers, ...rows] = values;
  const names = {
    key: ['recordKey'], inclusion: ['App Inclusion', 'appStatus'],
    major: ['Major', 'beaconMajor'], minor: ['Minor', 'id'],
    iBeacon: ['iBeacon UUID', 'iBeaconUUID'],
    altBeacon: ['AltBeacon UUID', 'altBeaconUUID'],
  };
  const columns = Object.fromEntries(Object.entries(names).map(([field, aliases]) =>
    [field, headers.findIndex(header => aliases.includes(header.trim()))]));
  const required = ['key', 'inclusion', 'major', 'minor'];
  const missing = required.filter(field => columns[field] < 0);
  if (missing.length) {
    return [{
      row: 1,
      message: 'Missing ' + missing.map(field => names[field][0]).join(', ') + ' header.',
    }];
  }
  const hasUuidColumns = columns.iBeacon >= 0 || columns.altBeacon >= 0;
  const issues = [];
  const keys = new Map();
  const minors = new Map();
  const validInclusion = new Set(['Active', 'Draft', 'Retired']);
  const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

  for (const [index, cells] of rows.entries()) {
    if (cells.every(cell => !cell.trim())) continue;
    const read = field => (cells[columns[field]] || '').trim();
    const row = index + 2;
    const key = read('key');
    const inclusion = read('inclusion');
    const issue = (message, duplicateOf = undefined) => issues.push({row, key, message, duplicateOf});

    if (!key) issue('Enter a recordKey.');
    if (key && keys.has(key)) {
      issue('This recordKey also appears on row ' + keys.get(key) + '.', keys.get(key));
    }
    if (key && !keys.has(key)) keys.set(key, row);
    if (inclusion && !validInclusion.has(inclusion)) {
      issue('Choose Active, Draft, or Retired for App Inclusion.');
    }
    if (inclusion !== 'Active') continue;

    const major = read('major');
    const minor = read('minor');
    const iBeacon = read('iBeacon');
    const altBeacon = read('altBeacon');
    if (!minor) {
      if (major || iBeacon || altBeacon) {
        issue('Enter the hardware Minor or clear Major and UUIDs for a place without a beacon.');
      }
      continue;
    }
    if (!isBeaconNumber(major)) issue('Enter a Major from 0 to 65535.');
    if (!isBeaconNumber(minor)) {
      issue('Enter a Minor from 0 to 65535.');
    } else if (minors.has(Number(minor))) {
      issue('This Minor also appears on active row ' + minors.get(Number(minor)) + '.', minors.get(Number(minor)));
    } else {
      minors.set(Number(minor), row);
    }
    if (hasUuidColumns && !iBeacon && !altBeacon) issue('Enter an iBeacon UUID or AltBeacon UUID.');
    if (iBeacon && !uuidPattern.test(iBeacon)) issue('Enter a UUID in iBeacon UUID using the 8-4-4-4-12 format.');
    if (altBeacon && !uuidPattern.test(altBeacon)) issue('Enter a UUID in AltBeacon UUID using the 8-4-4-4-12 format.');
  }
  return issues;
}

function isBeaconNumber(text) {
  return /^\d+$/.test(text) && Number(text) <= 65535;
}
