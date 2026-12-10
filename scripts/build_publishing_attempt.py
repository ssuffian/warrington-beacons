"""Collect the most recent reviewed-release workflow result for the status page."""

import argparse
import json
from pathlib import Path
from subprocess import check_output, run
from tempfile import TemporaryDirectory


ARTIFACT = "publishing-validation"
VALIDATION_STAGES = {"Sheet/KML", "JSON schema/relationships"}


def api(endpoint, **fields):
    args = ["gh", "api", "--method", "GET", endpoint]
    for key, value in fields.items():
        args.extend(["-f", f"{key}={value}"])
    return json.loads(check_output(args, text=True, timeout=20))


def validation_report(repo, run_id):
    with TemporaryDirectory() as directory:
        download = run(
            ["gh", "run", "download", str(run_id), "--repo", repo,
             "--name", ARTIFACT, "--dir", directory],
            capture_output=True, timeout=30,
        )
        report = Path(directory) / "report.json"
        if download.returncode == 0 and report.is_file():
            return json.loads(report.read_text(encoding="utf-8"))
    return {}


def attempt_outcome(workflow, report, pull):
    if workflow["status"] != "completed":
        return "inProgress"
    problems = report.get("problems", [])
    if any(problem["stage"] == "App update required" for problem in problems):
        return "appUpdateRequired"
    if problems and all(problem["stage"] in VALIDATION_STAGES for problem in problems):
        return "blocked"
    if workflow["conclusion"] == "cancelled":
        return "cancelled"
    if workflow["conclusion"] != "success":
        return "failed"
    if pull:
        if pull["merged_at"]:
            return "merged"
        return "review" if pull["state"] == "open" else "closed"
    return "noChanges" if report.get("matchesPublished") else "completed"


def latest_attempt(repo, branch):
    base = f"repos/{repo}"
    runs = api(f"{base}/actions/workflows/prepare-data-release.yml/runs",
               event="workflow_dispatch", branch=branch, per_page=1)["workflow_runs"]
    if not runs:
        return {}
    workflow = runs[0]
    run_id = workflow["id"]
    report = validation_report(repo, run_id) if workflow["status"] == "completed" else {}
    versions = report.get("versions", [])
    pull = None
    if versions and report.get("status") == "PASSED" and not report.get("matchesPublished"):
        owner = repo.split("/", maxsplit=1)[0]
        head = f"{owner}:data-release-{versions[0]}-{run_id}-{workflow['run_attempt']}"
        pulls = api(f"{base}/pulls", state="all", head=head, per_page=1)
        pull = pulls[0] if pulls else None
    return {
        "runId": run_id,
        "runUrl": workflow["html_url"],
        "startedAt": workflow["run_started_at"],
        "checkedAt": report.get("checkedAt"),
        "versions": versions,
        "outcome": attempt_outcome(workflow, report, pull),
        "pullUrl": pull["html_url"] if pull else None,
        "problems": [{key: item.get(key, "") for key in ("record", "issue", "source")}
                     for item in report.get("problems", [])],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo")
    parser.add_argument("branch")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text("{}\n", encoding="utf-8")
    args.output.write_text(json.dumps(latest_attempt(args.repo, args.branch)) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
