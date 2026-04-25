#!/bin/zsh

set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)
SCRIPT_NAME=$(basename "$0")

BLOCK_NAME="016A019B020C022D-260324-174051"
PAIR_NAME="A"
CHANNEL_INDEX=1
PEAK_INDEX=1
SHORT_WINDOW="+120/-120"
LONG_WINDOW="+1800/-1800"
MAX_OUTPUT_FRAMES=""
OUTPUT_FPS="10"
BAR_THICKNESS_PX="1"
MATLAB_BIN="${MATLAB_BIN:-/Applications/MATLAB_R2024a.app/bin/matlab}"
MATLAB_COMMAND=""
DO_BENCHMARK=1
BENCH_SAMPLE_FRAMES=10
KILL_SERVICES=1
KEEP_TEMP=0
USE_TEMP_HOME=1
ORIG_MATLAB_PREFDIR="${MATLAB_PREFDIR-}"
ORIG_TMPDIR="${TMPDIR-}"

usage() {
  cat <<EOF
Usage: $SCRIPT_NAME [options]

Runs v4 export in an isolated MATLAB environment for reliable troubleshooting.
The command is logged and can optionally continue to the benchmark validator.

Common options:
  --block-name <name>          Recording block ID (default: $BLOCK_NAME)
  --pair-name <A|B>            Camera pair / channel group (default: $PAIR_NAME)
  --channel-index <N>          EEG channel index (default: $CHANNEL_INDEX)
  --peak-index <N>             Peak index to render (default: $PEAK_INDEX)
  --short-window <spec>        Short/raw window spec, e.g. +4/-1 or +120/-120 (default: $SHORT_WINDOW)
  --long-window <spec>         Long context spec, e.g. +20/-10 or +1800/-1800 (default: $LONG_WINDOW)
  --max-output-frames <N>      Render only first N output frames (for speed)
  --output-fps <N>             Output render FPS (default: $OUTPUT_FPS)
  --bar-thickness-px <N>       Final render bar thickness in pixels (default: $BAR_THICKNESS_PX)
  --matlab-command <cmd>       Run custom repo_matlab command instead of v4 defaults
  --no-benchmark               Skip benchmark validation step
  --bench-sample <N>           Sample frame count for benchmark (default: $BENCH_SAMPLE_FRAMES)
  --keep-temp                  Keep temp run directory for postmortem
  --no-kill-services           Skip killing MATLAB background services before launch
  --matlab-bin <path>          Override MATLAB binary
  --no-temp-home               Keep current HOME (skip temporary HOME isolation)
  --help

Example:
  $0 --max-output-frames 10
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --block-name)
      if (( $# < 2 )); then
        echo "Missing value for --block-name" >&2
        exit 1
      fi
      BLOCK_NAME="$2"
      shift 2
      ;;
    --pair-name)
      if (( $# < 2 )); then
        echo "Missing value for --pair-name" >&2
        exit 1
      fi
      PAIR_NAME="$2"
      shift 2
      ;;
    --channel-index)
      if (( $# < 2 )); then
        echo "Missing value for --channel-index" >&2
        exit 1
      fi
      CHANNEL_INDEX="$2"
      shift 2
      ;;
    --peak-index)
      if (( $# < 2 )); then
        echo "Missing value for --peak-index" >&2
        exit 1
      fi
      PEAK_INDEX="$2"
      shift 2
      ;;
    --short-window)
      if (( $# < 2 )); then
        echo "Missing value for --short-window" >&2
        exit 1
      fi
      SHORT_WINDOW="$2"
      shift 2
      ;;
    --long-window)
      if (( $# < 2 )); then
        echo "Missing value for --long-window" >&2
        exit 1
      fi
      LONG_WINDOW="$2"
      shift 2
      ;;
    --max-output-frames)
      if (( $# < 2 )); then
        echo "Missing value for --max-output-frames" >&2
        exit 1
      fi
      MAX_OUTPUT_FRAMES="$2"
      shift 2
      ;;
    --output-fps)
      if (( $# < 2 )); then
        echo "Missing value for --output-fps" >&2
        exit 1
      fi
      OUTPUT_FPS="$2"
      shift 2
      ;;
    --bar-thickness-px)
      if (( $# < 2 )); then
        echo "Missing value for --bar-thickness-px" >&2
        exit 1
      fi
      BAR_THICKNESS_PX="$2"
      shift 2
      ;;
    --matlab-command)
      if (( $# < 2 )); then
        echo "Missing value for --matlab-command" >&2
        exit 1
      fi
      MATLAB_COMMAND="$2"
      shift 2
      ;;
    --bench-sample)
      if (( $# < 2 )); then
        echo "Missing value for --bench-sample" >&2
        exit 1
      fi
      BENCH_SAMPLE_FRAMES="$2"
      shift 2
      ;;
    --matlab-bin)
      if (( $# < 2 )); then
        echo "Missing value for --matlab-bin" >&2
        exit 1
      fi
      MATLAB_BIN="$2"
      shift 2
      ;;
    --no-temp-home)
      USE_TEMP_HOME=0
      shift
      ;;
    --no-benchmark)
      DO_BENCHMARK=0
      shift
      ;;
    --keep-temp)
      KEEP_TEMP=1
      shift
      ;;
    --no-kill-services)
      KILL_SERVICES=0
      shift
      ;;
    --help)
      usage
      exit 0
      ;;
    *)
      usage
      printf 'Unrecognized argument: %s\n' "$1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "${MATLAB_BIN}" || ! -x "${MATLAB_BIN}" ]]; then
  echo "MATLAB executable not found or not executable: ${MATLAB_BIN}" >&2
  exit 1
fi

if [[ -z "${MATLAB_COMMAND}" ]]; then
  if [[ -n "${MAX_OUTPUT_FRAMES}" ]]; then
    MATLAB_COMMAND="export_peak_sync_test_v4_2024a('${BLOCK_NAME}','${PAIR_NAME}',${CHANNEL_INDEX},${PEAK_INDEX},'${SHORT_WINDOW}','${LONG_WINDOW}',[],${MAX_OUTPUT_FRAMES},${OUTPUT_FPS},${BAR_THICKNESS_PX})"
  else
    MATLAB_COMMAND="export_peak_sync_test_v4_2024a('${BLOCK_NAME}','${PAIR_NAME}',${CHANNEL_INDEX},${PEAK_INDEX},'${SHORT_WINDOW}','${LONG_WINDOW}',[],[],${OUTPUT_FPS},${BAR_THICKNESS_PX})"
  fi
fi

RUN_TMP="$(mktemp -d)"
if (( USE_TEMP_HOME == 1 )); then
  RUN_HOME="$RUN_TMP/home"
else
  RUN_HOME="$HOME"
fi
RUN_TMPDIR="$RUN_TMP/tmp"
RUN_PREF="$RUN_TMP/pref"
RUN_OUT="$RUN_TMP/out"
MATLAB_META_JSON="$RUN_OUT/matlab_sync_result.json"
MATLAB_STDOUT="$RUN_OUT/matlab_stdout.log"
MATLAB_STDERR="$RUN_OUT/matlab_stderr.log"
mkdir -p "$RUN_HOME" "$RUN_TMPDIR" "$RUN_PREF" "$RUN_OUT"

cleanup() {
  if (( KEEP_TEMP == 1 )); then
    echo "debug rundir kept: $RUN_TMP"
  else
    rm -rf "$RUN_TMP"
  fi
}
trap cleanup EXIT

echo "troubleshoot run temp root: $RUN_TMP"
if (( KILL_SERVICES == 1 )); then
  pkill -f "MATLAB_maca64|MathWorksServiceHost" 2>/dev/null || true
fi

if (( USE_TEMP_HOME == 1 )); then
  export MATLAB_PREFDIR="$RUN_PREF"
  mkdir -p "$RUN_PREF"
  RUN_HOME_FOR_MATLAB="$RUN_HOME"
  RUN_TMPDIR_FOR_MATLAB="$RUN_TMPDIR"
  RUN_PREF_FOR_MATLAB="$RUN_PREF"
else
  RUN_HOME_FOR_MATLAB="$HOME"
  RUN_TMPDIR_FOR_MATLAB="${ORIG_TMPDIR:-$RUN_TMPDIR}"
  RUN_PREF_FOR_MATLAB="${ORIG_MATLAB_PREFDIR:-$HOME/.matlab/matlab_pref_local}"
  export MATLAB_PREFDIR="$RUN_PREF_FOR_MATLAB"
fi

echo "launching: ${MATLAB_COMMAND}"
set +e
(
  cd "$REPO_ROOT"
  if (( USE_TEMP_HOME == 1 )); then
    HOME="$RUN_HOME_FOR_MATLAB" \
    TMPDIR="$RUN_TMPDIR_FOR_MATLAB" \
    MATLAB_PREFDIR="$RUN_PREF_FOR_MATLAB" \
    V4_SYNC_TROUBLESHOOT_JSON="$MATLAB_META_JSON" \
    "$SCRIPT_DIR/matlab_2024a_headless.sh" "$MATLAB_COMMAND" \
    > "$MATLAB_STDOUT" \
    2> "$MATLAB_STDERR"
  else
    TMPDIR="$RUN_TMPDIR_FOR_MATLAB" \
    MATLAB_PREFDIR="$RUN_PREF_FOR_MATLAB" \
    V4_SYNC_TROUBLESHOOT_JSON="$MATLAB_META_JSON" \
    "$SCRIPT_DIR/matlab_2024a_headless.sh" "$MATLAB_COMMAND" \
    > "$MATLAB_STDOUT" \
    2> "$MATLAB_STDERR"
  fi
)
MATLAB_EXIT_CODE=$?
set -e

if (( MATLAB_EXIT_CODE != 0 )); then
  echo "MATLAB command failed (exit $MATLAB_EXIT_CODE)."
  echo "matlab stdout: $MATLAB_STDOUT"
  echo "matlab stderr: $MATLAB_STDERR"
  if grep -q "Unable to communicate with required MathWorks services (error 5001)." "$MATLAB_STDERR"; then
    echo "Action: MATLAB service startup is failing before export starts. Try:"
    echo "  1) close all MATLAB apps, kill lingering MATLAB service processes, then retry"
    echo "  2) retry with your normal MATLAB profile (no temp HOME/PREF):"
    echo "     ./scripts/v4_sync_video_troubleshoot.sh --no-temp-home --no-kill-services --no-benchmark --keep-temp"
    echo "  3) if GUI launch works on your machine, run the same export in that shell (outside headless flags) to pre-warm services, then retry."
  fi
  if grep -q "Unable to communicate with required MathWorks services (error 5201)." "$MATLAB_STDERR"; then
    echo "Action: service startup is failing before export starts. Try:"
    echo "  1) ensure MathWorks services are allowed to run (license/network checks)"
    echo "  2) retry with the same command using your current MATLAB user profile (no temp HOME/PREF):"
    echo "     ./scripts/v4_sync_video_troubleshoot.sh --no-temp-home --no-kill-services"
    echo "  3) if this persists, capture logs with --keep-temp and send stderr to support."
  fi
  exit "$MATLAB_EXIT_CODE"
fi

VIDEO_PATH=""
META_PATH=""
if [[ -f "$MATLAB_META_JSON" ]]; then
  PY_PARSE_OUT="$RUN_OUT/matlab_sync_result.txt"
  python3 - "$MATLAB_META_JSON" > "$PY_PARSE_OUT" <<'PY'
import json
import sys
with open(sys.argv[1], "r", encoding="utf-8") as fp:
  payload = json.load(fp)
print(payload.get("video_path", ""))
print(payload.get("meta_json_path", ""))
PY
  VIDEO_PATH="$(sed -n '1p' "$PY_PARSE_OUT")"
  META_PATH="$(sed -n '2p' "$PY_PARSE_OUT")"
  rm -f "$PY_PARSE_OUT"
fi
if [[ -z "$VIDEO_PATH" ]]; then
  VIDEO_PATH="$(awk '/Rendered sync test clip v4:/{getline; sub(/^[[:space:]]*-[[:space:]]*/, "", $0); print $0; exit}' "$MATLAB_STDOUT" "$MATLAB_STDERR")"
fi
if [[ -z "$VIDEO_PATH" ]]; then
  echo "MATLAB run did not return a rendered video path."
  echo "stdout: $MATLAB_STDOUT"
  echo "stderr: $MATLAB_STDERR"
  exit 1
fi

if [[ -z "$META_PATH" ]]; then
  META_PATH="${VIDEO_PATH}_sync_meta.json"
fi

echo "rendered: $VIDEO_PATH"
echo "metadata: $META_PATH"
echo "matlab stdout: $MATLAB_STDOUT"
echo "matlab stderr: $MATLAB_STDERR"

if (( DO_BENCHMARK == 1 )) && [[ -f "$VIDEO_PATH" ]]; then
  B_ARGS="--progress"
  echo "running v4 benchmark validation on: $VIDEO_PATH"
  "$SCRIPT_DIR/benchmark_v4_sync_video.sh" "$VIDEO_PATH" \
    --sample-frames "$BENCH_SAMPLE_FRAMES" \
    --json "$RUN_OUT/bench_report.json" \
    --csv "$RUN_OUT/bench_cursor.csv" \
    --preview-output "$RUN_OUT/bench_preview.png" \
    $B_ARGS \
    --meta "$META_PATH"
  if (( $(wc -l < "$RUN_OUT/bench_report.json") > 0 )); then
    echo "benchmark report: $RUN_OUT/bench_report.json"
  fi
  if [[ -f "$RUN_OUT/bench_cursor.csv" ]]; then
    echo "benchmark csv: $RUN_OUT/bench_cursor.csv"
  fi
  if [[ -f "$RUN_OUT/bench_preview.png" ]]; then
    echo "benchmark preview: $RUN_OUT/bench_preview.png"
  fi
fi
