#!/usr/bin/env python3
"""Configure and inspect the 09_tailscale_vpn_tunnel container.

Run this helper with the service-local virtual environment only:

    cd 00_api_services_containers/09_tailscale_vpn_tunnel
    python3 -m venv .venv
    .venv/bin/python configure.py --help

The script uses only the Python standard library and talks to Docker Compose.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SERVICE = "09_tailscale_vpn_tunnel"
SOCKET = "/var/run/tailscale/tailscaled.sock"


def compose_command() -> list[str]:
    if shutil.which("docker") is None:
        raise SystemExit("docker is not installed or not in PATH.")
    docker = ["docker"]
    if subprocess.run(
        ["docker", "info"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    ).returncode != 0:
        docker = ["sudo", "docker"]
    return docker + ["compose"]


def run_compose(args: list[str], *, capture: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(
        compose_command() + args,
        cwd=ROOT,
        text=True,
        capture_output=capture,
        check=False,
    )


def exec_tailscale(args: list[str]) -> subprocess.CompletedProcess:
    return run_compose(
        ["exec", "-T", SERVICE, "tailscale", f"--socket={SOCKET}", *args]
    )


def status_json() -> dict:
    result = exec_tailscale(["status", "--json"])
    if result.returncode != 0:
        message = (result.stderr or result.stdout or "").strip()
        raise SystemExit(
            f"Could not read Tailscale status from {SERVICE}.\n"
            f"{message}\nStart the service with: .venv/bin/python configure.py up"
        )
    try:
        data = json.loads(result.stdout or "{}")
    except json.JSONDecodeError:
        data = {}
    return data if isinstance(data, dict) else {}


def command_up(_: argparse.Namespace) -> int:
    result = run_compose(["up", "-d", "--build", SERVICE], capture=False)
    return result.returncode


def command_status(_: argparse.Namespace) -> int:
    result = exec_tailscale(["status"])
    if result.stdout:
        print(result.stdout, end="")
    if result.stderr:
        print(result.stderr, end="", file=sys.stderr)
    return result.returncode


def command_auth_url(_: argparse.Namespace) -> int:
    data = status_json()
    backend = data.get("BackendState", "")
    auth_url = data.get("AuthURL", "")
    if auth_url:
        print(auth_url)
        return 0
    print(f"BackendState: {backend or 'unknown'}")
    if backend == "Running":
        print("This node is already authenticated.")
        return 0
    print("No login URL is available yet. Check: docker compose logs -f " + SERVICE)
    return 1


def command_serve_status(_: argparse.Namespace) -> int:
    result = exec_tailscale(["serve", "status"])
    if result.stdout:
        print(result.stdout, end="")
    if result.stderr:
        print(result.stderr, end="", file=sys.stderr)
    return result.returncode


def command_url(_: argparse.Namespace) -> int:
    data = status_json()
    self_node = data.get("Self") or {}
    dns_name = str(self_node.get("DNSName") or "").rstrip(".")
    if not dns_name:
        print(
            "Tailscale DNS name is not available yet. Authenticate the node and "
            "enable MagicDNS/HTTPS in the Tailscale admin console.",
            file=sys.stderr,
        )
        return 1
    use_https = os.getenv("TAILSCALE_SERVE_HTTPS", "true").lower() != "false"
    port = os.getenv("TAILSCALE_SERVE_PORT", "443")
    scheme = "https" if use_https else "http"
    suffix = "" if (use_https and port == "443") or (not use_https and port == "80") else f":{port}"
    print(f"{scheme}://{dns_name}{suffix}/")
    return 0


def command_logs(args: argparse.Namespace) -> int:
    command = compose_command() + ["logs", "--tail", str(args.tail), SERVICE]
    if args.follow:
        command.insert(-1, "-f")
    return subprocess.run(command, cwd=ROOT, check=False).returncode


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Configure the 09_tailscale_vpn_tunnel Tailscale tunnel."
    )
    sub = parser.add_subparsers(dest="command", required=True)

    up = sub.add_parser("up", help="Build/start the tailscale container via docker compose.")
    up.set_defaults(func=command_up)

    status = sub.add_parser("status", help="Show the tailnet node status.")
    status.set_defaults(func=command_status)

    auth = sub.add_parser("auth-url", help="Print the interactive Tailscale login URL.")
    auth.set_defaults(func=command_auth_url)

    serve = sub.add_parser("serve-status", help="Show tailscale serve proxy status.")
    serve.set_defaults(func=command_serve_status)

    url = sub.add_parser("url", help="Print the tailnet-only admin console URL.")
    url.set_defaults(func=command_url)

    logs = sub.add_parser("logs", help="Show the tunnel container logs.")
    logs.add_argument("--follow", "-f", action="store_true", help="Follow logs.")
    logs.add_argument("--tail", type=int, default=100, help="Number of lines.")
    logs.set_defaults(func=command_logs)
    return parser


def main() -> int:
    args = build_parser().parse_args()
    return int(args.func(args) or 0)


if __name__ == "__main__":
    raise SystemExit(main())
