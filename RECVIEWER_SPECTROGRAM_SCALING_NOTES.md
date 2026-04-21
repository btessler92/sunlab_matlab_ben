# RecViewer Spectrogram Notes

This note summarizes how `RecViewer` currently computes spectrograms, why that design does not scale well to very large recordings, and what future agents should consider changing.

## Short Verdict

- `RecViewer` uses MATLAB's built-in `spectrogram(...)`, not a custom fast spectrogram kernel.
- The current path is acceptable for moderate recordings, but it is not architected for recordings on the order of `100GB+`.
- The main bottleneck is not just FFT speed. The larger issue is eager loading of full stream data and full-record spectrogram computation.

## Current Call Path

Open path:

- `Matlab/GitHub/sunlab_matlab/+sunlab/+app/RecViewer.m`
- `Matlab/GitHub/sunlab_matlab/+sunlab/+seizurego/TDTPlotter.m`
- `Matlab/GitHub/sunlab_matlab/+sunlab/+seizurego/@RecPlotter/RecPlotter.m`
- `Matlab/GitHub/sunlab_matlab/+sunlab/+eeg/getEEGSpectro.m`

Relevant flow:

1. `RecViewer` loads experiment metadata with `SunLabExcelDb4.loadExperiment(...)`.
2. `RecViewer` then calls `sunlab.tdt.getstreamdata(...)` to pull requested streams into memory.
3. `RecViewer.plotExp()` calls `app.recplot.plotSpectro(...)`.
4. `plotSpectro(...)` calls `getBaseSpectro(...)`.
5. `getBaseSpectro(...)` loops over channels and calls `getSpectro(...)`.
6. `getSpectro(...)` delegates to `sunlab.eeg.getEEGSpectro(...)`.
7. `getEEGSpectro(...)` calls MATLAB `spectrogram(...)`.

## What The Spectrogram Function Actually Does

In `RecViewer`, the spectrogram config is created here:

- `Matlab/GitHub/sunlab_matlab/+sunlab/+app/RecViewer.m`

Current config:

- `spwin__s = 2/3`
- `spovl__pc = 0`
- `movwin__s = 1`
- `getnew = false`
- `chan = 0`
- `merged = true`
- `maxfreq = 250`
- `wfilt2 = [3 2]`

The underlying implementation in `sunlab.eeg.getEEGSpectro(...)`:

- computes `spWin = round(spwin__s * fs)`
- computes `spFFT = 2^ceil(log2(spWin))`
- computes overlap samples from `spovl__pc`
- runs:

```matlab
[~,F,T,P] = spectrogram(double(eeg), spWin, spWinOv1, spFFT, fs, 'yaxis');
```

- offsets time by recording start
- converts power to dB using:

```matlab
10*log10(P + eps)
```

Then `RecPlotter.getBaseSpectro(...)` additionally:

- crops to `maxfreq`
- converts most outputs to `single`
- averages channels if `merged = true`
- normalizes each frequency row by subtracting its mean
- optionally applies `wiener2(..., [3 2])`

The plotting functions then render the result with `imagesc(...)` and compute `CLim` from quantiles.

## Important Performance Facts

### Good choices already present

- On non-macOS, spectrogram work can run in `backgroundPool`.
- The same computed spectrogram is reused for both nav and zoom axes.
- Most spectrogram arrays are converted to `single` after computation.
- Frequency cropping happens before final plotting.

### Limits of the current design

- `RecViewer` eagerly loads stream data before plotting.
- `RecPlotter.getBaseSpectro(...)` recomputes spectrograms each time in this code path.
- Multi-channel work is a simple per-channel loop.
- `merged = true` still computes each selected channel separately and only averages afterward.
- The spectrogram is built for the full loaded recording, not just the visible window.
- On macOS, async spectrogram startup is disabled during initial GUI construction.

## Why This Does Not Scale To Very Large Recordings

For recordings around `100GB+`, the problem is architectural:

- `RecViewer` is not viewport-driven.
- It loads requested stream arrays into memory through `getstreamdata(...)`.
- It computes spectrograms from full in-memory arrays.
- It does not maintain a disk-backed spectrogram cache.
- It does not build multiresolution spectrogram tiles.

Even if `spectrogram(...)` itself is reasonably optimized internally, that does not solve:

- memory pressure from full stream loading
- startup latency from full-record preprocessing
- repeated whole-record spectrogram recomputation
- poor scaling with channel count

## Existing Building Blocks That Future Work Can Reuse

These are useful if someone wants to make the spectrogram path scale better without rewriting everything:

- `sunlab.tdt.getstreamdata(...)` currently uses `tdtmat.time_ranges`, so it does not yet expose arbitrary `T1` and `T2` at the wrapper level.
- `TDTbin2mat_Spencer` already supports store filtering and time-range loading, so a better windowed wrapper is still feasible.
- `plotBig(...)` already gives the repo a pattern for large-signal rendering on line plots.

This means the repo already has enough infrastructure to support a windowed spectrogram design.

## Recommended Refactor Direction

If the goal is to support very large multichannel recordings, future agents should prefer this design:

### 1. Separate overview and zoom spectrograms

- Nav spectrogram: use a coarse, low-resolution whole-record representation.
- Zoom spectrogram: compute only the visible window at higher resolution.

This is the biggest practical win for user experience.

### 2. Switch from eager full-stream loading to viewport-driven loading

Instead of loading the whole EEG stream up front:

- load headers and metadata only at open
- load the current nav/zoom time window on demand using `T1` and `T2`
- retain a small cache of recent windows

### 3. Add a disk-backed spectrogram cache

Suggested cache key components:

- recording path or recording id
- channel selection
- sample rate
- `spwin__s`
- `spovl__pc`
- `maxfreq`
- normalization mode
- filter mode

