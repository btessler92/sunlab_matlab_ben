# RecViewer Spectrogram Backend Plan

This note captures the current spectrogram backend experiment for `RecViewer`, why we are treating it as a lab track first, and what we expect to learn from it.

## Why This Exists

The current `RecViewer` spectrogram path is useful, but it is expensive in exactly the ways that will hurt most on bigger recordings:

- full stream data is loaded before the viewer becomes usable
- the merged `RecViewer` path still computes a spectrogram per channel and only averages afterward
- the spectrogram is built from full in-memory arrays
- there is no durable derived-data cache yet

For seizure review, the spectrogram is not an optional nice-to-have. It is often the fastest way to spot a long bout of activity followed by a short depression. That means the goal is not "remove spectrogram from startup." The goal is to make the first spectrogram shown to the user much cheaper to compute.

## Current Lab Strategy

Instead of cloning the full `RecViewer` class immediately, the repo now has a spectrogram backend lab that keeps the existing UI path intact while letting us swap the computation layer underneath it.

Current experimental pieces:

- [getEEGSpectro.m](/Users/benjamin/Downloads/AnimalData/Matlab/GitHub/sunlab_matlab/+sunlab/+eeg/getEEGSpectro.m)
- [getEEGSpectroMulti.m](/Users/benjamin/Downloads/AnimalData/Matlab/GitHub/sunlab_matlab/+sunlab/+eeg/getEEGSpectroMulti.m)
- [RecPlotter.m](/Users/benjamin/Downloads/AnimalData/Matlab/GitHub/sunlab_matlab/+sunlab/+seizurego/@RecPlotter/RecPlotter.m)
- [benchmark_recviewer_spectro_backends_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/benchmark_recviewer_spectro_backends_2024a.m)
- [open_recviewer_016A_spectro_backend_lab_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/open_recviewer_016A_spectro_backend_lab_2024a.m)

This gives us a safer workflow:

- preserve current default behavior
- compare drop-in backend candidates on the local sample recording
- see visual output in the real viewer
- defer the bigger viewer-architecture refactor until we know which backend direction is worth it

## Backends To Compare First

### 1. `current_loop_spectrogram`

This mirrors the current `RecViewer` behavior closely:

- loop channels one at a time
- call MATLAB `spectrogram(...)`
- crop to `maxfreq`
- cast most arrays to `single`
- average channels after computation
- normalize each frequency row
- optionally apply `wiener2`

This is the baseline.

### 2. `stft_multichannel_meanpower`

This keeps the merged-view semantics closer to the current design, but uses MATLAB `stft(...)` on the multichannel matrix in one pass and averages channel power afterward.

Why it is interesting:

- much closer to a true drop-in replacement than merging the raw signal first
- avoids the current MATLAB-level per-channel loop
- should preserve seizure-scale structure better than a raw pre-merge signal shortcut

### 3. `stft_multichannel_meanpower_overview`

This is the most promising near-term "fast first spectrogram" option.

Idea:

- resample to a lower overview sample rate first
- compute a merged multichannel STFT
- keep the result good enough for finding suspicious regions in the full recording

This is the likely candidate for a future navigation spectrogram cache.

### 4. `stft` on a merged signal

This is cheaper still, but scientifically riskier because merging the raw signal before the time-frequency transform can hide or distort channel-specific structure.

It is still worth benchmarking because:

- it may be fast enough to serve as an emergency or optional preview mode
- it gives us a lower bound on what one-channel overview cost could look like

### 5. `manual_fft_gpu`

This is exploratory.

The point is not that GPU should be the first production answer. The point is to learn whether a GPU-backed overview path is materially better for this workload on available hardware.

## Recommended Implementation Order

The work order we should follow is:

1. Benchmark backend swaps without changing the user-facing viewer contract.
2. Decide which overview backend best preserves seizure visibility.
3. Use that backend for a cheap full-length navigation spectrogram.
4. Keep the detailed zoom spectrogram local to the visible time window.
5. Add a durable cache for the overview product.
6. Only after that, consider a bigger `RecViewer` constructor and loading redesign.

The important point is that "faster full-length spectrogram" here means "faster overview spectrogram for finding events," not "full-resolution whole-record spectrogram at open."

## What We Still Need To Learn

- Which backend keeps the seizure-plus-depression pattern most readable at lower cost.
- Whether `stft(...)` is materially faster than the current `spectrogram(...)` loop on the real data.
- How much speed comes from multichannel vectorization versus downsampling versus signal pre-merge.
- Whether any GPU path is practical enough to keep pursuing.
- What sample rate and window settings are still good enough for navigation review.

