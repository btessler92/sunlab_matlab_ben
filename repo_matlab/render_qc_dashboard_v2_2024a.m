function outputs = render_qc_dashboard_v2_2024a(block_name, qc_mat_path, window_index, pair_names, mode, blkdir_override)
% Render QC dashboard v2/v2b/v3 as standalone transient-only or reference-only figures.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || qc_mat_path == ""
    qc_mat_path = fullfile('/Users/benjamin/Downloads', sprintf('channel_qc_%s.mat', char(block_name)));
  end

  data = load(qc_mat_path, 'results');
  qc = data.results;
  if nargin < 3 || isempty(window_index)
    window_index = ceil(size(qc.windows_sec, 1) / 2);
  end
  if nargin < 4 || isempty(pair_names)
    pair_names = ["A","B","C","D"];
  else
    pair_names = string(pair_names);
  end
  if nargin < 5 || isempty(mode)
    mode = "transient";
  else
    mode = string(mode);
  end
  if nargin < 6
    blkdir_override = [];
  end
  mode = lower(mode);
  assert(any(mode == ["transient","transient2b","reference"]), ...
    'mode must be transient, transient2b, or reference');

  window_index = max(1, min(size(qc.windows_sec, 1), round(window_index)));
  repo_root = configure_headless_2024a();
  if ~isempty(blkdir_override)
    blkdir = char(string(blkdir_override));
  else
    blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  end
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);

  out_root = '/Users/benjamin/Downloads';
  outputs = struct();
  outputs.block_name = string(block_name);
  outputs.window_index = window_index;
  outputs.mode = mode;
  outputs.png_paths = strings(1, numel(pair_names));
  outputs.pair_timings = cell(1, numel(pair_names));

  for ii = 1:numel(pair_names)
    pair_out = render_pair_figure(blkdir, thead, qc, pair_names(ii), window_index, out_root, mode);
    outputs.png_paths(ii) = pair_out.png_path;
    outputs.pair_timings{ii} = pair_out.timings;
  end

  print_outputs(outputs);
end

