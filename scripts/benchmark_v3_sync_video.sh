#!/bin/zsh

set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd)

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <video.mp4> [--sample-frames ...] [--meta ...] [--plot ...] [--json ...] [--csv ...]" >&2
  echo "Example: $0 /path/to/peak_01_...mp4 --sample-frames 10 --json /tmp/v3_sync_bench.json" >&2
  echo "If you have v3 metadata, pass --meta /path/to/video.mp4_sync_meta.json." >&2
  echo "Use --progress to print per-frame decode/detect progress in-terminal." >&2
  exit 1
fi

export MPLCONFIGDIR="${TMPDIR:-/tmp}/v3_sync_matplotlib"
mkdir -p "$MPLCONFIGDIR"
export MPLBACKEND="Agg"

exec python3 "$SCRIPT_DIR/v3_sync_video_benchmark.py" "$@"
