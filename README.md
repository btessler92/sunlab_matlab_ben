# sunlab_matlab_ben

`sunlab_matlab_ben` is a GitHub-ready wrapper repository for a local research workspace built around EEG / seizure analysis data and a MATLAB toolkit currently stored under `Matlab/GitHub/sunlab_matlab`.

This is a local development workspace, not a pristine upstream snapshot. The MATLAB code began as a local copy of the original GitHub project, only a limited subset of data folders was downloaded for testing, and some Excel/path setup had already been edited locally before the macOS work in this repo.

This root folder is being prepared as a clean GitHub-friendly project wrapper for:

- macOS setup and usability work
- performance investigation and load-time improvements
- feature planning and UI revamps
- safer long-term version control of code and docs

## Repository Intent

This root repository is intended to track:

- project documentation
- repo setup files
- lightweight scripts and helpers
- selected source code work

This root repository is not intended to track by default:

- raw recording data
- large generated artifacts
- temporary Excel copies
- machine-local logs and caches

## Current Folder Layout

```text
AnimalData/
  ExperimentDB/                  Excel databases and copies
  Matlab/
    GitHub/
      sunlab_matlab/             Nested MATLAB code repository
  RUData/                        Raw recording data
  PROJECT_PLANS.md               Working roadmap
```

## Important Note About Git

`Matlab/GitHub/sunlab_matlab` is already its own Git repository.

That means we still need to choose one of these strategies before the final GitHub upload:

1. Keep it as a nested repo reference.
2. Remove the nested `.git` and absorb its files into this root repo.
3. Preserve its history separately and use this root repo as a wrapper project.

For now, this root setup is designed to make that decision explicit instead of letting it happen by accident.

## Recommended Publishing Scope

Recommended first pass for GitHub:

- include docs and repo metadata at the root
- include new cross-platform setup work
- include performance notes and profiling helpers
- include only the code we intentionally decide to own here
- exclude `RUData/` and most database binaries by default

## Near-Term Goals

- make the workflow usable on macOS
- identify slow load paths and measure them
- improve startup and record-loading responsiveness
- plan feature additions and possible UI / architecture revamps
- create a repo structure that is practical to maintain

## Working Docs

- [PROJECT_PLANS.md](./PROJECT_PLANS.md)
- [GITHUB_UPLOAD_CHECKLIST.md](./GITHUB_UPLOAD_CHECKLIST.md)
- [WORKSPACE_CONTEXT.md](./WORKSPACE_CONTEXT.md)
- [TDT_RECORDING_NAVIGATION_NOTES.md](./TDT_RECORDING_NAVIGATION_NOTES.md)
- [RECVIEWER_SPECTROGRAM_SCALING_NOTES.md](./RECVIEWER_SPECTROGRAM_SCALING_NOTES.md)
- [RECVIEWER_SPECTRO_BACKEND_PLAN.md](./RECVIEWER_SPECTRO_BACKEND_PLAN.md)

## Recommended Next Steps

1. Decide how to handle the nested `sunlab_matlab` Git history.
2. Initialize a root Git repo.
3. Review `.gitignore` and confirm what should stay out of version control.
4. Run the `RecViewer` spectrogram backend lab and compare current versus STFT-based paths.
5. Add macOS setup notes and performance instrumentation.
6. Make the first intentional commit before creating the GitHub repo.

## v4 Sync Video Helpers

For the new `v4` sync-video path, we copied the validated timing/geometry work into separately named entry points so the older `v3` flow stays available:

- `repo_matlab/export_peak_sync_test_v4_2024a.m` is the v4 exporter. It keeps the existing Cam1/Cam2 frame-map selection and AVI decode path from v3, but moves the deterministic timing, center-based red-bar placement, and explicit geometry metadata into the new `sync_test_v4` outputs.
- `scripts/v4_sync_video_troubleshoot.sh` is the isolated wrapper for full runs or preview runs. Its defaults are now `--short-window "+120/-120"` and `--long-window "+1800/-1800"`.
- `scripts/v4_sync_video_benchmark.py` and `scripts/benchmark_v4_sync_video.sh` validate the exported bar centers against metadata using the v4 sidecar schema.
- `scripts/audit_v4_sync_geometry.py` traces the same geometry from static MATLAB PNG pixels to final MP4 pixels, including the `-120`, `0`, `+120`, and `+/-1800` landmarks.
- `repo_matlab/compare_v4_camera_selection_oracle_2024a.m` is the regression helper for confirming that v4 still matches the original exact nearest-frame camera-selection oracle.
- v4 metadata keeps the explicit bar-center geometry, per-frame camera target/selection timing, `output_fps`, and `bar_thickness_px` so preview, metadata, and final FFmpeg overlay math stay aligned.