function pair_out = render_pair_figure(blkdir, thead, qc, pair_name, window_index, out_root, mode)
  raw_store = "Raw" + pair_name;
  eeg_store = "EEG" + pair_name;
  pair_qc = find_store_qc(qc, eeg_store);
  assert(~isempty(pair_qc), 'Could not find store QC for %s', eeg_store);

  representative_range = qc.windows_sec(window_index, :).';
  n_chan = numel(pair_qc.channel_labels);
  channel_labels = get_display_channel_labels_2024a(n_chan);
  chan_colors = paired_region_colors(n_chan);
  family_colors = lines(5);
  family_names = ["Best original", "Best L-R", "Best CAR", "Best CA1-ref", "Best DG-ref"];

  raw_windows = cell(size(qc.windows_sec, 1), 1);
  filt_windows = cell(size(qc.windows_sec, 1), 1);
  raw_fs = nan(size(qc.windows_sec, 1), 1);
  filt_fs = nan(size(qc.windows_sec, 1), 1);
  t_stage = tic;
  for ww = 1:size(qc.windows_sec, 1)
    tr = qc.windows_sec(ww, :).';
    [raw_windows{ww}, raw_fs(ww)] = load_store_window(blkdir, thead, char(raw_store), tr);
    [filt_windows{ww}, filt_fs(ww)] = load_store_window(blkdir, thead, char(eeg_store), tr);
  end
  raw_fs = raw_fs(1);
  filt_fs = filt_fs(1);
  load_all_windows_sec = toc(t_stage);

  rep_raw = raw_windows{window_index};
  rep_filt = filt_windows{window_index};
  t_stage = tic;
  [rep_trace, rep_tt] = extract_center_trace_segment(rep_raw, raw_fs, min(60, diff(representative_range)));

  transient = compute_transient_block_metrics(raw_windows, filt_windows, raw_fs, filt_fs);
  selected = choose_selected_signals(pair_qc, channel_labels, filt_windows, filt_fs);
  reference = compute_reference_block_metrics(selected, channel_labels, representative_range, rep_filt, filt_fs);
  compute_metrics_sec = toc(t_stage);

  if mode == "transient"
    t_stage = tic;
    fig = figure('Visible', 'off', 'Color', 'w', 'Position', [80 40 2200 1950]);
    cleanup = onCleanup(@() safe_close(fig));
    tl = tiledlayout(fig, 5, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

    ax = nexttile(tl, [1 3]);
    plot_rms_heatmap(ax, transient.raw_log_rms_img, transient.heatmap_tt, channel_labels, ...
      'Raw concatenated sample windows | window-averaged RMS per 0.5 s bin | log10 scale | same color scale across all channels', ...
      transient.rms_clim, chan_colors);

    ax = nexttile(tl, [1 3]);
    plot_rms_heatmap(ax, transient.filt_log_rms_img, transient.heatmap_tt, channel_labels, ...
      'Filtered concatenated sample windows | window-averaged RMS per 0.5 s bin | log10 scale | same color scale across all channels', ...
      transient.rms_clim, chan_colors);

    ax = nexttile(tl);
    plot_absolute_summary(ax, transient.raw_log_rms_median, transient.raw_log_rms_p95, channel_labels, chan_colors, ...
      'Raw bin RMS by channel | median and p95 | absolute log10 RMS', 'log10 RMS');

    ax = nexttile(tl);
    plot_absolute_summary(ax, transient.raw_log_drms_median, transient.raw_log_drms_p95, channel_labels, chan_colors, ...
      'Raw bin derivative-RMS by channel | median and p95 | absolute log10 dRMS', 'log10 derivative RMS');

    ax = nexttile(tl);
    plot_transient_fraction_summary(ax, transient, channel_labels, chan_colors);

    ax = nexttile(tl, [1 2]);
    plot_stacked_trace_panel(ax, rep_tt, rep_trace, channel_labels, chan_colors, ...
      sprintf('%s representative raw traces | centered 1 min sample | common y-scale | clipped extreme spikes', raw_store));

    ax = nexttile(tl);
    plot_transient_coincidence_corr(ax, transient, channel_labels);

    ax = nexttile(tl);
    draw_note_tile(ax, {
      'Figure 2'
      'Absolute transient-support diagnostics only'
      'Heatmaps use pooled log10 RMS scale across channels'
      'No per-channel normalization in the plotted values'
      'Fractions use pooled recording-level thresholds'
      'Trace tile is one representative sampled minute'
    });

    ax = nexttile(tl);
    draw_transient_summary(ax, pair_qc, selected, representative_range, transient);

    sgtitle(fig, sprintf('%s | %s vs %s | Figure 2 | transient artifact diagnostics | sampled window %.0f-%.0f s', ...
      qc.block_name, raw_store, eeg_store, representative_range(1), representative_range(2)), ...
      'Interpreter', 'none');
    render_sec = toc(t_stage);

    organized_dir = get_qc_dashboard_output_dir_2024a(qc.block_name, eeg_store);
    organized_png = fullfile(organized_dir, 'figure_2_transient_qc.png');
    png_path = organized_png;
  elseif mode == "transient2b"
    t_concat = tic;
    [raw_concat_trace, raw_concat_tt] = concatenate_trace_windows(raw_windows, raw_fs, 1.0, 18000);
    [filt_concat_trace, filt_concat_tt] = concatenate_trace_windows(filt_windows, filt_fs, 1.0, 18000);
    concat_trace_sec = toc(t_concat);

    t_stage = tic;
    fig = figure('Visible', 'off', 'Color', 'w', 'Position', [80 30 2550 2050]);
    cleanup = onCleanup(@() safe_close(fig));
    tl = tiledlayout(fig, 5, 4, 'Padding', 'compact', 'TileSpacing', 'compact');

    ax = nexttile(tl, [1 4]);
    plot_rms_heatmap(ax, transient.raw_log_rms_img, transient.heatmap_tt, channel_labels, ...
      'Raw concatenated sample windows | window-averaged RMS per 0.5 s bin | log10 scale | same color scale across all channels', ...
      transient.rms_clim, chan_colors);

    ax = nexttile(tl, [1 4]);
    plot_rms_heatmap(ax, transient.filt_log_rms_img, transient.heatmap_tt, channel_labels, ...
      'Filtered concatenated sample windows | window-averaged RMS per 0.5 s bin | log10 scale | same color scale across all channels', ...
      transient.rms_clim, chan_colors);

    ax = nexttile(tl);
    plot_absolute_summary(ax, transient.raw_log_rms_median, transient.raw_log_rms_p95, channel_labels, chan_colors, ...
      'Raw bin RMS by channel | median and p95 | absolute log10 RMS', 'log10 RMS');

    ax = nexttile(tl);
    plot_absolute_summary(ax, transient.raw_log_drms_median, transient.raw_log_drms_p95, channel_labels, chan_colors, ...
      'Raw bin derivative-RMS by channel | median and p95 | absolute log10 dRMS', 'log10 derivative RMS');

    ax = nexttile(tl);
    plot_absolute_summary(ax, transient.filt_log_rms_median, transient.filt_log_rms_p95, channel_labels, chan_colors, ...
      'Filtered bin RMS by channel | median and p95 | absolute log10 RMS', 'log10 RMS');

    ax = nexttile(tl);
    plot_raw_clipping_summary(ax, transient, channel_labels, chan_colors);

    ax = nexttile(tl, [1 4]);
    plot_stacked_trace_panel(ax, raw_concat_tt, raw_concat_trace, channel_labels, chan_colors, ...
      sprintf('%s concatenated raw traces | all sampled windows | common y-scale | clipped extreme spikes', raw_store));

    ax = nexttile(tl, [1 4]);
    plot_stacked_trace_panel(ax, filt_concat_tt, filt_concat_trace, channel_labels, chan_colors, ...
      sprintf('%s concatenated filtered traces | all sampled windows | common y-scale | clipped extreme spikes', eeg_store));

    sgtitle(fig, sprintf('%s | %s vs %s | Figure 2b | transient RMS diagnostics with concatenated traces | sampled window %.0f-%.0f s', ...
      qc.block_name, raw_store, eeg_store, representative_range(1), representative_range(2)), ...
      'Interpreter', 'none');
    render_sec = toc(t_stage);

    organized_dir = get_qc_dashboard_output_dir_2024a(qc.block_name, eeg_store);
    organized_png = fullfile(organized_dir, 'figure_2b_transient_qc.png');
    png_path = organized_png;
  else
    t_stage = tic;
    fig = figure('Visible', 'off', 'Color', 'w', 'Position', [80 40 2200 1500]);
    cleanup = onCleanup(@() safe_close(fig));
    tl = tiledlayout(fig, 3, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

    ax = nexttile(tl, [1 2]);
    plot_reference_psd(ax, reference, family_colors, family_names);

    ax = nexttile(tl);
    draw_selection_summary(ax, pair_qc, selected, representative_range);

    ax = nexttile(tl);
    plot_reference_transient_summary(ax, reference, family_colors, family_names);

    ax = nexttile(tl);
    plot_reference_family_corr(ax, reference, family_names);

    ax = nexttile(tl);
    plot_reference_family_traces(ax, reference, family_colors, family_names);

    ax = nexttile(tl, [1 3]);
    plot_reference_spectrogram_strips(ax, reference, family_colors, family_names);

    sgtitle(fig, sprintf('%s | %s vs %s | Figure 3 | reference and difference diagnostics | sampled window %.0f-%.0f s', ...
      qc.block_name, raw_store, eeg_store, representative_range(1), representative_range(2)), ...
      'Interpreter', 'none');
    render_sec = toc(t_stage);

    organized_dir = get_qc_dashboard_output_dir_2024a(qc.block_name, eeg_store);
    organized_png = fullfile(organized_dir, 'figure_3_reference_qc.png');
    png_path = organized_png;
  end
  export_tic = tic;
  exportgraphics(fig, organized_png, 'Resolution', 110);
  export_sec = toc(export_tic);
  render_export_sec = render_sec + export_sec;

  if ~exist('concat_trace_sec', 'var')
    concat_trace_sec = 0;
  end
  pair_out = struct();
  pair_out.png_path = string(png_path);
  pair_out.organized_png = string(organized_png);
  pair_out.timings = struct( ...
    'load_all_windows_sec', load_all_windows_sec, ...
    'compute_metrics_sec', compute_metrics_sec, ...
    'concatenate_traces_sec', concat_trace_sec, ...
    'render_sec', render_sec, ...
    'png_export_sec', export_sec, ...
    'render_export_sec', render_export_sec, ...
    'total_pair_render_sec', load_all_windows_sec + compute_metrics_sec + concat_trace_sec + render_export_sec);
end

function transient = compute_transient_block_metrics(raw_windows, filt_windows, raw_fs, filt_fs)
  n_windows = numel(raw_windows);
  n_chan = size(raw_windows{1}, 1);
  bin_sec = 0.5;
  raw_bin_len = max(8, round(bin_sec * raw_fs));
  filt_bin_len = max(8, round(bin_sec * filt_fs));

  raw_log_rms_cells = cell(n_windows, 1);
  raw_log_drms_cells = cell(n_windows, 1);
  filt_log_rms_cells = cell(n_windows, 1);
  raw_log_rms_median_by_window = nan(n_chan, n_windows);
  raw_log_rms_p95_by_window = nan(n_chan, n_windows);
  raw_log_drms_median_by_window = nan(n_chan, n_windows);
  raw_log_drms_p95_by_window = nan(n_chan, n_windows);

  pooled_raw_log_rms = [];
  pooled_raw_log_drms = [];

  for ww = 1:n_windows
    raw_x = double(raw_windows{ww});
    raw_x = raw_x - median(raw_x, 2);
    n_raw_bins = floor(size(raw_x, 2) / raw_bin_len);
    raw_x = raw_x(:, 1:(n_raw_bins * raw_bin_len));
    raw_x = reshape(raw_x, n_chan, raw_bin_len, n_raw_bins);

    raw_bin_rms = squeeze(sqrt(mean(raw_x.^2, 2)));
    if isvector(raw_bin_rms), raw_bin_rms = raw_bin_rms(:); end
    raw_dx = diff(raw_x, 1, 2);
    raw_diff_rms = squeeze(sqrt(mean(raw_dx.^2, 2)));
    if isvector(raw_diff_rms), raw_diff_rms = raw_diff_rms(:); end

    filt_x = double(filt_windows{ww});
    filt_x = filt_x - median(filt_x, 2);
    n_filt_bins = floor(size(filt_x, 2) / filt_bin_len);
    filt_x = filt_x(:, 1:(n_filt_bins * filt_bin_len));
    filt_x = reshape(filt_x, n_chan, filt_bin_len, n_filt_bins);
    filt_bin_rms = squeeze(sqrt(mean(filt_x.^2, 2)));
    if isvector(filt_bin_rms), filt_bin_rms = filt_bin_rms(:); end

    raw_log_rms = log10(raw_bin_rms + eps);
    raw_log_drms = log10(raw_diff_rms + eps);
    filt_log_rms = log10(filt_bin_rms + eps);

    raw_log_rms_cells{ww} = raw_log_rms;
    raw_log_drms_cells{ww} = raw_log_drms;
    filt_log_rms_cells{ww} = filt_log_rms;

    raw_log_rms_median_by_window(:, ww) = median(raw_log_rms, 2, 'omitnan');
    raw_log_rms_p95_by_window(:, ww) = prctile(raw_log_rms.', 95).';
    raw_log_drms_median_by_window(:, ww) = median(raw_log_drms, 2, 'omitnan');
    raw_log_drms_p95_by_window(:, ww) = prctile(raw_log_drms.', 95).';

    pooled_raw_log_rms = [pooled_raw_log_rms; raw_log_rms(:)]; %#ok<AGROW>
    pooled_raw_log_drms = [pooled_raw_log_drms; raw_log_drms(:)]; %#ok<AGROW>
  end

  raw_img = [];
  filt_img = [];
  raw_drms_img = [];
  heatmap_tt = [];
  gap = 1;
  n_bins_ref = size(raw_log_rms_cells{1}, 2);
  for ww = 1:n_windows
    this_raw = raw_log_rms_cells{ww};
    this_filt = filt_log_rms_cells{ww};
    this_drms = raw_log_drms_cells{ww};
    raw_img = [raw_img, this_raw]; %#ok<AGROW>
    filt_img = [filt_img, this_filt]; %#ok<AGROW>
    raw_drms_img = [raw_drms_img, this_drms]; %#ok<AGROW>
    heatmap_tt = [heatmap_tt, (0:(size(this_raw, 2) - 1)) * bin_sec + (ww - 1) * (n_bins_ref * bin_sec + gap)]; %#ok<AGROW>
    if ww < n_windows
      pad_cols = round(gap / bin_sec);
      raw_img = [raw_img, nan(n_chan, pad_cols)]; %#ok<AGROW>
      filt_img = [filt_img, nan(n_chan, pad_cols)]; %#ok<AGROW>
      raw_drms_img = [raw_drms_img, nan(n_chan, pad_cols)]; %#ok<AGROW>
      heatmap_tt = [heatmap_tt, heatmap_tt(end) + bin_sec * (1:round(gap / bin_sec))]; %#ok<AGROW>
    end
  end

  rms_clim = [prctile([raw_img(:); filt_img(:)], 5), prctile([raw_img(:); filt_img(:)], 99)];
  if ~all(isfinite(rms_clim)) || rms_clim(1) == rms_clim(2)
    rms_clim = [-4 1];
  end

  raw_rms_thr = median(pooled_raw_log_rms, 'omitnan') + 4 * max(1e-6, 1.4826 * mad(pooled_raw_log_rms, 1));
  raw_drms_thr = median(pooled_raw_log_drms, 'omitnan') + 4 * max(1e-6, 1.4826 * mad(pooled_raw_log_drms, 1));
  raw_rms_active = raw_img > raw_rms_thr;
  raw_drms_active = raw_drms_img > raw_drms_thr;
  active_union = raw_rms_active | raw_drms_active;
  active_count = sum(active_union, 1, 'omitnan');
  is_shared = active_count >= max(2, ceil(0.25 * n_chan));
  is_local = active_count <= 1;

  transient = struct();
  transient.bin_sec = bin_sec;
  transient.raw_log_rms_img = raw_img;
  transient.filt_log_rms_img = filt_img;
  transient.raw_log_drms_img = raw_drms_img;
  transient.heatmap_tt = heatmap_tt;
  transient.rms_clim = rms_clim;
  transient.raw_log_rms_median = median(raw_log_rms_median_by_window, 2, 'omitnan');
  transient.raw_log_rms_p95 = max(raw_log_rms_p95_by_window, [], 2, 'omitnan');
  transient.raw_log_drms_median = median(raw_log_drms_median_by_window, 2, 'omitnan');
  transient.raw_log_drms_p95 = max(raw_log_drms_p95_by_window, [], 2, 'omitnan');
  transient.filt_log_rms_median = cellfun(@(x) median(x, 2, 'omitnan'), filt_log_rms_cells, 'UniformOutput', false);
  transient.filt_log_rms_median = median(cat(2, transient.filt_log_rms_median{:}), 2, 'omitnan');
  transient.filt_log_rms_p95 = cellfun(@(x) prctile(x.', 95).', filt_log_rms_cells, 'UniformOutput', false);
  transient.filt_log_rms_p95 = max(cat(2, transient.filt_log_rms_p95{:}), [], 2, 'omitnan');
  transient.raw_rms_threshold = raw_rms_thr;
  transient.raw_drms_threshold = raw_drms_thr;
  transient.high_rms_fraction = mean(raw_rms_active, 2, 'omitnan');
  transient.high_drms_fraction = mean(raw_drms_active, 2, 'omitnan');
  transient.shared_fraction = mean(active_union & is_shared, 2, 'omitnan');
  transient.local_fraction = mean(active_union & is_local, 2, 'omitnan');
  transient.active_concat = double(active_union);
  transient.raw_clip_fraction_pct = estimate_raw_clip_fraction(raw_windows) * 100;
end

function selected = choose_selected_signals(pair_qc, channel_labels, filt_windows, fs)
  best_original_idx = choose_best_original(pair_qc);
  ca1_anchor_idx = choose_best_region_anchor(pair_qc, channel_labels, "CA1");
  dg_anchor_idx = choose_best_region_anchor(pair_qc, channel_labels, "DG");

  n_windows = numel(filt_windows);
  n_chan = size(filt_windows{1}, 1);
  pair_labels = ["CA1-L-R","DG-L-R","Ent-L-R","CG-L-R","ANT-L-R","Sub-L-R"];

  family_metrics = struct();
  family_signals = struct();
  for ww = 1:n_windows
    x = double(filt_windows{ww});
    x = x - median(x, 2);

    lr = x(1:2:end, :) - x(2:2:end, :);
    car = x - mean(x, 1, 'omitnan');
    ca1_ref = x - x(ca1_anchor_idx, :);
    dg_ref = x - x(dg_anchor_idx, :);

    family_signals.lr{ww} = lr;
    family_signals.car{ww} = car;
    family_signals.ca1_ref{ww} = ca1_ref;
    family_signals.dg_ref{ww} = dg_ref;

    family_metrics.lr{ww} = compute_simple_reference_metrics(lr, fs);
    family_metrics.car{ww} = compute_simple_reference_metrics(car, fs);
    family_metrics.ca1_ref{ww} = compute_simple_reference_metrics(ca1_ref, fs);
    family_metrics.dg_ref{ww} = compute_simple_reference_metrics(dg_ref, fs);
  end

  lr_summary = summarize_reference_family(family_metrics.lr, pair_labels);
  car_summary = summarize_reference_family(family_metrics.car, channel_labels);
  ca1_summary = summarize_reference_family(family_metrics.ca1_ref, channel_labels);
  dg_summary = summarize_reference_family(family_metrics.dg_ref, channel_labels);

  best_lr_idx = lr_summary.best_idx;
  best_car_idx = car_summary.best_idx;
  best_ca1_ref_idx = choose_best_non_anchor(ca1_summary, ca1_anchor_idx, n_chan);
  best_dg_ref_idx = choose_best_non_anchor(dg_summary, dg_anchor_idx, n_chan);

  selected = struct();
  selected.best_original_idx = best_original_idx;
  selected.best_original_label = channel_labels(best_original_idx);
  selected.top2_original_indices = pick_top_originals(pair_qc);
  selected.original_median_transient = max(pair_qc.aggregate.burst_peak_z(best_original_idx), pair_qc.aggregate.diff_burst_peak_z(best_original_idx));
  selected.original_worst_transient = max(max(pair_qc.aggregate.burst_peak_z_by_window(best_original_idx, :), [], 'omitnan'), ...
    max(pair_qc.aggregate.diff_burst_peak_z_by_window(best_original_idx, :), [], 'omitnan'));
  selected.ca1_anchor_idx = ca1_anchor_idx;
  selected.ca1_anchor_label = channel_labels(ca1_anchor_idx);
  selected.dg_anchor_idx = dg_anchor_idx;
  selected.dg_anchor_label = channel_labels(dg_anchor_idx);

  selected.lr_labels = pair_labels;
  selected.lr_summary = lr_summary;
  selected.car_summary = car_summary;
  selected.ca1_ref_summary = ca1_summary;
  selected.dg_ref_summary = dg_summary;

  selected.best_lr_idx = best_lr_idx;
  selected.best_lr_label = pair_labels(best_lr_idx);
  selected.best_lr_median_transient = lr_summary.median_transient(best_lr_idx);
  selected.best_lr_worst_transient = lr_summary.worst_transient(best_lr_idx);
  selected.best_car_idx = best_car_idx;
  selected.best_car_label = channel_labels(best_car_idx);
  selected.best_car_median_transient = car_summary.median_transient(best_car_idx);
  selected.best_car_worst_transient = car_summary.worst_transient(best_car_idx);
  selected.best_ca1_ref_idx = best_ca1_ref_idx;
  selected.best_ca1_ref_label = channel_labels(best_ca1_ref_idx) + " - " + channel_labels(ca1_anchor_idx);
  selected.best_ca1_ref_median_transient = ca1_summary.median_transient(best_ca1_ref_idx);
  selected.best_ca1_ref_worst_transient = ca1_summary.worst_transient(best_ca1_ref_idx);
  selected.best_dg_ref_idx = best_dg_ref_idx;
  selected.best_dg_ref_label = channel_labels(best_dg_ref_idx) + " - " + channel_labels(dg_anchor_idx);
  selected.best_dg_ref_median_transient = dg_summary.median_transient(best_dg_ref_idx);
  selected.best_dg_ref_worst_transient = dg_summary.worst_transient(best_dg_ref_idx);

  selected.family_signals = family_signals;
end

function reference = compute_reference_block_metrics(selected, channel_labels, representative_range, rep_filt, fs)
  x = double(rep_filt);
  x = x - median(x, 2);
  best_orig = x(selected.best_original_idx, :);
  lr = x(1:2:end, :) - x(2:2:end, :);
  car = x - mean(x, 1, 'omitnan');
  ca1_ref = x - x(selected.ca1_anchor_idx, :);
  dg_ref = x - x(selected.dg_anchor_idx, :);

  family_signals = {
    best_orig
    lr(selected.best_lr_idx, :)
    car(selected.best_car_idx, :)
    ca1_ref(selected.best_ca1_ref_idx, :)
    dg_ref(selected.best_dg_ref_idx, :)
  };

  family_metrics = [
    selected.original_median_transient, selected.original_worst_transient
    selected.best_lr_median_transient, selected.best_lr_worst_transient
    selected.best_car_median_transient, selected.best_car_worst_transient
    selected.best_ca1_ref_median_transient, selected.best_ca1_ref_worst_transient
    selected.best_dg_ref_median_transient, selected.best_dg_ref_worst_transient
  ];
  family_names = [
    string(channel_labels(selected.best_original_idx))
    string(selected.best_lr_label)
    string(selected.best_car_label) + " - CAR"
    string(selected.best_ca1_ref_label)
    string(selected.best_dg_ref_label)
  ];

  [freqs, psd_db] = compute_family_psd(family_signals, fs);
  [spec_img, spec_tt, strip_centers] = compute_reference_spectrogram_strips(family_signals, fs);
  family_mat = cell2mat(cellfun(@(s) reshape(s, 1, []), family_signals, 'UniformOutput', false));
  corr_mat = compute_pairwise_corr(family_mat);

  reference = struct();
  reference.range_sec = representative_range;
  reference.family_names = family_names;
  reference.family_signals = family_signals;
  reference.family_psd_freq = freqs;
  reference.family_psd_db = psd_db;
  reference.transient_family_table = family_metrics;
  reference.spec_img = spec_img;
  reference.spec_tt = spec_tt;
  reference.spec_strip_centers = strip_centers;
  reference.corr_mat = corr_mat;
  reference.fs = fs;
end

function idx = choose_best_original(pair_qc)
  if ~isempty(pair_qc.recommendations.recommended_indices)
    idx = pair_qc.recommendations.recommended_indices(1);
  else
    idx = pair_qc.recommendations.ranked_indices(1);
  end
end

function idxs = pick_top_originals(pair_qc)
  ranked = pair_qc.recommendations.ranked_indices(:);
  idxs = ranked(1:min(2, numel(ranked)));
end

function idx = choose_best_region_anchor(pair_qc, channel_labels, region_name)
  region_idx = find(startsWith(channel_labels, region_name));
  [~, order] = sort(pair_qc.aggregate.combined_score(region_idx), 'ascend', 'MissingPlacement', 'last');
  idx = region_idx(order(1));
end

function idx = choose_best_non_anchor(summary, anchor_idx, n_chan)
  order = summary.ranked_idx(:);
  order(order == anchor_idx) = [];
  order = order(order >= 1 & order <= n_chan);
  idx = order(1);
end

function summary = summarize_reference_family(metrics_by_window, labels)
  n_windows = numel(metrics_by_window);
  n_sig = numel(metrics_by_window{1}.labels);
  transient_p95 = nan(n_sig, n_windows);
  transient_max = nan(n_sig, n_windows);
  rms = nan(n_sig, n_windows);
  line60 = nan(n_sig, n_windows);
  for ww = 1:n_windows
    transient_p95(:, ww) = metrics_by_window{ww}.transient_p95(:);
    transient_max(:, ww) = metrics_by_window{ww}.transient_max(:);
    rms(:, ww) = metrics_by_window{ww}.rms(:);
    line60(:, ww) = metrics_by_window{ww}.line60(:);
  end
  score = robust_z(median(transient_p95, 2, 'omitnan')) + ...
    robust_z(max(transient_max, [], 2, 'omitnan')) + ...
    robust_z(abs(log10(median(rms, 2, 'omitnan') + eps) - median(log10(median(rms, 2, 'omitnan') + eps), 'omitnan'))) + ...
    robust_z(median(line60, 2, 'omitnan'));

  [~, ranked_idx] = sort(score, 'ascend', 'MissingPlacement', 'last');
  summary = struct();
  summary.labels = string(labels(:));
  summary.median_transient = median(transient_p95, 2, 'omitnan');
  summary.worst_transient = max(transient_max, [], 2, 'omitnan');
  summary.line60 = median(line60, 2, 'omitnan');
  summary.score = score;
  summary.ranked_idx = ranked_idx;
  summary.best_idx = ranked_idx(1);
end

function metrics = compute_simple_reference_metrics(x, fs)
  if isvector(x)
    x = x(:).';
  end
  n_sig = size(x, 1);
  centered = x - median(x, 2);
  rms = sqrt(mean(centered.^2, 2));
  line60 = compute_line_artifact_score_at_harmonic(centered, fs, 1);

  bin_sec = 0.5;
  bin_len = max(8, round(bin_sec * fs));
  n_bins = floor(size(centered, 2) / bin_len);
  centered = centered(:, 1:(n_bins * bin_len));
  centered = reshape(centered, n_sig, bin_len, n_bins);
  bin_rms = squeeze(sqrt(mean(centered.^2, 2)));
  if isvector(bin_rms), bin_rms = bin_rms(:); end
  dx = diff(centered, 1, 2);
  diff_rms = squeeze(sqrt(mean(dx.^2, 2)));
  if isvector(diff_rms), diff_rms = diff_rms(:); end

  transient_p95 = zeros(n_sig, 1);
  transient_max = zeros(n_sig, 1);
  for ss = 1:n_sig
    z1 = local_robust_z(log10(bin_rms(ss, :) + eps));
    z2 = local_robust_z(log10(diff_rms(ss, :) + eps));
    score = max(z1(:), z2(:));
    transient_p95(ss) = prctile(score, 95);
    transient_max(ss) = max(score);
  end

  metrics = struct();
  metrics.labels = compose("Sig-%02d", 1:n_sig).';
  metrics.rms = rms(:);
  metrics.line60 = line60(:);
  metrics.transient_p95 = transient_p95(:);
  metrics.transient_max = transient_max(:);
end

function plot_rms_heatmap(ax, img, tt, channel_labels, ttl, clim, chan_colors)
  imagesc(ax, tt, 1:size(img, 1), img, clim);
  axis(ax, 'xy');
  colormap(ax, turbo);
  colorbar(ax);
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Concatenated sampled-window time (s)');
  ylabel(ax, 'Channel');
  yticks(ax, 1:numel(channel_labels));
  yticklabels(ax, cellstr(channel_labels));
  for ii = 1:numel(channel_labels)
    text(ax, tt(1), ii, ['  ', char(channel_labels(ii))], 'Color', chan_colors(ii, :), ...
      'Interpreter', 'none', 'FontWeight', 'bold', 'VerticalAlignment', 'middle', 'Clipping', 'on');
  end
end

function plot_absolute_summary(ax, med_vals, hi_vals, channel_labels, chan_colors, ttl, ylab)
  xx = 1:numel(channel_labels);
  hold(ax, 'on');
  plot(ax, xx, med_vals, '-', 'Color', [0.2 0.45 0.85], 'LineWidth', 1.8, 'DisplayName', 'Median');
  plot(ax, xx, hi_vals, '-', 'Color', [0.85 0.25 0.2], 'LineWidth', 1.8, 'DisplayName', 'High / p95');
  for ii = 1:numel(xx)
    scatter(ax, xx(ii), med_vals(ii), 60, chan_colors(ii, :), 'o', 'filled', 'HandleVisibility', 'off');
    scatter(ax, xx(ii), hi_vals(ii), 60, chan_colors(ii, :), 's', 'filled', 'HandleVisibility', 'off');
  end
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Channel');
  ylabel(ax, ylab);
  xticks(ax, xx);
  xticklabels(ax, cellstr(channel_labels));
  xtickangle(ax, 45);
  add_channel_color_strip(ax, chan_colors);
  legend(ax, 'Location', 'best');
end

function plot_transient_fraction_summary(ax, transient, channel_labels, chan_colors)
  xx = 1:numel(channel_labels);
  hold(ax, 'on');
  plot(ax, xx, transient.high_rms_fraction, '-', 'Color', [0.15 0.65 0.25], 'LineWidth', 1.8, 'DisplayName', 'High RMS fraction');
  plot(ax, xx, transient.high_drms_fraction, '-', 'Color', [0.75 0.2 0.7], 'LineWidth', 1.8, 'DisplayName', 'High derivative-RMS fraction');
  plot(ax, xx, transient.shared_fraction, '-', 'Color', [0.9 0.55 0.1], 'LineWidth', 1.4, 'DisplayName', 'Shared-active fraction');
  for ii = 1:numel(xx)
    scatter(ax, xx(ii), transient.high_rms_fraction(ii), 55, chan_colors(ii, :), 'o', 'filled', 'HandleVisibility', 'off');
    scatter(ax, xx(ii), transient.high_drms_fraction(ii), 55, chan_colors(ii, :), 'd', 'filled', 'HandleVisibility', 'off');
  end
  hold(ax, 'off');
  title(ax, 'Transient-support fractions | pooled recording-level thresholds, no per-channel normalization', 'Interpreter', 'none');
  xlabel(ax, 'Channel');
  ylabel(ax, 'Fraction of bins');
  xticks(ax, xx);
  xticklabels(ax, cellstr(channel_labels));
  xtickangle(ax, 45);
  add_channel_color_strip(ax, chan_colors);
  legend(ax, 'Location', 'best');
end

function plot_raw_clipping_summary(ax, transient, channel_labels, chan_colors)
  xx = 1:numel(channel_labels);
  yy = transient.raw_clip_fraction_pct(:);
  hold(ax, 'on');
  plot(ax, xx, yy, '-', 'Color', [0.35 0.35 0.35], 'LineWidth', 1.8, 'DisplayName', 'Estimated clipped fraction');
  for ii = 1:numel(xx)
    scatter(ax, xx(ii), yy(ii), 60, chan_colors(ii, :), 'o', 'filled', 'HandleVisibility', 'off');
  end
  hold(ax, 'off');
  title(ax, 'Raw clipped recording by channel | estimated saturation occupancy across sampled windows', 'Interpreter', 'none');
  xlabel(ax, 'Channel');
  ylabel(ax, 'Clipped samples (%)');
  xticks(ax, xx);
  xticklabels(ax, cellstr(channel_labels));
  xtickangle(ax, 45);
  add_channel_color_strip(ax, chan_colors);
  ylim(ax, [0, 2]);
  grid(ax, 'on');
end

function plot_transient_coincidence_corr(ax, transient, channel_labels)
  active = double(transient.active_concat);
  if isempty(active) || size(active, 2) < 2
    cc = eye(size(active, 1));
  else
    cc = corrcoef(active.', 'Rows', 'pairwise');
  end
  imagesc(ax, cc, [-1 1]);
  axis(ax, 'square');
  colorbar(ax);
  title(ax, 'Transient coincidence correlation | pooled-threshold high-RMS/high-dRMS bin co-occurrence', 'Interpreter', 'none');
  xticks(ax, 1:numel(channel_labels));
  yticks(ax, 1:numel(channel_labels));
  xticklabels(ax, cellstr(channel_labels));
  yticklabels(ax, cellstr(channel_labels));
  xtickangle(ax, 45);
  xlabel(ax, 'Channel');
  ylabel(ax, 'Channel');
end

function draw_transient_summary(ax, pair_qc, selected, representative_range, transient)
  display_labels = get_display_channel_labels_2024a(numel(pair_qc.channel_labels));
  [~, worst_idx] = max(transient.raw_log_rms_p95);
  [~, worst_diff_idx] = max(transient.raw_log_drms_p95);
  draw_note_tile(ax, {
    'Figure 2'
    sprintf('Representative sampled minute: %.0f-%.0f s', representative_range(1), representative_range(2))
    sprintf('Best original channel: %s', selected.best_original_label)
    sprintf('Highest raw RMS channel: %s', display_labels(worst_idx))
    sprintf('Highest raw derivative-RMS channel: %s', display_labels(worst_diff_idx))
    sprintf('Global raw RMS threshold: %.3f log10 units', transient.raw_rms_threshold)
    sprintf('Global raw dRMS threshold: %.3f log10 units', transient.raw_drms_threshold)
    sprintf('QC recommended originals: %s', strjoin(cellstr(pair_qc.recommendations.recommended_channels), ', '))
  });
end

function plot_reference_psd(ax, reference, family_colors, family_names)
  hold(ax, 'on');
  for ii = 1:size(reference.family_psd_db, 2)
    plot(ax, reference.family_psd_freq, reference.family_psd_db(:, ii), ...
      'Color', family_colors(ii, :), 'LineWidth', 1.9, ...
      'DisplayName', sprintf('%s | %s', family_names(ii), reference.family_names(ii)));
  end
  hold(ax, 'off');
  xlim(ax, [0 min(160, max(reference.family_psd_freq))]);
  grid(ax, 'on');
  title(ax, 'Reference family PSD comparison | representative filtered 1 min', 'Interpreter', 'none');
  xlabel(ax, 'Frequency (Hz)');
  ylabel(ax, 'Welch PSD (dB)');
  legend(ax, 'Location', 'best');
end

function plot_reference_transient_summary(ax, reference, family_colors, family_names)
  xx = 1:numel(family_names);
  medv = reference.transient_family_table(:, 1);
  worstv = reference.transient_family_table(:, 2);
  hold(ax, 'on');
  plot(ax, xx, medv, '-', 'Color', [0.2 0.45 0.85], 'LineWidth', 1.8, 'DisplayName', 'Median p95');
  plot(ax, xx, worstv, '-', 'Color', [0.85 0.25 0.2], 'LineWidth', 1.8, 'DisplayName', 'Worst max');
  for ii = 1:numel(xx)
    scatter(ax, xx(ii), medv(ii), 80, family_colors(ii, :), 'o', 'filled', 'HandleVisibility', 'off');
    scatter(ax, xx(ii), worstv(ii), 80, family_colors(ii, :), 's', 'filled', 'HandleVisibility', 'off');
  end
  hold(ax, 'off');
  title(ax, 'Reference family transient summary | representative family selections', 'Interpreter', 'none');
  xlabel(ax, 'Signal family');
  ylabel(ax, 'Transient score');
  xticks(ax, xx);
  xticklabels(ax, cellstr(family_names));
  xtickangle(ax, 25);
  legend(ax, 'Location', 'best');
end

function plot_reference_family_corr(ax, reference, family_names)
  imagesc(ax, reference.corr_mat, [-1 1]);
  axis(ax, 'square');
  colorbar(ax);
  title(ax, 'Reference family correlation | representative filtered 1 min', 'Interpreter', 'none');
  xticks(ax, 1:numel(family_names));
  yticks(ax, 1:numel(family_names));
  xticklabels(ax, cellstr(family_names));
  yticklabels(ax, cellstr(family_names));
  xtickangle(ax, 35);
  xlabel(ax, 'Family');
  ylabel(ax, 'Family');
end

function plot_reference_family_traces(ax, reference, family_colors, family_names)
  sigs = reference.family_signals;
  n_sig = numel(sigs);
  n_samp = numel(sigs{1});
  tt = (0:(n_samp - 1)) / reference.fs;
  stride = max(1, ceil(n_samp / 16000));
  idx = 1:stride:n_samp;
  tt = tt(idx);

  spacing_scale = 0;
  for ii = 1:n_sig
    x = sigs{ii};
    x = x(:).' - median(x(:), 'omitnan');
    sigs{ii} = x(idx);
    spacing_scale = max(spacing_scale, prctile(abs(x), 90));
  end
  spacing_scale = max(spacing_scale, 1e-6);
  clip_lim = 2.5 * spacing_scale;
  spacing = 7 * spacing_scale;

  hold(ax, 'on');
  for ii = 1:n_sig
    x = max(min(sigs{ii}, clip_lim), -clip_lim);
    y = x + (n_sig - ii) * spacing;
    plot(ax, tt, y, 'Color', family_colors(ii, :), 'LineWidth', 1.1);
  end
  hold(ax, 'off');
  title(ax, 'Reference family traces | representative filtered 1 min', 'Interpreter', 'none');
  xlabel(ax, 'Time (s)');
  ylabel(ax, 'Family');
  yticks((0:(n_sig - 1)) * spacing);
  yticklabels(cellstr(flip(family_names)));
  ylim(ax, [-clip_lim, (n_sig - 1) * spacing + clip_lim]);
  grid(ax, 'on');
end

function plot_reference_spectrogram_strips(ax, reference, family_colors, family_names)
  imagesc(ax, reference.spec_tt, 1:size(reference.spec_img, 1), reference.spec_img);
  axis(ax, 'xy');
  colormap(ax, turbo);
  colorbar(ax);
  title(ax, 'Reference family spectrograms | filtered representative 1 min | display-downsampled', 'Interpreter', 'none');
  xlabel(ax, 'Time (s)');
  ylabel(ax, 'Signal');
  yticks(ax, reference.spec_strip_centers);
  yticks(ax, reference.spec_strip_centers);
  yticklabels(ax, cellstr(family_names));
  for ii = 1:numel(family_names)
    text(ax, reference.spec_tt(1), reference.spec_strip_centers(ii), ['  ', char(family_names(ii))], ...
      'Color', family_colors(ii, :), 'Interpreter', 'none', 'FontWeight', 'bold', ...
      'VerticalAlignment', 'middle', 'Clipping', 'on');
  end
end

function draw_selection_summary(ax, pair_qc, selected, representative_range)
  display_labels = get_display_channel_labels_2024a(12);
  top2_labels = display_labels(selected.top2_original_indices);
  lines = {
    'Selection summary'
    sprintf('Representative sampled minute: %.0f-%.0f s', representative_range(1), representative_range(2))
    sprintf('Best original: %s', selected.best_original_label)
    sprintf('Top 2 originals: %s', strjoin(cellstr(top2_labels), ', '))
    sprintf('Best L-R: %s', selected.best_lr_label)
    sprintf('Best CAR: %s', selected.best_car_label)
    sprintf('CA1 anchor: %s', selected.ca1_anchor_label)
    sprintf('DG anchor: %s', selected.dg_anchor_label)
    sprintf('Best CA1-ref: %s', selected.best_ca1_ref_label)
    sprintf('Best DG-ref: %s', selected.best_dg_ref_label)
    sprintf('QC recommended originals: %s', strjoin(cellstr(pair_qc.recommendations.recommended_channels), ', '))
  };
  cla(ax);
  axis(ax, 'off');
  for ii = 1:numel(lines)
    text(ax, 0.03, 0.96 - (ii - 1) * 0.085, lines{ii}, 'Units', 'normalized', ...
      'Interpreter', 'none', 'VerticalAlignment', 'top', 'FontSize', 10);
  end
end

function [freqs, psd_db] = compute_family_psd(family_signals, fs)
  psd_db = [];
  freqs = [];
  for ii = 1:numel(family_signals)
    [pxx, freqs] = pwelch(double(family_signals{ii}(:) - median(family_signals{ii}(:))), min(2^14, 2^floor(log2(numel(family_signals{ii})))), [], [], fs);
    psd_db(:, ii) = 10 * log10(pxx + eps); %#ok<AGROW>
  end
end

function [spec_img, tt, strip_centers] = compute_reference_spectrogram_strips(family_signals, fs)
  n_sig = numel(family_signals);
  small = cell(n_sig, 1);
  fs_small = fs;
  for ii = 1:n_sig
    [small{ii}, fs_small] = downsample_for_display_spectrogram(family_signals{ii}, fs, 256);
  end
  max_hz = min(80, fs_small / 2 - 1);
  gap = 3;
  strips = cell(n_sig, 1);
  tt = [];
  for ii = 1:n_sig
    [strips{ii}, ~, tt] = compute_one_channel_spectrogram(small{ii}, fs_small, max_hz);
  end
  all_vals = [];
  for ii = 1:n_sig
    vv = strips{ii}(isfinite(strips{ii}));
    all_vals = [all_vals; vv(:)]; %#ok<AGROW>
  end
  clim = [prctile(all_vals, 10), prctile(all_vals, 98)];
  if ~all(isfinite(clim)) || clim(1) == clim(2)
    clim = [-80 -20];
  end

  n_f = size(strips{1}, 1);
  n_t = size(strips{1}, 2);
  total_rows = n_sig * n_f + (n_sig - 1) * gap;
  spec_img = nan(total_rows, n_t);
  strip_centers = nan(n_sig, 1);
  row0 = 1;
  for ii = 1:n_sig
    rows = row0:(row0 + n_f - 1);
    spec_img(rows, :) = min(max(strips{ii}, clim(1)), clim(2));
    strip_centers(ii) = mean(rows);
    row0 = row0 + n_f + gap;
  end
end

function [Sdb, ff_hz, tt] = compute_one_channel_spectrogram(x, fs, max_hz)
  nwin = max(64, round(0.75 * fs));
  noverlap = round(0.85 * nwin);
  nfft = max(256, 2^nextpow2(nwin));
  [S, F, T] = spectrogram(double(x(:) - median(x(:))), nwin, noverlap, nfft, fs, 'yaxis');
  keep = F <= max_hz;
  ff_hz = F(keep);
  tt = T;
  Sdb = 10 * log10(abs(S(keep, :)).^2 + eps);
end

function [eeg_small, fs_small] = downsample_for_display_spectrogram(eeg, fs, target_fs)
  stride = max(1, round(fs / target_fs));
  eeg_small = eeg(1:stride:end);
  fs_small = fs / stride;
end

function [trace_eeg, trace_tt] = extract_center_trace_segment(eeg, fs, seg_sec)
  n_samp = size(eeg, 2);
  seg_len = min(n_samp, max(1, round(seg_sec * fs)));
  start_idx = max(1, floor((n_samp - seg_len) / 2) + 1);
  idx = start_idx:(start_idx + seg_len - 1);
  stride = max(1, ceil(numel(idx) / 12000));
  idx = idx(1:stride:end);
  trace_eeg = eeg(:, idx);
  trace_tt = ((idx - idx(1)) / fs).';
end

function [trace_eeg, trace_tt] = concatenate_trace_windows(windows, fs, gap_sec, max_points)
  if nargin < 3 || isempty(gap_sec)
    gap_sec = 1.0;
  end
  if nargin < 4 || isempty(max_points)
    max_points = 36000;
  end

  n_windows = numel(windows);
  n_chan = size(windows{1}, 1);
  n_total = 0;
  for ww = 1:n_windows
    n_total = n_total + size(windows{ww}, 2);
  end
  stride = max(1, ceil(n_total / max_points));
  gap_pts = max(1, round(gap_sec * fs / stride));

  trace_eeg = nan(n_chan, 0);
  trace_tt = [];
  t0 = 0;
  for ww = 1:n_windows
    x = windows{ww}(:, 1:stride:end);
    n_samp = size(x, 2);
    tt = t0 + (0:(n_samp - 1)) / (fs / stride);
    trace_eeg = [trace_eeg, x]; %#ok<AGROW>
    trace_tt = [trace_tt, tt]; %#ok<AGROW>
    if ww < n_windows
      trace_eeg = [trace_eeg, nan(n_chan, gap_pts)]; %#ok<AGROW>
      gap_tt = tt(end) + (1:gap_pts) / (fs / stride);
      trace_tt = [trace_tt, gap_tt]; %#ok<AGROW>
      t0 = gap_tt(end);
    end
  end
  trace_tt = trace_tt(:);
end

function plot_stacked_trace_panel(ax, tt, eeg, channel_labels, chan_colors, ttl)
  centered = eeg - median(eeg, 2, 'omitnan');
  finite_vals = abs(centered(isfinite(centered)));
  display_scale = prctile(finite_vals, 90);
  if ~isfinite(display_scale) || display_scale <= 0
    display_scale = 1;
  end
  clip_lim = 2.5 * display_scale;
  clipped = max(min(centered, clip_lim), -clip_lim);
  spacing = 7 * display_scale;
  hold(ax, 'on');
  n_chan = size(clipped, 1);
  for cc = 1:n_chan
    y = clipped(cc, :) + (n_chan - cc) * spacing;
    plot(ax, tt, y, 'Color', chan_colors(cc, :), 'LineWidth', 1.0);
  end
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (s)');
  ylabel(ax, 'Channel');
  yticks(ax, (0:(n_chan - 1)) * spacing);
  yticklabels(ax, cellstr(flip(channel_labels)));
  ylim(ax, [-clip_lim, (n_chan - 1) * spacing + clip_lim]);
  grid(ax, 'on');
end

function draw_note_tile(ax, lines)
  cla(ax);
  axis(ax, 'off');
  x = 0.04;
  y = 0.92;
  dy = 0.13;
  for ii = 1:numel(lines)
    text(ax, x, y - (ii - 1) * dy, lines{ii}, 'Units', 'normalized', ...
      'Interpreter', 'none', 'FontSize', 10, 'VerticalAlignment', 'top');
  end
end

function add_channel_color_strip(ax, chan_colors)
  yl = ylim(ax);
  dy = yl(2) - yl(1);
  ydot = yl(1) - 0.07 * dy;
  ylim(ax, [yl(1) - 0.14 * dy, yl(2)]);
  hold(ax, 'on');
  for cc = 1:size(chan_colors, 1)
    scatter(ax, cc, ydot, 42, chan_colors(cc, :), 'filled', 'HandleVisibility', 'off');
  end
  hold(ax, 'off');
end

function colors = paired_region_colors(n_chan)
  base = hsv(6);
  colors = zeros(n_chan, 3);
  colors(1:2:end, :) = base;
  colors(2:2:end, :) = max(0, 0.85 * base);
end

function store_qc = find_store_qc(qc, store_name)
  store_qc = [];
  for ii = 1:numel(qc.store_results)
    if qc.store_results{ii}.store_name == store_name
      store_qc = qc.store_results{ii};
      return
    end
  end
end

function [eeg, fs] = load_store_window(blkdir, thead, store_name, time_range)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(time_range);
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  eeg = double(tdat.streams.(store_name).data);
  fs = double(tdat.streams.(store_name).fs);
end

function vals = compute_line_artifact_score_at_harmonic(eeg, fs, harmonic_num)
  n_chan = size(eeg, 1);
  vals = nan(n_chan, 1);
  [f0_hz, ~, ~] = sunlab.eeg.find_linenoiseF0(eeg, fs, 60);
  if isempty(f0_hz) || ~isfinite(f0_hz)
    f0_hz = 60;
  end
  target_hz = f0_hz * harmonic_num;
  for cc = 1:n_chan
    [pxx, ff_hz] = pwelch(double(eeg(cc, :) - median(eeg(cc, :))), min(2^14, 2^floor(log2(size(eeg, 2)))), [], [], fs);
    line_mask = abs(ff_hz - target_hz) <= 1;
    flank_mask = abs(ff_hz - target_hz) <= 4 & ~line_mask;
    vals(cc) = 10 * log10((sum(pxx(line_mask)) + eps) / (sum(pxx(flank_mask)) + eps));
  end
end

function corr_mat = compute_pairwise_corr(x)
  x = double(x);
  decim = max(1, floor(size(x, 2) / 5000));
  x = x(:, 1:decim:end);
  corr_mat = corrcoef(x.', 'Rows', 'pairwise');
end

function z = robust_z(x)
  x = double(x(:));
  medx = median(x, 'omitnan');
  madx = mad(x, 1);
  scale = max(1e-6, 1.4826 * madx);
  z = (x - medx) ./ scale;
end

function z = local_robust_z(x)
  x = double(x(:));
  medx = median(x, 'omitnan');
  madx = mad(x, 1);
  scale = max(1e-6, 1.4826 * madx);
  z = (x - medx) ./ scale;
end

function frac = estimate_raw_clip_fraction(raw_windows)
  n_chan = size(raw_windows{1}, 1);
  mins = inf(n_chan, 1);
  maxs = -inf(n_chan, 1);
  total_counts = zeros(n_chan, 1);

  for ww = 1:numel(raw_windows)
    x = double(raw_windows{ww});
    mins = min(mins, min(x, [], 2));
    maxs = max(maxs, max(x, [], 2));
    total_counts = total_counts + size(x, 2);
  end

  frac = zeros(n_chan, 1);
  edge_counts = zeros(n_chan, 1);
  for ww = 1:numel(raw_windows)
    x = double(raw_windows{ww});
    min_tol = max(1e-12, 16 * eps(max(abs(mins), 1e-12)));
    max_tol = max(1e-12, 16 * eps(max(abs(maxs), 1e-12)));
    at_min = abs(x - mins) <= min_tol;
    at_max = abs(x - maxs) <= max_tol;
    edge_counts = edge_counts + sum(at_min | at_max, 2);
  end

  valid = total_counts > 0;
  frac(valid) = edge_counts(valid) ./ total_counts(valid);
end

function safe_close(fig)
  if ~isempty(fig) && isgraphics(fig)
    close(fig);
  end
end

function print_outputs(outputs)
  if outputs.mode == "reference"
    fprintf('Rendered QC dashboard v3 for %s\n', outputs.block_name);
  elseif outputs.mode == "transient2b"
    fprintf('Rendered QC dashboard v2b for %s\n', outputs.block_name);
  else
    fprintf('Rendered QC dashboard v2 for %s\n', outputs.block_name);
  end
  for ii = 1:numel(outputs.png_paths)
    fprintf('- %s\n', outputs.png_paths(ii));
  end
end
