"""Check the live Sheet's scavenger hunt tabs, separately from trail data."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import shutil
from urllib.request import urlopen

from fetch_master_sheet import SHEET_ID, tab_urls
from hunts import HUNT_API, HUNT_TABS, ROOT, build_hunts, contract_errors, read_tabs, serialize, tabs_present

TRAILS = ROOT/'server/api/v5/trails.json'


def evaluate(rows, published, locations):
    """Compare hunt rows with the published hunt document."""
    result = {'status': 'PASSED', 'problems': [], 'warnings': [], 'changed': False, 'candidate': None}
    if not tabs_present(rows):
        result['status'] = 'NOT_SET_UP'
        if any(hunt['status'] == 'Active' for hunt in published['hunts']):
            result['status'] = 'FAILED'
            result['problems'] = [{'record': 'Hunt tabs', 'source': '',
                                   'issue': 'The Badges, Hunt Items or Hunt Dots tab is missing, empty or has changed headers.'}]
        return result
    candidate, problems, result['warnings'] = build_hunts(rows, locations)
    if not problems:
        problems = [{'record': 'Hunt data', 'issue': issue, 'source': ''} for issue in contract_errors(candidate)]
    if problems:
        return {**result, 'status': 'FAILED', 'problems': problems}
    return {**result, 'candidate': candidate, 'changed': candidate != published}


def check(source, published):
    return evaluate(read_tabs(source), json.loads(Path(published).read_text()),
                    json.loads(TRAILS.read_text())['locations'])


def download(directory):
    directory.mkdir(parents=True, exist_ok=True)
    for tab, url in tab_urls(SHEET_ID, HUNT_TABS).items():
        with urlopen(url, timeout=30) as response:
            (directory/f'{tab}.csv').write_bytes(response.read())


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-dir', type=Path, required=True)
    parser.add_argument('--source', type=Path, help='Use existing CSV files instead of downloading')
    parser.add_argument('--published', type=Path, default=HUNT_API/'hunts.json')
    args = parser.parse_args(argv)
    output = args.output_dir.resolve()
    if output.is_relative_to(ROOT/'server'):
        parser.error('Use a review output directory outside server/')
    output.mkdir(parents=True, exist_ok=True)
    for name in ('hunts.json', 'hunt-report.json'):
        (output/name).unlink(missing_ok=True)
    source = args.source or output/'hunt-sheet'
    try:
        if args.source is None:
            shutil.rmtree(source, ignore_errors=True)
            download(source)
        result = check(source, args.published)
    except (OSError, ValueError, KeyError) as error:
        print(f'The hunt tabs could not be checked: {error}')
        return 2
    candidate = result.pop('candidate')
    if candidate is not None:
        (output/'hunts.json').write_text(serialize(candidate))
    result['checkedAt'] = datetime.now(timezone.utc).isoformat(timespec='seconds')
    (output/'hunt-report.json').write_text(json.dumps(result, indent=2) + '\n')
    print(f'Scavenger hunt check: {result["status"]}' + (' (changed)' if result['changed'] else ''))
    for problem in result['problems']:
        print(f'  {problem["record"]}: {problem["issue"]}')
    for warning in result['warnings']:
        print(f'  Warning: {warning}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
