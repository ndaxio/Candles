"""Select and authenticate a previous NDAX pilot release before downloading it."""
import json
import os
import re
import subprocess
import sys

REPO = "ndaxio/Candles"
WORKFLOW = ".github/workflows/ndax-web-pilot.yml"
BRANCHES = {"main", "ndax/web-pilot"}


def api(path):
    return subprocess.check_output(["gh", "api", f"repos/{REPO}/{path}"], text=True)


def validate(run, workflow_id):
    if not (
        run["repository"]["full_name"] == REPO
        and run["head_repository"]["full_name"] == REPO
        and run["workflow_id"] == workflow_id
        and run["path"] == WORKFLOW
        and run["head_branch"] in BRANCHES
        and run["event"] in {"push", "workflow_dispatch"}
        and run["status"] == "completed"
        and run["conclusion"] == "success"
        and re.fullmatch(r"[0-9a-f]{40}", run["head_sha"])
    ):
        raise ValueError("Previous run must be a successful NDAX pilot release on a trusted branch")


def select(requested):
    workflow_id = json.loads(api("actions/workflows/ndax-web-pilot.yml"))["id"]
    if requested:
        if not re.fullmatch(r"[1-9][0-9]*", requested):
            raise ValueError("Invalid previous run ID")
        runs = [json.loads(api(f"actions/runs/{requested}"))]
    else:
        query = f"actions/workflows/{workflow_id}/runs?status=success&per_page=50"
        runs = json.loads(api(query))["workflow_runs"]

    for run in runs:
        if not requested and (run["head_branch"] not in BRANCHES or run["event"] not in {"push", "workflow_dispatch"}):
            continue
        validate(run, workflow_id)
        sha = run["head_sha"]
        if sha == os.environ["GITHUB_SHA"] or subprocess.run(
            ["git", "merge-base", "--is-ancestor", sha, os.environ["GITHUB_SHA"]], check=False
        ).returncode:
            if requested:
                raise ValueError("Previous revision must be a distinct ancestor of this build")
            continue
        run_id = run["id"]
        artifacts = json.loads(api(f"actions/runs/{run_id}/artifacts?per_page=100"))["artifacts"]
        bundles = [a for a in artifacts if a["name"] == "ndax-web-pilot" and not a["expired"]]
        if not bundles and not requested:
            continue
        if len(bundles) != 1:
            raise ValueError("Expected exactly one available published pilot bundle")
        jobs = json.loads(api(f"actions/runs/{run_id}/jobs?per_page=100"))["jobs"]
        build, = [j for j in jobs if j["name"] == "build" and j["conclusion"] == "success"]
        # Build logs can contain ANSI colors. Capture them privately; emit only the parsed digest.
        logs = subprocess.check_output(
            ["gh", "api", "--allow-escape-sequences", f"repos/{REPO}/actions/jobs/{build['id']}/logs"],
            text=True,
        )
        # Read the final manifest checksum printed by build.sh in the independent build job.
        digest, = re.findall(r"(?m)^\S+Z ([0-9a-f]{64})  /home/runner/work/_temp/release/SHA256SUMS\r?$", logs)
        return {"run": run_id, "artifact": bundles[0]["id"], "revision": sha, "digest": digest}
    return {}


if __name__ == "__main__":
    selected = select(sys.argv[1])
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as outputs:
        for key, value in selected.items():
            print(f"{key}={value}", file=outputs)
    print(f"Previous release: {selected}" if selected else "No retained ancestor release; building baseline from source.")