Example full v4 run with the new defaults:
```
./scripts/v4_sync_video_troubleshoot.sh \
  --no-benchmark \
  --no-temp-home \
  --no-kill-services
```

Example preview + validation run:
```
./scripts/v4_sync_video_troubleshoot.sh \
  --max-output-frames 10 \
  --bench-sample 10 \
  --keep-temp
```

## v3 Sync Video Helpers

For the v3 sync-video export flow, we added post-run checking tooling:

- `scripts/v3_sync_video_benchmark.py` probes rendered MP4s, measures sample decode speed, and detects red cursor bars.
- `scripts/benchmark_v3_sync_video.sh` is a tiny launcher that sets a writable Matplotlib cache directory and runs the benchmark helper.
- `export_peak_sync_test_v3_2024a.m` writes a `<video>.mp4_sync_meta.json` sidecar containing the bar track model and timing metadata, so the validator can compare detections against ground-truth geometry.
- `export_peak_sync_test_v3_2024a.m` now also persists camera ground-truth artifacts beside each AVI: `..._Cam1.sub`, `..._Cam2.sub`, `..._Cam1_frame_map.csv`, and `..._Cam2_frame_map.csv`.
- The benchmark launcher hard-sets `MPLBACKEND=Agg` and uses a writable `MPLCONFIGDIR` to avoid `_macosx` backend AppKit crashes in non-interactive shells.
- `scripts/v3_sync_video_troubleshoot.sh` wraps an isolated MATLAB run (`HOME`, `TMPDIR`, `MATLAB_PREFDIR`) plus optional immediate benchmark validation for fast investigation of bad runs.
- `repo_matlab/compare_v3_camera_selection_oracle_2024a.m` is the regression helper for checking that `v3` camera selection matches the original exact camera logic on the exact EEG target times actually rendered.

Example:
```
./scripts/benchmark_v3_sync_video.sh \
  "/Users/benjamin/Downloads/AnimalData/QC_Figures/.../peak_01_..._sync_test_v3p.mp4" \
  --sample-frames 10 \
  --meta "/Users/..../peak_01_..._sync_test_v3.mp4_sync_meta.json" \
  --preview-output /tmp/v3_preview.jpg \
  --plot /tmp/v3_cursor_plot.png \
  --json /tmp/v3_bench_report.json \
  --progress
```

Troubleshoot quickly from the command line:
```
./scripts/v3_sync_video_troubleshoot.sh \
  --short-window "+4/-1" \
  --long-window "+20/-10" \
  --max-output-frames 10 \
  --bench-sample 10
```

### v3 run errors and mitigations (full-run path)

Use this when a v3 run fails and we need fast triage with reproducible steps.

#### Baseline full run (known-good baseline today)

```
./scripts/v3_sync_video_troubleshoot.sh \
  --short-window "+120/-120" \
  --long-window "+1800/-1800" \
  --no-benchmark \
  --no-temp-home \
  --no-kill-services
```

Why this works:
- `--no-temp-home` keeps MATLAB in your normal profile.
- `--no-kill-services` avoids killing services mid-startup.
- `--no-benchmark` isolates render/runtime from Python side validation.

Alternative direct MATLAB path (same function call, no wrapper):
```
HOME=/tmp TMPDIR=/tmp MATLAB_PREFDIR=/tmp/matlab_pref_local \
/Applications/MATLAB_R2024a.app/bin/matlab -batch \
"addpath(fullfile(pwd,'repo_matlab')); export_peak_sync_test_v3_2024a('<BLOCK_ID>','A',1,1,'+120/-120','+1800/-1800');"
```

#### Error map and what to do

- **Error**: `Unable to communicate with required MathWorks services (error 5001 or 5201)`
  - **Likely cause**: MATLAB service bootstrap failed before `export_peak_sync_test_v3_2024a` started.
  - **Fix now**:
    1) close MATLAB windows
    2) `pkill -f "MATLAB_maca64|MathWorksServiceHost"` (optional hard-reset)
    3) rerun the baseline command above
  - **For immediate triage** use `--keep-temp` and open:
    - `.../out/matlab_stderr.log`

