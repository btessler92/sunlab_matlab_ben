# Workspace Context

This repository is not a pristine upstream checkout. It is a local working copy built around the original `sunlab_matlab` code plus a small local test dataset and local database files used to get the workflow running on macOS.

## What This Folder Represents

- The MATLAB source under `Matlab/GitHub/sunlab_matlab/` began as a local copy of the original GitHub project.
- This workspace was assembled for local testing and development, not as a full lab-wide mirror of every source and dataset.
- Only a limited subset of folders and recordings was pulled down locally so we could test real loading behavior without needing the entire lab storage footprint.

## Local Data Scope

- `RUData/` in this workspace is a local test subset, not assumed to be the full canonical recording archive.
- `ExperimentDB/` contains local Excel database files used for testing the app flow and record-loading behavior.
- The current macOS parity work has been validated primarily against the local sample recording `016A-260313-164827`.
- The current `RecViewer` spectrogram backend experiment is also centered on that same local sample recording so timing and visual comparisons stay consistent.

## Important Pre-Existing Local Edits

Before the macOS compatibility work in this repo, this local workspace had already been adjusted manually in a few ways:

- some Excel database content had been edited locally for testing
- some MATLAB path/bootstrap setup had already been adjusted locally
- this means not every local file should be treated as an untouched upstream baseline

## Why This Matters

- Some behavior differences may come from local workspace state, not just upstream code.
- If we compare against Windows behavior, we should remember that the Windows machine may also have path state, database edits, or environment assumptions that are not captured in Git.
- When we make future cleanup or refactor decisions, we should separate:
  - upstream/original code behavior
  - local historical edits made before this repo work
  - new tracked changes added during the macOS and performance effort

## Recommended Working Assumption

Treat this repo as a development reconstruction of the workflow you actually use locally:

- original MATLAB codebase as the starting point
- local test data and DB files as the working fixture
- new Git-tracked changes as the intentional modernization layer

That framing is the safest way to reason about regressions, profiling results, and future feature work.