## Initial Local Benchmark Snapshot

Measured on the local sample recording `016A-260313-164827` with the current `RecViewer` spectrogram-style settings:

| Variant | Time | Relative to current |
|---|---:|---:|
| `current_loop_spectrogram` | `0.368 s` | `1.00x` |
| `vectorized_stft_meanpower` | `0.078 s` | `4.74x faster` |
| `vectorized_stft_meanpower_overview_512` | `0.121 s` | `3.04x faster` |
| `merged_signal_stft_overview_512` | `0.020 s` | `18.23x faster` |
| `merged_signal_manual_fft_gpu_overview_512` | unavailable on this machine | n/a |

Takeaway:

- the best immediate drop-in style candidate is `vectorized_stft_meanpower`
- the best cheap overview candidate is currently `vectorized_stft_meanpower_overview_512`
- the merged-signal overview path is extremely fast, but should be treated as visually promising rather than scientifically validated

## Two-Hour Chunk Snapshot On The Large Raw Block

Measured on the larger raw-only block `016A019B020C022D-260324-174051` using two separate `2 h` chunks and loading only EEG stores for spectrogram comparison.

### Chunk `0-7200 s`

- stream load: `3.106 s`
- `current_loop_spectrogram`: `2.601 s`
- `vectorized_stft_meanpower_overview_512`: `1.177 s`
- `merged_signal_stft_overview_512`: `0.181 s`

### Chunk `7200-14400 s`

- stream load: `3.199 s`
- `current_loop_spectrogram`: `2.250 s`
- `vectorized_stft_meanpower_overview_512`: `1.080 s`
- `merged_signal_stft_overview_512`: `0.168 s`

Visual outputs:

- [chunk 0-7200 comparison](/Users/benjamin/Downloads/chunk_compare_016A019B020C022D-260324-174051_0s_to_7200s.png)
- [chunk 7200-14400 comparison](/Users/benjamin/Downloads/chunk_compare_016A019B020C022D-260324-174051_7200s_to_14400s.png)

Current interpretation:

- for these two `2 h` overview chunks, the multichannel overview and merged-signal overview preserve very similar large-scale event structure by eye
- the merged-signal overview is about `6x` faster than the multichannel overview on compute alone for these chunks
- total chunk turnaround is still partly dominated by stream loading, so the end-to-end win is smaller than the compute-only win
- the current loop pipeline is now mainly a reference baseline, not the leading candidate for a `2 h` chunk overview path

Working recommendation:

- keep `vectorized_stft_meanpower_overview_512` as the conservative validation backend
- treat `merged_signal_stft_overview_512` as the current front-runner for fast `2 h` chunk overviews
- next decide whether the merged path still preserves seizure-plus-depression morphology well enough on targeted suspicious windows

## Five-Minute Focus-Window Validation

To tighten the comparison, the repo now also has:

- [generate_focus_window_comparisons_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/generate_focus_window_comparisons_2024a.m)

This script:

- loads one `2 h` EEG-only chunk
- uses the merged overview backend to pick a few suspicious `5 min` windows automatically
- compares four methods on those windows:
  - current loop full-resolution
  - vectorized multichannel STFT full-resolution
  - vectorized multichannel STFT overview `512`
  - merged-signal STFT overview `512`

### Current focus-window snapshot

Measured on four automatically selected `5 min` windows from the first two `2 h` chunks of `016A019B020C022D-260324-174051`:

- current loop full-resolution: about `0.21-0.43 s`
- vectorized multichannel STFT full-resolution: about `0.07-0.20 s`
- vectorized multichannel STFT overview `512`: about `0.08-0.14 s`
- merged-signal STFT overview `512`: about `0.03-0.05 s`

Representative outputs:

- [focus 595-895 s](/Users/benjamin/Downloads/focus_compare_016A019B020C022D-260324-174051_595s_to_895s.png)
- [focus 979-1279 s](/Users/benjamin/Downloads/focus_compare_016A019B020C022D-260324-174051_979s_to_1279s.png)
- [focus 8051-8351 s](/Users/benjamin/Downloads/focus_compare_016A019B020C022D-260324-174051_8051s_to_8351s.png)
- [focus 14100-14400 s](/Users/benjamin/Downloads/focus_compare_016A019B020C022D-260324-174051_14100s_to_14400s.png)

Current interpretation:

- the vectorized multichannel full-resolution view, the multichannel overview view, and the merged overview view are all preserving very similar large-scale vertical event structure on these windows
- the merged overview remains the fastest method by a large margin
- the old loop baseline is no longer the leading candidate even on these tighter windows

