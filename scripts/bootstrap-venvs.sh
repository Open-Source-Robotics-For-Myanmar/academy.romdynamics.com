#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
python_bin="${PYTHON_BIN:-python3.12}"
command -v "$python_bin" >/dev/null 2>&1 || {
  echo 'Python 3.12 is required. Install it or use Docker Compose.' >&2
  exit 1
}
"$python_bin" -c 'import sys; assert sys.version_info[:2] == (3, 12), "Use Python 3.12 to match the containers"'
for service in services/*; do
  "$python_bin" -m venv "$service/.venv"
  "$service/.venv/bin/python" -m pip install -r "$service/requirements.txt"
done
