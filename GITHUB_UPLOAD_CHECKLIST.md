# GitHub Upload Checklist

This checklist is for turning `AnimalData/` into a clean GitHub repository without accidentally uploading huge data folders, noisy machine files, or the wrong Git structure.

## What Is Ready

- root project plan exists
- root README exists
- root `.gitignore` exists
- root `.gitattributes` exists

## Decisions To Make Before Upload

### 1. Nested MATLAB repo strategy

`Matlab/GitHub/sunlab_matlab` already contains its own `.git`.

Choose one:

- keep it separate and do not absorb it into the new root repo
- convert it into part of the root repo by removing its nested `.git`
- preserve its history elsewhere and copy in only the files we want to own

This is the biggest structural decision.

### 2. Data scope

Choose whether GitHub should include:

- no raw data
- a tiny sample dataset only
- selected metadata files only

Recommended default:

- exclude `RUData/`
- exclude most `.mat`, `.sev`, `.tev`, `.avi`, and related experiment outputs
- exclude temporary Excel copies

### 3. Database files

Choose whether to track:

- `ExperimentDB/*.xls`
- only one canonical database file
- no database binaries at all

Recommended default:

- do not publish working lab database binaries until we decide they are safe, stable, and useful in Git

### 4. License

Choose a license before publishing if the repo will be public.

Examples:

- MIT for permissive sharing
- Apache-2.0 for permissive sharing with patent language
- no license yet if you want to keep rights reserved for now

## Recommended Initial Repo Contents

- `README.md`
- `PROJECT_PLANS.md`
- `GITHUB_UPLOAD_CHECKLIST.md`
- `.gitignore`
- `.gitattributes`
- future setup docs
- future profiling notes
- future helper scripts

## Recommended Things To Keep Out

- `RUData/`
- `.DS_Store`
- MATLAB autosaves and crash files
- generated exports and cache folders
- copied Excel DB files
- local logs

## Suggested Publish Order

1. Initialize the root Git repo.
2. Review `git status`.
3. Confirm which top-level files are included.
4. Decide nested repo strategy.
5. Make the first commit.
6. Create the GitHub repo.
7. Add remote and push.

## What I Can Help With Next

- initialize the root Git repo
- write a root `.gitignore` tuned to your preferences
- create a first commit
- prepare a cleaner root repo layout
- help choose how to absorb or separate `sunlab_matlab`
- push once the local repo structure is finalized
