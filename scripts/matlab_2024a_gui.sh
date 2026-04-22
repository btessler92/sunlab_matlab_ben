#!/bin/zsh

set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)
MATLAB_BIN="${MATLAB_BIN:-/Applications/MATLAB_R2024a.app/bin/matlab}"

# Use caller-provided temporary locations when present so each run can be isolated.
HOME="${HOME:-/tmp}"
TMPDIR="${TMPDIR:-/tmp}"
MATLAB_PREFDIR="${MATLAB_PREFDIR:-$HOME/.matlab/matlab_pref_local}"
export HOME TMPDIR MATLAB_PREFDIR
mkdir -p "$MATLAB_PREFDIR"

if [[ ! -x "$MATLAB_BIN" ]]; then
  echo "MATLAB R2024a executable not found at: $MATLAB_BIN" >&2
  exit 1
fi

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 \"matlab_command\"" >&2
  echo "Example: $0 \"open_recviewer_016A_2024a\"" >&2
  exit 1
fi

cd "$REPO_ROOT"

USER_CMD="$*"
BOOTSTRAP_CMD="addpath(fullfile(pwd,'repo_matlab')); ${USER_CMD};"

exec "$MATLAB_BIN" -nosplash -r "$BOOTSTRAP_CMD"
