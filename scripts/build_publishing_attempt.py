"""Read the last full scheduled publishing check from GitHub Actions."""

import argparse
import json
from pathlib import Path
from subprocess import check_output, run
from tempfile import TemporaryDirectory


CHECK_STEP = "Check the live Sheet and report all failures"
REPORT_ARTIFACT = "trail-data-check"
VALIDATION_STAGES = {"Sheet/KML", "JSON schema/relationships"}


def api(endpoint, **fields):
    args = ["gh", "api", "--method", "GET", endpoint]
    for key, value in fields.items():
        args.extend(["-f", f"{key}={value}"])
    return json.loads(check_output(args, text=True, timeout=20))


def report_for(repo, run_id):
    with TemporaryDirectory() as directory:
        result = run(
            ["gh", "run", "download", str(run_id), "--repo", repo, "--name", REPORT_ARTIFACT,
             "--dir", directory],
            capture_output=True, text=True, timeout=30,
        )
        report = Path(directory) / "report.json"
        if result.returncode == 0 and report.is_file():
            return json.loads(report.read_text(encoding="utf-8"))
    return {}


def attempt_outcome(report, validate_job, release_job, published, workflow_complete):
    problems = report.get("problems", [])
    if problems and all(problem["stage"] in VALIDATION_STAGES for problem in problems):
        return "blocked"
    if problems or validate_job["conclusion"] == "failure":
        return "failed"
    if not workflow_complete and (not release_job or release_job["status"] != "completed"):
        return "inProgress"
    if not release_job:
        return "passed" if report.get("status") == "PASSED" else "failed"
    if release_job["conclusion"] == "success":
        return "published" if published else "noChanges"
    return "failed"


def last_attempt(repo, branch):
    base = f"repos/{repo}"
    runs = api(f"{base}/actions/workflows/check-trail-data.yml/runs",
               event="schedule", branch=branch, per_page=12)["workflow_runs"]
    for workflow in runs:
        run_id = workflow["id"]
        jobs = api(f"{base}/actions/runs/{run_id}/attempts/{workflow['run_attempt']}/jobs")["jobs"]
        validate_job = next((job for job in jobs if job["name"] == "validate"), None)
        if not validate_job or workflow["conclusion"] == "cancelled":
            continue
        check = next((step for step in validate_job["steps"] if step["name"] == CHECK_STEP), None)
        # A skipped check means the Sheet matched the last deployed snapshot.
        if (not check or check["status"] == "queued" or check["conclusion"] == "skipped") and validate_job["conclusion"] != "failure":
            continue
        report = report_for(repo, run_id)
        release_job = next((job for job in jobs if job["name"] in ("release", "release / prepare")
                            and job["conclusion"] != "skipped"), None)
        published = False
        if release_job and release_job["conclusion"] == "success":
            owner = repo.split("/", maxsplit=1)[0]
            for version in report.get("versions", ["v4"]):
                head = f"{owner}:data-release-{version}-{run_id}-{workflow['run_attempt']}"
                pulls = api(f"{base}/pulls", state="closed", head=head, per_page=1)
                if any(pull["merged_at"] for pull in pulls):
                    published = True
                    break
        return {
            "runUrl": workflow["html_url"],
            "startedAt": workflow["run_started_at"],
            "checkedAt": report.get("checkedAt"),
            "outcome": attempt_outcome(report, validate_job, release_job, published, workflow["status"] == "completed"),
            "problems": [{key: item.get(key, "") for key in ("record", "issue", "source")}
                         for item in report.get("problems", [])],
        }
    return {}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo")
    parser.add_argument("branch")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text("{}\n", encoding="utf-8")
    args.output.write_text(json.dumps(last_attempt(args.repo, args.branch)) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
