# TDT Recording Navigation Notes

This note is for future agents working in this workspace who need to inspect TDT recordings quickly without loading large signal payloads by accident.

## Fast Orientation

- Main local recording subset lives under `RUData/KA_expt_RU/`.
- Local Excel DB fixtures live under `ExperimentDB/`.
- MATLAB code lives under `Matlab/GitHub/sunlab_matlab/`.
- The current small validation target is `RUData/KA_expt_RU/016A019B020C022D-260313-164827/`.
- A much larger comparison recording is `RUData/KA_expt_RU/016A019B020C022D-260324-174051/`.

## Folder Shape To Expect

Typical TDT block folders here contain a mix of:

- `.mat`: per-mouse wrapper files with metadata and deferred stream definitions
- `.sev`: per-store per-channel continuous signal files
- `.tsq`: main event/index table
- `.tev`: event payload binary
- `.tdx`: extra index data
- `.Tbk`: block/store notes metadata
- `.tnt`: note file
- `.tin`: Synapse session bundle; this is a zip archive
- `StoresListing.txt`: human-readable store inventory
- `_expcfg.ini`: experiment config when present
- `.avi` and `.sub`: camera video plus timing/subtitle sidecars

Example small block:

- `RUData/KA_expt_RU/016A019B020C022D-260313-164827`

Example large block:

- `RUData/KA_expt_RU/016A019B020C022D-260324-174051`

## Metadata Versus Real Signal Data

Important distinction:

- The `.mat` files are not the full recording.
- They mainly hold `info`, `epocs`, `tdtheader`, `time_ranges`, and stream placeholders.
- Actual continuous signal arrays are usually read later from `.sev` files through the TDT load path.

For the local sample `016A-260313-164827.mat`, the `.mat` contains metadata plus deferred stream entries, and the actual signal arrays are loaded later from `EEGA` and `RawA` `.sev` files.

## Quartet Mapping In This Workspace

In the `016A019B020C022D-260313-164827` block, the four per-mouse `.mat` wrappers map to stream banks like this:

- `016A-260313-164827.mat` -> `EEGA`, `RawA`
- `019B-260313-164827.mat` -> `EEGB`, `RawB`
- `020C-260313-164827.mat` -> `EEGC`, `RawC`
- `022D-260313-164827.mat` -> `EEGD`, `RawD`

So each per-mouse `.mat` is a wrapper around one bank, not the whole quartet.

## What RecViewer Uses

The current RecViewer path loads both `EEG*` and `Raw*`, but the default waveform and spectrogram displays use the filtered `EEG*` branch.

Relevant code entry points:

- `repo_matlab/open_recviewer_016A_2024a.m`
- `repo_matlab/smoke_test_tdt_recording_016A_2024a.m`
- `Matlab/GitHub/sunlab_matlab/+sunlab/+app/RecViewer.m`
- `Matlab/GitHub/sunlab_matlab/+sunlab/+seizurego/@RecPlotter/RecPlotter.m`
- `Matlab/GitHub/sunlab_matlab/+sunlab/+tdt/getstreamdata.m`
- `Matlab/GitHub/sunlab_matlab/+sunlab/+szdb/SunLabExcelDb4.m`

## Signal Chain Summary For The Local Sample

From the Synapse session bundle embedded in the `.tin` file:

- `Map1` is the mapped acquisition branch from `PZAn(1).Amp1`
- `RawA` stores directly from `Map1.Main`
- `EEG_hp3_lp650` is a filter gizmo fed from `Map1.Main`
- `EEGA` stores from `EEG_hp3_lp650.Main`

This means:

- `Raw*` is the pre-filter mapped acquisition branch
- `EEG*` is the filtered branch used by RecViewer by default

Saved Synapse metadata clearly supports:

- LP around `650 Hz`
- notch frequencies at `60`, `180`, `300`, and `420 Hz`

The saved HP value is not perfectly clean in the session metadata, so do not overstate the exact HP cutoff unless you re-check the Synapse experiment directly.

## Small Versus Large Recording Caveat

The local sample block `016A019B020C022D-260313-164827` is small and contains per-mouse `.mat` wrappers.

