"""Retry a validate attempt when GitHub could not assign its macOS runner."""

import json
import os
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import Request, urlopen


RUNNER_NOT_ACQUIRED = "The job was not acquired by Runner of type hosted even after multiple attempts"
MACOS_CAPACITY_NOTICE = "Due to capacity constraints, jobs targeting macOS arm64 runners may experience longer queue times."
MAX_ATTEMPTS = 3


def pages(request, path, *, key=None, public=False):
    page = 1
    while True:
        response = request("GET", f"{path}?per_page=100&page={page}", public=public)
        items = response[key] if key else response
        yield from items
        if len(items) < 100:
            return
        page += 1


def capacity_confirmed(annotations):
    # A queued manual or concurrency cancellation can also have no runner and no steps.
    markers = {(entry["path"], entry["annotation_level"], entry["message"]) for entry in annotations}
    required = (".github", "failure", RUNNER_NOT_ACQUIRED)
    advisory = (".github", "notice", MACOS_CAPACITY_NOTICE)
    return required in markers and markers <= {required, advisory}


def verify_only_reports_apple_failure(job, jobs):
    # verify is a three-job workflow's aggregate check. Its gate exits nonzero
    # when apple-checks is cancelled, even with a clean repo-checks result.
    repo_passed = any(
        other["name"] == "repo-checks" and other["conclusion"] == "success" for other in jobs
    )
    unsuccessful_steps = [step for step in job["steps"] if step["conclusion"] != "success"]
    return (
        repo_passed
        and len(unsuccessful_steps) == 1
        and unsuccessful_steps[0]["name"] == "Require all validation jobs to succeed"
        and unsuccessful_steps[0]["conclusion"] == "failure"
    )


def rerun_if_eligible(run, repository, request):
    attempt = run["run_attempt"]
    run_path = f"/repos/{repository}/actions/runs/{run['id']}"
    if run["path"] != ".github/workflows/ci.yml":
        return "Skip because the run did not use the expected workflow file."
    if run["status"] != "completed" or run["conclusion"] not in {"failure", "cancelled"}:
        return f"Skip because the run conclusion is {run['conclusion']} (status {run['status']})."
    if attempt >= MAX_ATTEMPTS:
        return f"Skip because attempt {attempt} reached the attempt limit of {MAX_ATTEMPTS}."

    jobs = list(pages(request, f"{run_path}/attempts/{attempt}/jobs", key="jobs"))
    apple_jobs = [job for job in jobs if job["name"] == "apple-checks"]
    if len(apple_jobs) != 1:
        return "Skip because there is no apple-checks job with a unique match."
    apple = apple_jobs[0]
    if apple["status"] != "completed" or apple["conclusion"] != "cancelled":
        return f"Skip because apple-checks concluded {apple['conclusion']} (status {apple['status']})."
    if not any(label.startswith(("macos-", "xcode-")) for label in apple["labels"]):
        return "Skip because apple-checks has no macOS runner label."
    if apple["runner_id"] or apple["runner_name"]:
        return "Skip because apple-checks had a runner assigned."
    if apple["steps"] != []:
        return "Skip because apple-checks does not have an empty steps list."

    for job in jobs:
        if job is apple:
            continue
        if job["status"] == "completed" and job["conclusion"] in {"success", "skipped", "neutral"}:
            continue
        if (
            job["name"] == "verify"
            and job["status"] == "completed"
            and job["conclusion"] == "failure"
            and verify_only_reports_apple_failure(job, jobs)
        ):
            continue
        return f"Skip because job {job['name']!r} concluded {job['conclusion']} (status {job['status']})."

    # Use the check-run ID supplied by the jobs API, with the repository path fixed locally.
    check_id = urlsplit(apple["check_run_url"]).path.rsplit("/", 1)[-1]
    if not check_id.isascii() or not check_id.isdecimal():
        return "Skip because apple-checks has no valid check-run ID."
    annotations_path = f"/repos/{repository}/check-runs/{check_id}/annotations"
    if not capacity_confirmed(pages(request, annotations_path, public=True)):
        return "Skip because the apple-checks annotations do not confirm a hosted runner capacity cancellation."

    current = request("GET", run_path)
    if (
        current["run_attempt"] != attempt
        or current["status"] != "completed"
        or current["conclusion"] != run["conclusion"]
    ):
        return "Skip because this is no longer the latest completed attempt."

    print("GitHub confirmed an apple-checks capacity cancellation. Requesting a failed-jobs rerun.", flush=True)
    request("POST", f"{run_path}/rerun-failed-jobs")
    return f"GitHub accepted the failed-jobs rerun for attempt {attempt + 1} (hosted runner capacity)."


def github_request(method, path, *, public=False):
    headers = {
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    # The annotations are public, so the write token needs no Checks permission.
    if not public:
        headers["Authorization"] = f"Bearer {os.environ['GITHUB_TOKEN']}"
    request = Request(f"{os.environ['GITHUB_API_URL']}{path}", headers=headers, method=method)
    with urlopen(request, timeout=30) as response:
        if method == "POST":
            if response.status != 201:
                raise RuntimeError(f"Expected HTTP 201 for the rerun, received HTTP {response.status}")
            return None
        return json.load(response)


def main():
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    run = event["workflow_run"]
    print(f"Evaluating validate run {run['id']}, attempt {run['run_attempt']}.", flush=True)
    print(rerun_if_eligible(run, os.environ["GITHUB_REPOSITORY"], github_request))


if __name__ == "__main__":
    main()
