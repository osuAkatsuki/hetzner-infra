#!/usr/bin/env python3
"""Installs config/docker/daemon.json and makes the running Docker use it.

Settings that Docker reloads are reloaded. Docker restarts only if another one changed, and only with live-restore on:
then containers keep running, and their published ports stop answering for about a second. Without live-restore a
restart would stop every container, so it fails instead.
"""

import json
import subprocess
import sys
import time
from pathlib import Path

REPO_FILE = Path("config/docker/daemon.json")
INSTALLED_FILE = Path("/etc/docker/daemon.json")

# https://docs.docker.com/reference/cli/dockerd/#configuration-reload-behavior
RELOADABLE = {
    "authorization-plugins",
    "debug",
    "default-runtime",
    "insecure-registries",
    "labels",
    "live-restore",
    "max-concurrent-downloads",
    "max-concurrent-uploads",
    "max-download-attempts",
    "registry-mirrors",
    "runtimes",
    "shutdown-timeout",
}


def run(*command: str) -> str:
    return subprocess.run(command, capture_output=True, text=True, check=True).stdout.strip()


def changed_settings(before: dict[str, object], after: dict[str, object]) -> set[str]:
    return {name for name in before.keys() | after.keys() if before.get(name) != after.get(name)}


def running_containers() -> list[str]:
    return sorted(run("docker", "ps", "--quiet", "--no-trunc").split())


def wait_for_docker() -> None:
    for _ in range(60):
        if subprocess.run(["docker", "info"], capture_output=True, check=False).returncode == 0:
            return
        time.sleep(1)
    raise RuntimeError("Docker didn't come back within a minute")


def main() -> int:
    wanted_text = REPO_FILE.read_text()
    installed_text = INSTALLED_FILE.read_text() if INSTALLED_FILE.exists() else "{}"
    if json.loads(wanted_text) == json.loads(installed_text):
        return 0

    run("dockerd", "--validate", "--config-file", str(REPO_FILE))
    wanted = json.loads(wanted_text)
    changed = changed_settings(json.loads(installed_text), wanted)
    needs_restart = changed - RELOADABLE
    if needs_restart and wanted.get("live-restore") is not True:
        names = ", ".join(sorted(needs_restart))
        print(f"{names} need a restart, which without live-restore would stop every container")
        return 1

    INSTALLED_FILE.parent.mkdir(parents=True, exist_ok=True)
    INSTALLED_FILE.write_text(wanted_text)
    run("systemctl", "reload", "docker")
    print(f"Docker reloaded its settings: {', '.join(sorted(changed & RELOADABLE)) or 'none of them reloadable'}")
    if not needs_restart:
        return 0
    if run("docker", "info", "--format", "{{.LiveRestoreEnabled}}") != "true":
        raise RuntimeError("Docker reloaded its settings, but live-restore isn't on, so it won't restart")

    containers = running_containers()
    run("systemctl", "restart", "docker")
    wait_for_docker()
    if running_containers() != containers:
        print("Some containers stopped while Docker restarted")
        return 1
    print(f"Docker restarted for {', '.join(sorted(needs_restart))}; all {len(containers)} containers kept running")
    return 0


if __name__ == "__main__":
    sys.exit(main())