The larger block `016A019B020C022D-260324-174051` is very different:

- about `46G` total
- `96` `.sev` files
- each `.sev` is large
- no per-mouse `.mat` wrappers are present in that folder

Do not assume every block can be entered through `loadExperiment(matfile_path)`. Large or different blocks may need:

- direct `TDTbin2mat_Spencer(block_folder, ...)` access
- or generation of local wrapper `.mat` files first

## Fast Inspection Recipes

Use shell inspection first when possible.

List TDT-relevant files in a block:

```bash
find RUData/KA_expt_RU/016A019B020C022D-260313-164827 -maxdepth 1 -type f | sort
```

Check per-file sizes:

```bash
find RUData/KA_expt_RU/016A019B020C022D-260313-164827 -maxdepth 1 -type f -exec du -h {} +
```

Read the store inventory without MATLAB:

```bash
sed -n '1,120p' RUData/KA_expt_RU/016A019B020C022D-260313-164827/StoresListing.txt
```

Inspect variables inside a `.mat` without loading full stream data into MATLAB memory:

```bash
./scripts/matlab_2024a_headless.sh "whos('-file','/Users/benjamin/Downloads/AnimalData/RUData/KA_expt_RU/016A019B020C022D-260313-164827/016A-260313-164827.mat')"
```

Load metadata and list deferred streams:

```bash
./scripts/matlab_2024a_headless.sh "configure_headless_2024a; expdat=sunlab.szdb.SunLabExcelDb4.loadExperiment('/Users/benjamin/Downloads/AnimalData/RUData/KA_expt_RU/016A019B020C022D-260313-164827/016A-260313-164827.mat'); disp(fieldnames(expdat.streams)')"
```

Load only selected streams:

```bash
./scripts/matlab_2024a_headless.sh "configure_headless_2024a; expdat=sunlab.szdb.SunLabExcelDb4.loadExperiment('/Users/benjamin/Downloads/AnimalData/RUData/KA_expt_RU/016A019B020C022D-260313-164827/016A-260313-164827.mat'); expdat=sunlab.tdt.getstreamdata(expdat, {'EEGA','RawA'});"
```

## `.tin` Bundle Inspection

The `.tin` files here are zip archives. They are useful for metadata and Synapse experiment structure.

Useful commands:

List members:

```bash
unzip -Z1 RUData/KA_expt_RU/016A019B020C022D-260313-164827/KA_expt_RU_016A019B020C022D-260313-164827.tin
```

Read `Summary.txt` directly:

```bash
unzip -p RUData/KA_expt_RU/016A019B020C022D-260313-164827/KA_expt_RU_016A019B020C022D-260313-164827.tin Summary.txt
```

The embedded `.synexpz` is also a zip archive. When sandbox permissions make extracted files awkward to search, prefer piping directly:

```bash
unzip -p RUData/KA_expt_RU/016A019B020C022D-260313-164827/KA_expt_RU_016A019B020C022D-260313-164827.tin SKA_K12_quartet_SIM.synexpz | strings
```

More targeted search:

```bash
unzip -p /Users/benjamin/Downloads/AnimalData/.inspect_tin/SKA_K12_quartet_SIM.synexpz SKA_K12_quartet_SIM.synexp | strings | rg "EEG_hp3_lp650|RawA|Map1"
```

## Recommended Agent Workflow

For an unfamiliar recording folder:

1. Read `WORKSPACE_CONTEXT.md` and this note first.
2. Check folder size and file inventory before running MATLAB.
3. Read `StoresListing.txt` if present.
4. Prefer metadata-first inspection of `.mat` wrappers.
5. Only call `getstreamdata(...)` for the specific stores you need.
6. Be careful with folders that do not contain per-mouse `.mat` wrappers.
7. Treat `.sev` files as the expensive part and avoid eager full-folder loading.

## Local Known Good Entry Points

- `repo_matlab/smoke_test_tdt_recording_016A_2024a.m`
- `repo_matlab/open_recviewer_016A_2024a.m`
- `repo_matlab/benchmark_backend_load_2024a.m`

These are the best local examples for understanding what the current workflow loads and when.
