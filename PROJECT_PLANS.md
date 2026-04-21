# AnimalData Plans

This file is a working roadmap for turning this folder into a maintainable macOS-friendly project that we can profile, improve, and eventually move into its own Git history.

## Current Shape

- Main data folders:
  - `ExperimentDB/` for Excel databases
  - `RUData/` for raw recording data
  - `Matlab/GitHub/sunlab_matlab/` for the nested MATLAB code repo
- Current codebase appears Windows-first in a few places:
  - hardcoded Windows paths
  - backslash path separators
  - scripts tied to Windows tools like FreeFileSync
- The nested MATLAB repo already has a lot of local changes, so we should treat it carefully before restructuring.

## Main Goals

- Make the project usable on macOS without fragile manual fixes.
- Understand what is slow to load and why.
- Improve load time and responsiveness in a measurable way.
- Decide which new features or UI revamps are worth building.
- Create a clean Git setup we control.

## Track 1: macOS Compatibility Plan

### Objective

Make the project run reliably on macOS for local development and day-to-day use.

### Tasks

- Audit all hardcoded Windows-only paths.
- Replace backslash-based paths with `fullfile(...)` and platform-safe logic.
- Identify MATLAB features or Java UI helpers that behave differently on macOS.
- Check `.mlapp` apps and classic figure/UIs on macOS.
- Replace or isolate Windows-only sync/export scripts.
- Add one bootstrap/setup script for macOS usage.

### Likely Problem Areas

- `+sunlab/addpath.m`
- `+sunlab/local_scripts/`
- any code using `D:\...`, UNC network shares, or direct string path concatenation
- any code assuming case-insensitive file systems

### Deliverables

- `MAC_SETUP.md`
- a small startup script for macOS
- a list of known unsupported Windows-only utilities
- path fixes merged into the codebase

## Track 2: Load-Time and Performance Investigation Plan

### Objective

Figure out what is slow when opening the database, loading recordings, and launching review tools.

### Questions to Answer

- Is startup slow because of Excel reads, MATLAB path setup, raw TDT parsing, or UI rendering?
- Are we loading full data files when we only need metadata?
- Are large streams being pulled into memory too early?
- Are plots or tables rendering more than needed?

### Investigation Steps

- Time startup paths with `tic/toc`.
- Use the MATLAB profiler on:
  - DB load
  - record load
  - seizure viewer load
  - pulsogram load
- Measure:
  - app launch time
  - database read time
  - first plot time
  - memory growth during load
- Compare small vs large recordings.
- Identify repeated work that can be cached or deferred.

### Likely Optimization Targets

- lazy-load only required streams
- cache metadata separately from full signal payloads
- avoid repeated Excel full-sheet reads
- pre-index recordings once instead of rescanning directories repeatedly
- defer heavy plots until the user requests them
- avoid loading derived products if they are not visible yet
- benchmark alternative `RecViewer` spectrogram backends before changing the viewer contract
- prioritize a cheap whole-record overview spectrogram plus a higher-detail zoom spectrogram

### Deliverables

- `PERFORMANCE_NOTES.md`
- a benchmark checklist
- before/after timing table
- prioritized optimization list

## Track 3: Improvement Plan for Faster Loading

### Objective

Turn performance findings into concrete engineering work.

### Candidate Improvements

- Introduce a metadata-first load path.
- Separate "browse recording" from "load all channels".
- Cache parsed recording summaries.
- Add explicit "preview" mode vs "full analysis" mode.
- Save intermediate artifacts in a faster machine-friendly format where helpful.
- Reduce repeated conversions from raw files.
- Break monolithic constructors into staged loading steps.
- replace the current per-channel full-length spectrogram loop with a vectorized or overview-oriented backend
- test `stft(...)` and exploratory GPU-backed overview paths before attempting a larger viewer clone

### Success Criteria

- app startup feels immediate or near-immediate
- first useful screen appears quickly
- heavy analysis can continue after the UI is already open
- large recordings no longer block the whole app unnecessarily