Working conclusion:

- the repo should keep carrying both multichannel and merged overview paths for now
- the merged overview path has enough visual promise to stay the front-runner for `2 h` chunk review
- the multichannel overview path remains the best conservative fallback if later validation shows the merged path hides meaningful channel-specific structure

## Channel QC For The Large Raw Block

To avoid locking in a bad overview method because of obviously noisy channels, the repo now also has:

- [run_block_channel_qc_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/run_block_channel_qc_2024a.m)
- [render_block_channel_qc_figures_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/render_block_channel_qc_figures_2024a.m)

Current QC design:

- sample one `3 min` EEG-only window about every `2 h`
- score each channel within each EEG store on:
  - line-noise burden
  - high-frequency noise ratio
  - spike/outlier fraction
  - dropout fraction
  - amplitude outlier behavior
  - correlation to the store median trace
- aggregate those metrics into a combined badness score
- recommend the cleanest `1-2` channels per store and flag likely drops

Latest run on `016A019B020C022D-260324-174051`:

- sampled windows: `7`
- result artifact: [channel_qc_016A019B020C022D-260324-174051.mat](/Users/benjamin/Downloads/channel_qc_016A019B020C022D-260324-174051.mat)
- rendered summary: [channel_qc_summary_016A019B020C022D-260324-174051.png](/Users/benjamin/Downloads/channel_qc_summary_016A019B020C022D-260324-174051.png)
- rendered store details:
  - [EEGD detail](/Users/benjamin/Downloads/channel_qc_detail_016A019B020C022D-260324-174051_EEGD.png)
  - [EEGC detail](/Users/benjamin/Downloads/channel_qc_detail_016A019B020C022D-260324-174051_EEGC.png)
  - [EEGB detail](/Users/benjamin/Downloads/channel_qc_detail_016A019B020C022D-260324-174051_EEGB.png)
  - [EEGA detail](/Users/benjamin/Downloads/channel_qc_detail_016A019B020C022D-260324-174051_EEGA.png)

Current recommended channels:

- `EEGD`: keep `EEGD_06`, `EEGD_03`; likely drop `EEGD_02`, `EEGD_12`
- `EEGC`: keep `EEGC_09`, `EEGC_05`; likely drop `EEGC_01`, `EEGC_02`, `EEGC_03`, `EEGC_06`
- `EEGB`: keep `EEGB_10`, `EEGB_05`; likely drop `EEGB_09`
- `EEGA`: keep `EEGA_05`, `EEGA_02`; likely drop `EEGA_03`, `EEGA_09`, `EEGA_12`

Current interpretation:

- there are channels that are clear outliers by this first-pass QC, especially in `EEGA` and `EEGC`
- this strengthens the case against blindly averaging every channel before the overview spectrogram
- the next practical comparison should be:
  - overview on all channels in a store
  - overview on QC-filtered channels only
  - overview on the top `1-2` channels only

## Dashboard Readouts Worth Adding Now

The repo now also has a clearer written dashboard follow-up note in:

- [EEG_QC_DASHBOARD_NEXT_STEPS.md](/Users/benjamin/Downloads/AnimalData/EEG_QC_DASHBOARD_NEXT_STEPS.md)

Current practical view:

- the existing `4x3` raw-vs-filtered dashboard is already useful for PSD, RMS, low-frequency burden, representative traces, and filtered correlation
- the most important missing QC views are not extra PSD variants
- the most useful next additions are:
  - channel-by-window QC heatmaps
  - left/right pair asymmetry summaries
  - raw clipping or flatline detection
  - raw-minus-filtered residual summaries
  - common-mode contamination checks

Why this matters for the spectrogram track:

- these additions tell us which channels are consistently trustworthy across time, not just which look acceptable in one sampled window
- they make it easier to choose whether the overview backend should use all QC-passing channels, only the cleanest `1-2`, or a left/right-balanced subset
- they help separate biologic asymmetry from one-sided artifact before we lock in a merged overview strategy

## Immediate Next Actions

- run the new backend benchmark on the local sample recording
- compare `current_loop_spectrogram` against the vectorized multichannel STFT paths
- open the viewer with the lab re-render script and inspect visual usefulness
- use the next dashboard revision to make left/right imbalance, temporal instability, and clipping/dropout easier to spot at a glance
- decide whether the first production experiment should be:
  - a fast nav overview spectrogram
  - a zoom-window spectrogram
  - or both together
