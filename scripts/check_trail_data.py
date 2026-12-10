"""Check one Sheet snapshot against the release contracts and write a review report."""

import argparse
import csv
from datetime import datetime, timezone
from email.message import EmailMessage
import json
import os
from pathlib import Path
import smtplib
import ssl
import subprocess
import sys
import shutil

from fetch_master_sheet import SHEET_ID, tab_hashes
from master_sheet import APP_UPDATE_REQUIRED, ROOT, requires_app_update, tables
from validate_api_contract import candidate_issues

VERSIONS = ('v5',)


def source_details(source, record, issue):
    """Locate the source row and explain the most common editor errors."""
    try:
        rows_by_tab = tables(source)
    except (ValueError, KeyError, OSError):
        return ''
    if record.startswith('Location ') and issue.startswith('Locations contains more than one row'):
        location_id = record.removeprefix('Location ')
        matches = [
            str(number) for number, row in enumerate(rows_by_tab.get('Locations', []), 2)
            if row.get('id') == location_id
        ]
        return f'Locations rows {", ".join(matches)}' if matches else ''
    for tab, rows in rows_by_tab.items():
        for number, row in enumerate(rows, 2):
            identity = row.get('recordKey') if tab == 'Beacons' else row.get('id')
            expected = identity if tab == 'Beacons' else f'{"Location" if tab == "Locations" else "Trail"} {identity}'
            if expected != record:
                continue
            label = f'{tab} row {number}'
            if row.get('name'):
                label += f' ({row["name"]})'
            if issue in ('Needs review', 'Location needs approval', 'Trail needs approval'):
                return f'{label}: reviewStatus = {row.get("reviewStatus", "")!r}. Review the row, then select Approved.'
            if issue == 'Invalid appStatus':
                return f'{label}: App Inclusion = {row.get("appStatus", "")!r}. Select Draft, Active or Retired.'
            return label
    return ''


def check_snapshot(source, kml, output, versions=VERSIONS):
    """Use the release generator and frozen contracts."""
    problems = []
    for version in versions:
        directory = output/version
        result = subprocess.run(
            [sys.executable, str(ROOT/'scripts/master_sheet.py'), str(source),
             '--kml', str(kml), '--api-version', version, '--output-dir', str(directory)],
            capture_output=True, text=True, timeout=180,
        )
        directory.mkdir(parents=True, exist_ok=True)
        (directory/'generator.log').write_text(result.stdout + result.stderr)
        if result.returncode:
            report = directory/'validation.csv'
            errors = []
            if report.exists():
                with report.open() as stream:
                    errors = list(csv.DictReader(stream))
            for error in errors:
                stage = 'App update required' if requires_app_update(error['issue']) else 'Sheet/KML'
                problems.append({'version': version, 'stage': stage, **error,
                                 'source': source_details(source, error['record'], error['issue'])})
            if not errors:
                problems.append({'version': version, 'stage': 'Generator', 'record': 'Input',
                                 'issue': (result.stdout + result.stderr).strip(), 'source': ''})
            continue
        candidate = json.loads((directory/'candidate.json').read_text())
        schema = json.loads((ROOT/'server/api'/version/'schema.json').read_text())
        for issue, app_update in candidate_issues(schema, candidate):
            stage = 'App update required' if app_update else 'JSON schema/relationships'
            problems.append({'version': version, 'stage': stage,
                             'record': str(ROOT/'server/api'/version/'schema.json'),
                             'issue': issue, 'source': ''})
    return problems


def write_report(output, problems, run_url='', *, sheet_tabs=None, matches_published=None, versions=VERSIONS):
    status = 'FAILED' if problems else 'PASSED'
    checked_at = datetime.now(timezone.utc).isoformat(timespec='seconds')
    lines = [f'Trail data check: {status}',
             f'Checked: {checked_at}',
             'API versions: '+', '.join(versions)]
    if matches_published is True:
        lines.append('Published data: unchanged. This check creates no release pull request.')
    elif matches_published is False:
        lines.append('Published data: changed. Prepare trail data release opens a review pull request.')
    lines.append('')
    if run_url:
        lines.extend([f'Workflow run: {run_url}', ''])
    if not problems:
        lines.append('The snapshot passed Sheet/KML validation and the selected JSON contracts.')
    else:
        # One editor mistake often affects both versions; show it once.
        grouped = {}
        for problem in problems:
            key = tuple(problem.get(k, '') for k in ('stage', 'record', 'issue', 'source'))
            grouped.setdefault(key, []).append(problem['version'])
        if any(problem['stage'] == 'App update required' for problem in problems):
            lines.append(APP_UPDATE_REQUIRED)
        lines.append(f'{len(grouped)} distinct problem(s):')
        for index, ((stage, record, issue, source), affected_versions) in enumerate(grouped.items(), 1):
            lines.extend(['', f'{index}. {record} ({", ".join(affected_versions)}; {stage})',
                          f'   {issue}'])
            if source:
                lines.append(f'   {source}')
        lines.extend(['', 'Fix the source values, then rerun the check.',
                      'A failed Sheet/KML check blocks candidate generation, so JSON schema checks for that version remain pending.'])
    text = '\n'.join(lines) + '\n'
    output.mkdir(parents=True, exist_ok=True)
    (output/'report.txt').write_text(text)
    report = {'status': status, 'checkedAt': checked_at, 'problems': problems, 'versions': versions}
    if sheet_tabs is not None:
        report['sheetTabs'] = sheet_tabs
    if matches_published is not None:
        report['matchesPublished'] = matches_published
    (output/'report.json').write_text(json.dumps(report, indent=2)+'\n')
    (output/'report.md').write_text('```text\n'+text.replace('```', "'''")+'```\n')
    return text


