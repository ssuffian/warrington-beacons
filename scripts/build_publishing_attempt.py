"""Collect the most recent Publish trail data result for the status page."""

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


def attempt_outcome(workflow, report):
    if workflow["status"] != "completed":
        return "inProgress"
    if workflow["conclusion"] == "cancelled":
        return "cancelled"
    problems = report.get("problems", [])
    if any(problem["stage"] == "App update required" for problem in problems):
        return "appUpdateRequired"
    if problems and all(problem["stage"] in VALIDATION_STAGES for problem in problems):
        return "blocked"
    if workflow["conclusion"] != "success" or problems or not report:
        return "failed"
    return "noChanges" if report.get("matchesPublished") else "published"


def latest_attempt(repo, branch):
    """Describe the most recent finished run; the status page polls for newer ones."""
    base = f"repos/{repo}"
    runs = api(f"{base}/actions/workflows/publish-trail-data.yml/runs",
               branch=branch, status="completed", per_page=1)["workflow_runs"]
    if not runs:
        return {}
    workflow = runs[0]
    # Hunts publish in their own job, which must not change the trail outcome.
    jobs = api(f"{base}/actions/runs/{workflow['id']}/jobs")["jobs"]
    conclusion = next((job["conclusion"] for job in jobs if job["name"] == "publish"), workflow["conclusion"])
    workflow = {**workflow, "conclusion": conclusion}
    report = validation_report(repo, workflow["id"])
    return {
        "runId": workflow["id"],
        "runUrl": workflow["html_url"],
        "startedAt": workflow["run_started_at"],
        "checkedAt": report.get("checkedAt"),
        "versions": report.get("versions", []),
        "outcome": attempt_outcome(workflow, report),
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
