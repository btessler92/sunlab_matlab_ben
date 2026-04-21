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

## Status

This repo wrapper is in setup mode and is not yet published.

## Intended Remote

The intended GitHub repository path is:

- `github.com/btessler92/sunlab_matlab_ben`
