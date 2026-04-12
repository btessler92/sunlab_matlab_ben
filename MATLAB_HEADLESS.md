# MATLAB Headless Setup

This repo now has a MATLAB R2024a headless and GUI test harness for macOS.

## Confirmed Working Command

The MATLAB R2024a executable on this Mac is:

- `/Applications/MATLAB_R2024a.app/bin/matlab`

A minimal headless run was verified with:

```bash
/Applications/MATLAB_R2024a.app/bin/matlab -batch "disp(version('-release')); disp(pwd);"
```

It returned:

- `2024a`
- `/Users/benjamin/Downloads/AnimalData`

## Repo Launcher

Use the wrapper script:

```bash
./scripts/matlab_2024a_headless.sh "smoke_test_headless_2024a"
```

For the stronger backend smoke test:

```bash
./scripts/matlab_2024a_headless.sh "smoke_test_db_and_local_data_2024a"
```

For the exact TDT Recording Manager sample you called out:

```bash
./scripts/matlab_2024a_headless.sh "smoke_test_tdt_recording_016A_2024a"
```

To open the DB-bound GUI for that recording directly in `RecViewer`:

```bash
./scripts/matlab_2024a_gui.sh "open_recviewer_016A_2024a"
```

To smoke-test the DB-bound `RecViewer` path and auto-close it after a short delay:

```bash
./scripts/matlab_2024a_gui.sh "smoke_test_recviewer_016A_gui_2024a; exit"
```

To smoke-test the full app workflow:

```bash
./scripts/matlab_2024a_gui.sh "smoke_test_mousedb_tdt_recording_016A_gui_2024a; exit"
```

The wrapper:

- launches MATLAB R2024a
- runs from the repo root
- adds this repo's `repo_matlab/` helper folder to the MATLAB path

## Headless MATLAB Helpers

- [scripts/matlab_2024a_headless.sh](/Users/benjamin/Downloads/AnimalData/scripts/matlab_2024a_headless.sh)
- [configure_headless_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/configure_headless_2024a.m)
- [smoke_test_headless_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/smoke_test_headless_2024a.m)
- [smoke_test_db_and_local_data_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/smoke_test_db_and_local_data_2024a.m)
- [smoke_test_tdt_recording_016A_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/smoke_test_tdt_recording_016A_2024a.m)
- [open_recviewer_016A_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/open_recviewer_016A_2024a.m)
- [smoke_test_recviewer_016A_gui_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/smoke_test_recviewer_016A_gui_2024a.m)
- [smoke_test_mousedb_tdt_recording_016A_gui_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/smoke_test_mousedb_tdt_recording_016A_gui_2024a.m)
- [scripts/matlab_2024a_gui.sh](/Users/benjamin/Downloads/AnimalData/scripts/matlab_2024a_gui.sh)

## Current Test Ladder

Run these in order when checking macOS compatibility:

1. `./scripts/matlab_2024a_headless.sh "smoke_test_headless_2024a"`
2. `./scripts/matlab_2024a_headless.sh "smoke_test_db_and_local_data_2024a"`
3. `./scripts/matlab_2024a_headless.sh "smoke_test_tdt_recording_016A_2024a"`
4. `./scripts/matlab_2024a_gui.sh "smoke_test_recviewer_016A_gui_2024a; exit"`
5. `./scripts/matlab_2024a_gui.sh "smoke_test_mousedb_tdt_recording_016A_gui_2024a; exit"`

What these cover:

- MATLAB bootstrap and upstream `sunlab.addpath`
- DB loading and linked mouse DB loading
- Windows-path repair for TDT metadata in the original MAT file
- DB-bound `RecViewer` opening on macOS
- Full `MouseDb -> TDT Recording Manager -> RecViewer` GUI flow for `016A-260313-164827`

## macOS Fixes Now in the MATLAB Code

The nested MATLAB repo now contains the macOS fixes that matter for this workflow:

- `sunlab.addpath` now uses `fullfile(..., 'TDTSDK', 'TDTbin2mat')`
- DB path fields like `TankPath`, `TDTSource`, and `BackupTDTSource` are normalized in code at load time
- `SunLabExcelDb4.loadExperiment` repairs stale Windows `tdtheader.tevPath` values to the local block folder
- `RecViewer` now falls back cleanly when programmatic event-table selection is unsupported on macOS

The old temporary `_maclocal.mat` workaround is no longer part of the main path.

## About MouseDb

`MouseDb` is still a GUI app, so the real parity test for it is the GUI integration smoke test above. The helper script now drives the same sequence you would use manually:

- load `CA1-KA-DosageS_V4.xls`
- scan `RUData/KA_expt_RU`
- expand block `016A019B020C022D-260313-164827`
- select `016A-260313-164827`
- click `Load Recording`
- confirm the next `RecViewer` window appears

## Notes About Codex

Inside Codex, MATLAB app launches may need elevated permissions because MATLAB writes support files under `~/Library/Application Support/MathWorks` during startup. In a normal macOS terminal session, this should not be an issue.