- **Error**: `MathWorksServiceHost` crash / SIGABRT in `MathWorksServiceHost` logs
  - **Likely cause**: sandboxed or transient service-state instability.
  - **Fix now**:
    - run with normal profile: `--no-temp-home`
    - avoid repeated auto-retries without pause
    - run once more from GUI to rehydrate services, then switch back to full run

- **Error**: wrapper exits non-zero but MP4 is already created
  - **Likely cause**: MATLAB shutdown/reporting error path after successful ffmpeg write.
  - **Fix check**:
    1) open `.../out/matlab_stdout.log`
    2) confirm both lines exist:
       - `rendered: <path>`
       - `metadata: <path>.mp4_sync_meta.json`
    3) if both are present, inspect the metadata + optionally run:
       `./scripts/benchmark_v3_sync_video.sh <rendered.mp4> --meta <rendered.mp4>_sync_meta.json`

- **Error**: exit 137 / abrupt termination
  - **Likely cause**: environment-level kill (OOM or external limit).
  - **Fix now**:
    - reduce load with short-window preview first:
      `./scripts/v3_sync_video_troubleshoot.sh --short-window "+120/-120" --long-window "+1800/-1800" --max-output-frames 10 --keep-temp`
    - then rerun full command once stable

- **Error**: subtitle text missing in output
  - **Likely cause**: ffmpeg build without subtitle filter.
  - **Fix now**:
    - script auto-falls back to no-subtitle compose
    - still produces red bars, plots, and full timing

- **Error**: perceived bar misalignment in preview runs
  - **Likely cause**: stale preview metadata mapping in earlier versions.
  - **Fix now**:
    - always use the current preview flow; it samples `t_rel` over the requested clip instead of synthetic equal-spacing timestamps.

#### Recommended quick-check run (for geometry/benchmark verification)

```
./scripts/v3_sync_video_troubleshoot.sh \
  --short-window "+120/-120" \
  --long-window "+1800/-1800" \
  --max-output-frames 10 \
  --bench-sample 10 \
  --keep-temp
```

### Notes we now rely on in this repo

- `scripts/benchmark_v3_sync_video.sh` sets `MPLBACKEND=Agg` and writable `MPLCONFIGDIR` before calling Python plotting so `_macosx` AppKit backend crashes are avoided in non-interactive shells.
- `scripts/v3_sync_video_troubleshoot.sh` always prints stdout/stderr paths and leaves temp directories when `--keep-temp` is used, so we can attach logs for repeated failures.
- `export_peak_sync_test_v3_2024a.m` now initializes frame-count for compose before progress math, preventing `expected_frames` undefined errors when metadata probing is enabled.
- v3 now consumes the joined camera frame-map artifact, not inferred AVI timing: `Cam*.data` is preserved as the audited store-provided frame index, `Cam*.onset` provides `tdt_time_sec`, and the persisted `..._Cam*_frame_map.csv` joins them row-by-row with the `.sub` ordinal.
- For final camera decode, v3 now matches the original exact exporter/oracle path that was visually correct in this repo: nearest-frame selection happens against EEG target time using the joined frame map, and the actual AVI decode index follows the selected camera event row order. The original `Cam*.data` value is still written into metadata as `*_store_frame_idx` for audit/debugging.
- If `.sub`, `Cam*.onset`, and `Cam*.data` do not agree in row count, v3 fails before rendering and writes a short `..._frame_map_diagnostic.txt` message next to the broken frame-map path.
- If a selected AVI frame cannot be decoded, v3 fails loudly with the camera, requested AVI frame index, target EEG time, and selected camera time instead of silently substituting a neighbor.
- The v3 sync metadata sidecar now includes `camera_truth_source`, `camera_frame_map_paths`, and full `camera_selection` arrays for `cam1` and `cam2`, including selected event rows, decode frame indices, audited store frame indices, selected frame times, target EEG times, and deltas for every rendered output frame.

## Status

This repo wrapper is in setup mode and is not yet published.

## Intended Remote

The intended GitHub repository path is:

- `github.com/btessler92/sunlab_matlab_ben`