Suggested outputs:

- low-res nav spectrogram tiles
- optional high-res zoom tiles

### 4. Build multiresolution spectrogram tiles

Instead of one giant `F x T` matrix for the whole recording:

- split time into tiles
- store multiple time resolutions
- only render the resolution needed for the current axis width

This is the spectrogram equivalent of what `plotBig(...)` does for traces.

### 5. Parallelize by channel or by tile

For large multichannel recordings:

- parallelize independent channel computations
- or parallelize time tiles

Avoid recomputing all channels if the UI only needs a merged preview.

### 6. For merged previews, merge before expensive work when acceptable

Today `merged = true` still computes a spectrogram per channel and averages after the fact.

Depending on the scientific requirement, a cheaper overview option may be acceptable:

- build one merged signal first
- compute one preview spectrogram from that signal

That should only be used if downstream interpretation is still valid.

## Suggested Implementation Order

If someone wants to improve this incrementally, this order is likely the best payoff:

1. Stop eager full-record stream loading in `RecViewer`.
2. Add a coarse overview spectrogram path for nav only.
3. Change zoom spectrogram to load and compute only the visible time window.
4. Add cache reuse keyed by recording plus spectrogram parameters.
5. Add multiresolution tiling if whole-record previews are still too expensive.

## Current Experimental Lab

The repo now has a backend lab to compare drop-in spectrogram alternatives without changing the main viewer default behavior yet:

- [benchmark_recviewer_spectro_backends_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/benchmark_recviewer_spectro_backends_2024a.m)
- [open_recviewer_016A_spectro_backend_lab_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/open_recviewer_016A_spectro_backend_lab_2024a.m)
- [RECVIEWER_SPECTRO_BACKEND_PLAN.md](/Users/benjamin/Downloads/AnimalData/RECVIEWER_SPECTRO_BACKEND_PLAN.md)

## Practical Bottom Line

Current state:

- built-in `spectrogram(...)`
- full-array workflow
- moderate optimization
- not truly large-recording scalable

Best next step:

- convert spectrogram computation from full-record eager processing to cached, windowed, multiresolution processing

## Current Working Choice For Two-Hour Chunk Experiments

For the current large-block work, the focus has shifted from "full `10 h` at once" to "pick the best `2 h` chunk overview method first."

Latest chunk comparison results on `016A019B020C022D-260324-174051`:

- average `2 h` EEG-only chunk load: about `3.15 s`
- average current loop spectrogram compute: about `2.43 s`
- average multichannel overview STFT compute: about `1.13 s`
- average merged-signal overview STFT compute: about `0.17 s`

What that means:

- the current loop path is no longer the most useful candidate for chunked overviews
- the conservative choice is `stft_multichannel_meanpower_overview` at `512 Hz`
- the fastest choice is merged-signal `stft` overview at `512 Hz`
- because chunk load is still a few seconds, the compute-only speedup is larger than the total-chunk speedup

Current recommendation:

1. Use `2 h` chunks for method selection and visual review.
2. Compare `stft_multichannel_meanpower_overview_512` against `merged_signal_stft_overview_512` on suspicious windows.
3. Keep channel/store-pruning decisions for later, after the overview method is chosen.

## Focus-Window Readout

That suspicious-window comparison has now been started with automatically selected `5 min` windows from the first two `2 h` chunks of `016A019B020C022D-260324-174051`.

Current visual read:

- `stft_multichannel_meanpower` full-resolution and `stft_multichannel_meanpower_overview_512` look broadly consistent on the selected windows
- `merged_signal_stft_overview_512` also tracks the same large-scale event bands and dropouts surprisingly closely on those windows
- the legacy per-channel loop baseline currently looks less convincing as a reference display under the same comparison flow

Current practical recommendation:

- treat `merged_signal_stft_overview_512` as the main fast-overview candidate for `2 h` chunk work
- keep `stft_multichannel_meanpower_overview_512` as the conservative comparison path
- delay noise-specific work until the overview method is chosen and a few more example windows have been reviewed

## First Pass Channel-QC Outcome

Noise-specific work has now started enough to affect the spectrogram plan.

The large raw block `016A019B020C022D-260324-174051` has a first-pass sparse-window channel QC result in:

- [run_block_channel_qc_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/run_block_channel_qc_2024a.m)
- [channel_qc_016A019B020C022D-260324-174051.mat](/Users/benjamin/Downloads/channel_qc_016A019B020C022D-260324-174051.mat)

Main takeaway:

- not all channels should be treated equally for the overview spectrogram
- some channels look like clear low-correlation or high-noise outliers
- the next overview comparisons should be built from QC-filtered channels rather than from every channel indiscriminately

Current default recommendation:

1. Use the QC-filtered channel set within each EEG store.
2. Compare `top 1-2 channels` versus `all QC-passing channels mean-power`.
3. Avoid raw averaging of every channel before STFT as the default production path.

## Dashboard Gaps To Close Alongside The Spectrogram Work

The repo now also has a focused dashboard follow-up note:

- [EEG_QC_DASHBOARD_NEXT_STEPS.md](/Users/benjamin/Downloads/AnimalData/EEG_QC_DASHBOARD_NEXT_STEPS.md)

Most important raw-EEG checks still worth making more explicit:

- whether channel badness is stable across sampled windows
- whether left/right channel pairs are symmetric or suspiciously mismatched
- whether channels clip, flatline, or drift in ways PSD alone can hide
- whether artifact is common-mode across a whole store
- whether the filter is removing expected noise or most of the signal energy

Practical implication:

- the next dashboard revision should emphasize time stability, pair asymmetry, clipping or dropout, and raw-minus-filtered residual views rather than just adding more per-channel PSD summaries
