# EEG QC Dashboard Next Steps

This note answers a practical question for the current raw-vs-filtered EEG dashboard work:

- what the dashboard already covers now
- what the next useful plots should be
- what raw-EEG failure modes are still easy to miss
- which additions matter most when there are many left/right electrode pairs and a lot of recording time

## What The Dashboard Covers Now

The current pair dashboard from [render_raw_filtered_psd_qc_figures_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/render_raw_filtered_psd_qc_figures_2024a.m) already gives a strong first pass:

- aggregate raw PSD across sparse sampled windows
- channel legend with recommended and likely-drop channels
- raw vs filtered broadband power by channel
- raw vs filtered line-noise burden by channel
- raw vs filtered RMS by channel
- raw vs filtered low-frequency ratio by channel
- stacked raw traces from a representative sample
- filtered channel-by-channel correlation matrix

The repo also already has complementary QC views:

- [render_block_channel_qc_figures_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/render_block_channel_qc_figures_2024a.m) for block-level channel QC summaries
- [render_channel_correlation_qc_figures_2024a.m](/Users/benjamin/Downloads/AnimalData/repo_matlab/render_channel_correlation_qc_figures_2024a.m) for correlation-focused channel selection

So the current dashboard is already good at answering:

- which channels are obviously noisy
- which channels look usable within each EEG store
- whether raw and filtered signals tell the same basic story
- whether one channel is an outlier relative to the rest of the store

## Most Important Things Still Missing

If the goal is a stronger second-generation dashboard, the biggest gaps are not more versions of PSD. The biggest missing reads are:

- time stability
- left-versus-right symmetry
- clipping and flatline behavior
- common-mode or reference contamination
- how much the filter changed the signal, not just how the filtered signal looks by itself

Those are the places where raw EEG can still fool a dashboard that otherwise looks solid.

## Best New Panels To Add Next

If only `4` more panels get added, these are the highest-value ones.

### 1. Window-by-window badness heatmap

Use sampled windows on one axis and channels on the other, with a combined QC score or several small aligned heatmaps.

Why it helps:

- shows whether a channel is always bad or only intermittently bad
- separates stable bad electrodes from behavior caused by movement, cable shifts, or state changes
- scales well when the recording is long

Good metrics to show by window:

- line-noise burden
- high-frequency noise ratio
- dropout fraction
- outlier or spike fraction
- correlation to store median

### 2. Left-right pair asymmetry panel

For each anatomical or intended left/right pair, plot a symmetry score rather than viewing channels only as independent traces.

Good pairwise summaries:

- RMS ratio or log-power difference
- band-power difference in delta, theta, beta, ripple ranges
- correlation between paired channels
- coherence or shared-band power if you want a more spectral view

Why it helps:

- catches swapped leads, weak contacts, or one-sided noise fast
- gives a biologically meaningful comparison instead of only a per-channel ranking
- is especially important when the channel layout is naturally paired

### 3. Raw clipping / flatline / saturation panel

This should be explicit rather than hidden inside a combined score.

Useful reads:

- fraction of samples near ADC limits
- longest flatline run
- fraction of tiny first-difference values
- histogram of raw sample amplitudes for representative channels

Why it helps:

- clipped channels can still look deceptively structured in PSD
- a partly disconnected channel can look quiet rather than obviously wrong
- raw traces alone can miss rare clipping unless the event lands in the displayed sample

### 4. Raw-minus-filtered effect panel

Show what the filter removed, not just raw and filtered side by side.

Good versions:

- PSD difference: raw PSD minus filtered PSD
- residual RMS by channel
- time-domain residual traces for the representative window

Why it helps:

- identifies channels where the filter is cleaning line noise as expected
- also flags channels where the filter is removing a suspiciously large fraction of total energy
- makes it easier to spot channels dominated by artifact rather than neural signal

## Other Strong Additions After That

These are also good, but they come after the four above.

### Spectrogram thumbnail or overview ribbon

Add a compact per-pair overview spectrogram from the representative window or a sparse full-record summary.

Best use:

- quick visual check for bursts, depressions, drift, and nonstationary artifact
- bridge between the QC dashboard and the spectrogram backend work

### Common-mode contamination panel

Measure how much each channel resembles the store mean, median, or first principal component.

Why it helps:

- catches reference problems and movement artifact shared across nearly every channel
- explains why many channels can all look "good" while actually carrying the same artifact

### Pairwise coherence or band-limited synchrony

Use this for left/right pairs or within-store neighbors.

Why it helps:

- correlation alone can miss frequency-specific coupling
- helps separate shared physiologic activity from broadband artifact

### Drift and baseline stability panel

Track slow baseline shift and low-frequency envelope by channel across windows.

Why it helps:

- catches electrode drift and slow contact changes
- makes long recordings easier to trust or distrust at a glance

### Channel ranking table with reasons

Instead of only saying recommended or drop, show why:

- best overall
- clean but low amplitude
- high line noise
- intermittent dropout
- asymmetric vs mate

That makes the dashboard more actionable when revisiting old recordings later.

## Raw EEG Failure Modes Worth Checking Explicitly

These are the main raw-EEG problems that are easy to miss if the dashboard only focuses on PSD and one representative trace panel.

- `60 Hz` and harmonic contamination
- broadband high-frequency hiss
- clipping and saturation
- flatline or intermittent dropout
- large motion artifact synchronous across many channels
- unstable baseline drift
- one channel with abnormally high amplitude but normal-looking spectrum
- one channel with low correlation because it is dead, not because it is unique
- left/right inversion or left/right mismatch
- store-wide reference contamination
- channels that are fine in one window but fail in another

## Recommended Layout For The Next Dashboard

The cleanest next step is probably not a denser single page. It is better to split into two linked views.

### Page 1: pair-level dashboard

- aggregate raw PSD
- raw vs filtered summary metrics
- stacked raw traces
- raw-minus-filtered effect panel
- left/right pair asymmetry panel
- clipping or flatline panel
- filtered correlation matrix
- representative spectrogram thumbnail

### Page 2: block-level QC stability page

- channel-by-window heatmap for combined score
- channel-by-window heatmaps for line noise, HF noise, dropout, and correlation
- keep/drop recommendation summary per store
- summary of best pair candidates and worst offenders

That split keeps each page readable while still scaling to long multichannel recordings.

## Practical Priority Order

If the repo adds these in order, the signal payoff should be good:

1. channel-by-window QC heatmap
2. left-right pair asymmetry panel
3. clipping and flatline panel
4. raw-minus-filtered effect panel
5. common-mode contamination panel
6. compact spectrogram thumbnail

## Bottom Line

For the current workflow, the key missing things are not "more PSD plots." The key missing things are:

- whether badness is stable across time
- whether left and right partners agree
- whether the raw signal clips, flatlines, or drifts
- whether artifact is common-mode across the whole store
- whether filtering is cleaning artifact or hiding a deeper channel problem

That is the best direction for the next dashboard revision.