def send_failure_email(report, environ=None):
    env = os.environ if environ is None else environ
    required = ('SMTP_HOST', 'SMTP_USERNAME', 'SMTP_PASSWORD', 'EMAIL_FROM', 'EMAIL_TO')
    missing = [name for name in required if not env.get(name)]
    if missing:
        return 'Email not configured: '+', '.join(missing)
    message = EmailMessage()
    message['Subject'] = 'Warrington trail data: validation failed'
    message['From'] = env['EMAIL_FROM']
    message['To'] = env['EMAIL_TO']
    message.set_content(report)
    context = ssl.create_default_context()
    port = int(env.get('SMTP_PORT') or '465')
    if port == 465:
        connection = smtplib.SMTP_SSL(env['SMTP_HOST'], port, timeout=30, context=context)
    else:
        connection = smtplib.SMTP(env['SMTP_HOST'], port, timeout=30)
    with connection as smtp:
        if port != 465:
            smtp.starttls(context=context)
        smtp.login(env['SMTP_USERNAME'], env['SMTP_PASSWORD'])
        smtp.send_message(message)
    return 'Failure email sent.'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, help='Use an existing workbook or CSV directory instead of downloading')
    parser.add_argument('--sheet-id', default=SHEET_ID)
    parser.add_argument('--api-version', choices=('v2', 'v3', 'v4', 'v5'), default=VERSIONS[0])
    parser.add_argument('--kml', type=Path, default=ROOT/'server/talking-trails.kml')
    parser.add_argument('--output-dir', type=Path, required=True)
    parser.add_argument('--send-failure-email', action='store_true')
    args = parser.parse_args()
    versions = (args.api_version,)
    output = args.output_dir.resolve()
    if output == ROOT or output.is_relative_to(ROOT/'server'):
        parser.error('Use a review output directory outside server/')
    output.mkdir(parents=True, exist_ok=True)
    source = args.source or output/'sheet'
    # Avoid stale CSV/candidate reports when reusing an output directory.
    if args.source and any(source.resolve().is_relative_to(output/version) for version in versions):
        parser.error('Source must be outside the generated API output folders')
    for version in versions:
        shutil.rmtree(output/version, ignore_errors=True)
    sheet_tabs = matches_published = None
    try:
        if args.source is None:
            shutil.rmtree(source, ignore_errors=True)
            result = subprocess.run([sys.executable, str(ROOT/'scripts/fetch_master_sheet.py'),
                                     args.sheet_id, str(source)], capture_output=True, text=True, timeout=150)
            (output/'download.log').write_text(result.stdout+result.stderr)
            if result.returncode:
                raise ValueError('Sheet download failed. '+result.stderr.strip())
            sheet_tabs = tab_hashes(source, args.sheet_id)
        problems = check_snapshot(source, args.kml, output, versions)
        if not problems:
            kml = args.kml.read_bytes()
            matches_published = all(
                json.loads((output/version/'candidate.json').read_text())
                == json.loads((ROOT/'server/api'/version/'trails.json').read_text())
                and kml == (ROOT/'server/api'/version/'talking-trails.kml').read_bytes()
                for version in versions
            )
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as exc:
        problems = [{'version': '/'.join(versions), 'stage': 'Input/runtime', 'record': 'Snapshot',
                     'issue': str(exc), 'source': ''}]
    repo, run_id = os.environ.get('GITHUB_REPOSITORY'), os.environ.get('GITHUB_RUN_ID')
    run_url = f'https://github.com/{repo}/actions/runs/{run_id}' if repo and run_id else ''
    report = write_report(output, problems, run_url, sheet_tabs=sheet_tabs, matches_published=matches_published, versions=versions)
    print(report)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as stream:
            stream.write((output/'report.md').read_text())
    if problems and args.send_failure_email:
        try:
            delivery = send_failure_email(report)
        except (OSError, ValueError, smtplib.SMTPException):
            delivery = 'Failure email could not be sent. Check SMTP settings; the report is saved with this run.'
        (output/'email-status.txt').write_text(delivery+'\n')
        print(delivery)
    return 1 if problems else 0


if __name__ == '__main__':
    raise SystemExit(main())