## Track 4: Feature and Revamp Plan

### Objective

Decide whether to polish the current workflow or redesign parts of it.

### Near-Term Feature Ideas

- cross-platform startup launcher
- recent recordings list
- searchable recording index
- lightweight preview mode
- visible loading progress and cancellation
- cached session resume
- clearer error messages for missing data and path issues
- raw EEG QC dashboard that separates pair-level review from block-level stability review
- left/right asymmetry summaries so paired electrodes are not treated only as unrelated channels
- explicit clipping, flatline, drift, and common-mode artifact checks for raw EEG
- compact spectrogram thumbnails tied to the QC dashboard for fast event-context review

### Bigger Revamp Ideas

- split the project into clearer layers:
  - data access
  - metadata/database logic
  - analysis
  - UI/apps
- create a unified app shell instead of many scattered entry points
- move configuration into one project settings file
- add a plugin-style analysis pipeline for different protocols
- support headless batch processing separate from the UI

### Nice-to-Have Ideas

- compare two recordings or seizures side by side
- export summaries for reporting
- improved annotation workflows
- automatic data health checks
- dataset browser for `RUData/`

## Track 5: Make It Your Own Git Project

### Objective

Create a Git structure that you own and can evolve safely.

### Recommendation

Do not blindly Git-track the entire folder as-is.

This workspace mixes:

- source code
- Excel database files
- raw binary experiment data
- generated artifacts
- a nested Git repository

That makes version control noisy and heavy unless we separate concerns first.

### Preferred Options

#### Option A: One main repo plus ignored data

Use Git for code, docs, scripts, and small configs.

Ignore:

- raw recording data
- generated outputs
- large local caches
- temporary Excel copies

Good if you want a practical local development repo quickly.

#### Option B: Split repo strategy

- Repo 1: app/code/tooling
- Repo 2 or external storage: raw data and sensitive files
- optional Git LFS for selected binaries only

Good if you want a cleaner long-term project.

### Migration Tasks

- decide whether to keep the nested `sunlab_matlab` history or start fresh
- define `.gitignore`
- separate source from raw data where possible
- document what belongs in Git vs outside Git
- create a root README and setup docs
- add a changelog / roadmap / issue list

### My Suggested Approach

1. Keep the existing folder for now.
2. Stabilize macOS support first.
3. Create a new root Git repo you own for docs, scripts, wrappers, and selected code.
4. Decide later whether to vendor or absorb `sunlab_matlab`.
5. Keep raw data outside normal Git tracking unless there is a very deliberate storage plan.

## Suggested Order of Work

### Phase 1

- document structure
- make macOS bootstrap work
- identify Windows-only blockers
- create `.gitignore` strategy

### Phase 2

- baseline performance measurements
- profile the slowest user flows
- pick 3 to 5 high-value speedups

### Phase 3

- implement performance fixes
- improve startup and loading UX
- harden cross-platform behavior

### Phase 4

- choose feature roadmap
- decide whether to revamp UI architecture
- formalize your own repo layout

## Immediate Next Steps

- Create a root `README.md` that explains the folder structure and how to start on macOS.
- Audit Windows-specific paths in the MATLAB code.
- Write a `.gitignore` for a root repo.
- Add basic timing instrumentation around startup and record loading.
- benchmark `RecViewer` spectrogram backend variants on the local 016A fixture.
- document the current raw-vs-filtered `4x3` dashboard and the next high-value QC additions in [EEG_QC_DASHBOARD_NEXT_STEPS.md](/Users/benjamin/Downloads/AnimalData/EEG_QC_DASHBOARD_NEXT_STEPS.md)
- prioritize a second-generation EEG dashboard around time stability, left/right asymmetry, clipping or flatline detection, and raw-minus-filtered residual views
- Decide whether your Git repo should include the nested MATLAB repo history or start as a clean wrapper project.

## Notes

- We should be careful around the existing nested Git repo because it already has many local modifications.
- We should also decide early whether `ExperimentDB/*.xls` belongs in version control, because that choice affects the repo plan a lot.
