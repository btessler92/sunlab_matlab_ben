function outputs = render_raw_filtered_psd_qc_figures_2024a(block_name, qc_mat_path, window_index, pair_names, mode, blkdir_override)
% Render simpler PSD-first QC figures for raw vs filtered channel pairs.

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
    mode = "normal";
  end
  if nargin < 6
    blkdir_override = [];
  end
  mode = string(mode);
  window_index = max(1, min(size(qc.windows_sec, 1), round(window_index)));

  repo_root = configure_headless_2024a();
  if ~isempty(blkdir_override)
    blkdir = char(string(blkdir_override));
  else
    blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  end
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);

  time_range = qc.windows_sec(window_index, :).';
  out_root = '/Users/benjamin/Downloads';

  outputs = struct();
  outputs.block_name = string(block_name);
  outputs.window_index = window_index;
  outputs.time_range_sec = time_range(:).';
  outputs.pair_pngs = strings(1, numel(pair_names));
  outputs.pair_timings = cell(1, numel(pair_names));
  outputs.pair_export_benchmarks = cell(1, numel(pair_names));

  for ii = 1:numel(pair_names)
    pair_out = render_pair_figure(blkdir, thead, qc, pair_names(ii), time_range, out_root, mode);
    outputs.pair_pngs(ii) = pair_out.png_path;
    outputs.pair_timings{ii} = pair_out.timings;
    if isfield(pair_out, 'export_benchmarks')
      outputs.pair_export_benchmarks{ii} = pair_out.export_benchmarks;
    end
  end

  print_outputs(outputs);
end

function pair_out = render_pair_figure(blkdir, thead, qc, pair_name, time_range, out_root, mode)
  raw_store = "Raw" + pair_name;
  eeg_store = "EEG" + pair_name;
  n_chan = 12;
  win_sec = time_range(2) - time_range(1);
  channel_labels = get_display_channel_labels_2024a(n_chan);
  region_base_colors = get_region_phase_colors();
  region_colors = zeros(n_chan, 3);
  region_colors(1:2:end, :) = region_base_colors;
  region_colors(2:2:end, :) = max(0, 0.85 * region_base_colors);
  side_styles = repmat({'-'}, n_chan, 1);

  t_stage = tic;
  [raw_eeg, raw_fs] = load_store_window(blkdir, thead, char(raw_store), time_range);
  [filt_eeg, filt_fs] = load_store_window(blkdir, thead, char(eeg_store), time_range);
  load_rep_sec = toc(t_stage);

  t_stage = tic;
  [agg_ff_hz, agg_raw_mean_db, agg_raw_sem_db] = compute_aggregate_raw_psd(blkdir, thead, char(raw_store), qc.windows_sec);
  aggregate_psd_sec = toc(t_stage);

  t_stage = tic;
  trace_segment_sec = min(60, time_range(2) - time_range(1));
  [trace_eeg, trace_tt] = extract_center_trace_segment(raw_eeg, raw_fs, trace_segment_sec);
  [raw_line60, line60_hz] = compute_line_artifact_score_at_harmonic(raw_eeg, raw_fs, 1);
  [raw_line120, line120_hz] = compute_line_artifact_score_at_harmonic(raw_eeg, raw_fs, 2);
  raw_peak60_db = compute_absolute_psd_peak_at_harmonic(raw_eeg, raw_fs, 1);
  raw_broadband = compute_band_power_by_channel(raw_eeg, raw_fs, [1 min(200, raw_fs/2 - 1)]);
  filt_broadband = compute_band_power_by_channel(filt_eeg, filt_fs, [1 min(200, filt_fs/2 - 1)]);
  raw_rms = compute_rms_by_channel(raw_eeg);
  filt_rms = compute_rms_by_channel(filt_eeg);
  filt_corr = compute_pairwise_corr(filt_eeg);
  metrics_compute_sec = toc(t_stage);

  store_qc = find_store_qc(qc, eeg_store);
  rec_idx = [];
  drop_idx = [];
  if ~isempty(store_qc)
    rec_idx = store_qc.recommendations.recommended_indices(:).';
    drop_idx = find(store_qc.recommendations.drop_mask(:));
  end

  t_stage = tic;
  fig = figure('Visible', 'off', 'Position', [100 60 2000 1980]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 5, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

  ax = nexttile(tl, [2 2]);
  plot_aggregate_raw_psd(ax, agg_ff_hz, agg_raw_mean_db, agg_raw_sem_db, region_colors, side_styles, 160);
  title(ax, sprintf('%s aggregate PSD | mean across %d sampled QC windows (%.0f s median/window) | Left=base hue Right=darker pair', ...
    raw_store, size(qc.windows_sec, 1), median(qc.windows_sec(:, 2) - qc.windows_sec(:, 1))), 'Interpreter', 'none');
  xlabel(ax, 'Frequency (Hz)');
  ylabel(ax, 'Mean Welch PSD across sampled windows (dB)');

  ax = nexttile(tl);
  draw_channel_legend(ax, channel_labels, region_colors, rec_idx, drop_idx, side_styles);

  ax = nexttile(tl);
  plot_two_channel_summary(ax, raw_broadband, filt_broadband, rec_idx, drop_idx, region_colors, ...
    char(raw_store), char(eeg_store), ...
    sprintf('Broadband power by channel | Welch PSD integrated 1-%.0f Hz', min(200, filt_fs/2 - 1)), ...
    'Band power (dB)');

  ax = nexttile(tl);
  plot_raw_harmonic_summary(ax, raw_line60, raw_line120, rec_idx, drop_idx, region_colors, ...
    sprintf('%s line-noise power by channel | raw only | %.0f Hz and %.0f Hz peak-minus-flank scores', ...
    raw_store, line60_hz, line120_hz), ...
    'Peak / flank power (dB)');

  ax = nexttile(tl);
  plot_two_channel_summary(ax, raw_rms, filt_rms, rec_idx, drop_idx, region_colors, ...
    char(raw_store), char(eeg_store), 'RMS by channel | sampled window after median-centering', 'RMS amplitude');

  [spec_img, spec_tt, spec_centers] = compute_channel_spectrogram_strips(filt_eeg, filt_fs, channel_labels);
  ax = nexttile(tl);
  plot_single_channel_summary(ax, raw_peak60_db, rec_idx, drop_idx, region_colors, ...
    sprintf('%s 60 Hz peak PSD by channel | raw only | absolute Welch PSD peak near %.0f Hz', raw_store, line60_hz), ...
    'Peak PSD (dB)', [0.9 0.35 0.15], sprintf('Raw %.0f Hz peak', line60_hz));

  ax = nexttile(tl, [1 2]);
  plot_stacked_trace_panel(ax, trace_tt, trace_eeg, channel_labels, region_colors, ...
    sprintf('%s stacked traces | centered %.0f s sample | common y-scale across channels | clipped extreme spikes', ...
    raw_store, trace_tt(end) - trace_tt(1)));

  ax = nexttile(tl);
  draw_note_tile(ax, {
    'QC dashboard v1'
    'Line-noise tile now uses raw only'
    sprintf('Two overlaid lines: %.0f Hz and %.0f Hz', line60_hz, line120_hz)
    'Spectrogram tile uses filtered EEG'
    '1 minute sampled QC window'
    'Display-downsampled before spectrogram'
  });

  ax = nexttile(tl, [1 2]);
  plot_channel_spectrogram_strips(ax, spec_img, spec_tt, spec_centers, channel_labels, region_colors, ...
    sprintf('%s stacked spectrogram strips | 1 min filtered sample | display-downsampled before spectrogram', eeg_store));

  ax = nexttile(tl);
  imagesc(ax, filt_corr, [-1 1]);
  axis(ax, 'square');
  colorbar(ax);
  title(ax, sprintf('%s cross-correlation | filtered sampled window | channel-by-channel Pearson r', eeg_store), 'Interpreter', 'none');
  xticks(ax, 1:n_chan);
  yticks(ax, 1:n_chan);
  xticklabels(ax, cellstr(channel_labels));
  yticklabels(ax, cellstr(channel_labels));
  xtickangle(ax, 45);
  xlabel(ax, 'Channel');
  ylabel(ax, 'Channel');
  add_channel_color_strip(ax, region_colors);

  sgtitle(fig, sprintf('%s | %s vs %s | QC dashboard v1 | representative sampled QC window %.0f-%.0f s (%.0f s total)', ...
    qc.block_name, raw_store, eeg_store, time_range(1), time_range(2), win_sec), ...
    'Interpreter', 'none');
  render_sec = toc(t_stage);

  organized_dir = get_qc_dashboard_output_dir_2024a(qc.block_name, eeg_store);
  organized_png = fullfile(organized_dir, 'figure_1_qc_dashboard_v1.png');
  if mode == "benchmark_exports"
    [export_sec, export_benchmarks] = benchmark_png_exports(fig, out_root, qc, raw_store, eeg_store);
    png_path = fullfile(out_root, sprintf('qc_dashboard_v1_%s_%s_%s.png', char(qc.block_name), char(raw_store), char(eeg_store)));
  else
    export_tic = tic;
    exportgraphics(fig, organized_png, 'Resolution', 110);
    export_sec = toc(export_tic);
    export_benchmarks = struct([]);
    png_path = organized_png;
  end
  render_export_sec = render_sec + export_sec;

  pair_out = struct();
  pair_out.png_path = string(png_path);
  pair_out.organized_png = string(organized_png);
  pair_out.export_benchmarks = export_benchmarks;
  pair_out.timings = struct( ...
    'load_representative_sec', load_rep_sec, ...
    'aggregate_psd_sec', aggregate_psd_sec, ...
    'metrics_compute_sec', metrics_compute_sec, ...
    'render_sec', render_sec, ...
    'png_export_sec', export_sec, ...
    'render_export_sec', render_export_sec, ...
    'total_pair_render_sec', load_rep_sec + aggregate_psd_sec + metrics_compute_sec + render_export_sec);
end

function [total_export_sec, results] = benchmark_png_exports(fig, out_root, qc, raw_store, eeg_store)
  bench_dir = fullfile(out_root, sprintf('bench_export_%s_%s_%s', char(qc.block_name), char(raw_store), char(eeg_store)));
  if ~isfolder(bench_dir)
    mkdir(bench_dir);
  end

  methods = { ...
    struct('name', 'exportgraphics_r170', 'fn', @(p) exportgraphics(fig, p, 'Resolution', 170)), ...
    struct('name', 'exportgraphics_r140', 'fn', @(p) exportgraphics(fig, p, 'Resolution', 140)), ...
    struct('name', 'exportgraphics_r110', 'fn', @(p) exportgraphics(fig, p, 'Resolution', 110)), ...
    struct('name', 'exportgraphics_r85',  'fn', @(p) exportgraphics(fig, p, 'Resolution', 85)), ...
    struct('name', 'print_r170',          'fn', @(p) print(fig, p, '-dpng', '-r170')), ...
    struct('name', 'print_r110',          'fn', @(p) print(fig, p, '-dpng', '-r110')), ...
    struct('name', 'saveas_png',          'fn', @(p) saveas(fig, p)) ...
  };

  results = repmat(struct('name', "", 'sec', NaN, 'bytes', NaN, 'path', ""), 1, numel(methods));
  total_tic = tic;
  for ii = 1:numel(methods)
    png_path = fullfile(bench_dir, sprintf('%s.png', methods{ii}.name));
    if isfile(png_path)
      delete(png_path);
    end
    t_export = tic;
    methods{ii}.fn(png_path);
    elapsed = toc(t_export);
    info = dir(png_path);
    results(ii).name = string(methods{ii}.name);
    results(ii).sec = elapsed;
    results(ii).bytes = info.bytes;
    results(ii).path = string(png_path);
  end
  total_export_sec = toc(total_tic);
end

function export_bottom_row_figure(out_root, qc, raw_store, eeg_store, trace_tt, trace_eeg, rec_idx, drop_idx, filt_corr, region_colors, channel_labels)
  bottom_path = fullfile(out_root, sprintf('psd_qc_pair_%s_%s_%s_bottomrow.png', ...
    char(qc.block_name), char(raw_store), char(eeg_store)));
  fig2 = figure('Visible', 'off', 'Position', [100 100 2200 650]);
  cleanup = onCleanup(@() safe_close(fig2));
  tl2 = tiledlayout(fig2, 1, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

  ax = nexttile(tl2, [1 2]);
  plot_stacked_trace_panel(ax, trace_tt, trace_eeg, channel_labels, region_colors, ...
    sprintf('%s stacked traces | centered 2 min sample | common y-scale across channels | clipped extreme spikes', raw_store));

  ax = nexttile(tl2);
  imagesc(ax, filt_corr, [-1 1]);
  axis(ax, 'square');
  colorbar(ax);
  title(ax, sprintf('%s cross-correlation | filtered sampled window | channel-by-channel Pearson r', eeg_store), 'Interpreter', 'none');
  xticks(ax, 1:size(filt_corr,1));
  yticks(ax, 1:size(filt_corr,1));
  plot_labels = channel_labels(1:size(filt_corr,1));
  xticklabels(ax, cellstr(plot_labels));
  yticklabels(ax, cellstr(plot_labels));
  xtickangle(ax, 45);
  xlabel(ax, 'Channel');
  ylabel(ax, 'Channel');
  add_channel_color_strip(ax, region_colors);

  sgtitle(fig2, sprintf('%s | %s vs %s | bottom-row QC detail from representative sampled window', qc.block_name, raw_store, eeg_store), ...
    'Interpreter', 'none');
  exportgraphics(fig2, bottom_path, 'Resolution', 220);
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

function plot_psd_overlay(ax, ff, pxx_db, rec_idx, drop_idx, xlims, chan_colors)
  hold(ax, 'on');
  n_chan = size(pxx_db, 2);
  for cc = 1:n_chan
    clr = chan_colors(cc, :);
    lw = 1;
    ls = '-';
    if ismember(cc, rec_idx)
      lw = 2.2;
    elseif ismember(cc, drop_idx)
      lw = 2.0;
      ls = ':';
    end
    plot(ax, ff, pxx_db(:, cc), 'Color', clr, 'LineWidth', lw, 'LineStyle', ls);
  end
  hold(ax, 'off');
  xlim(ax, xlims);
end

function plot_two_channel_summary(ax, raw_vals, filt_vals, rec_idx, drop_idx, chan_colors, raw_label, filt_label, ttl, ylab)
  hold(ax, 'on');
  xx = 1:numel(raw_vals);
  plot(ax, xx, raw_vals, '-', 'LineWidth', 1.5, 'Color', [0.75 0.25 0.25], 'DisplayName', raw_label);
  plot(ax, xx, filt_vals, '-', 'LineWidth', 1.8, 'Color', [0.2 0.4 0.8], 'DisplayName', filt_label);
  for cc = 1:numel(xx)
    scatter(ax, xx(cc), raw_vals(cc), 48, chan_colors(cc, :), 's', ...
      'filled', 'MarkerFaceAlpha', 0.85, 'MarkerEdgeColor', [0.2 0.2 0.2], ...
      'HandleVisibility', 'off');
    scatter(ax, xx(cc), filt_vals(cc), 56, chan_colors(cc, :), 'o', ...
      'filled', 'MarkerEdgeColor', [0 0 0], 'LineWidth', 0.8, ...
      'HandleVisibility', 'off');
  end
  if ~isempty(rec_idx)
    scatter(ax, rec_idx, filt_vals(rec_idx), 135, [0.1 0.7 0.1], 'o', ...
      'LineWidth', 2, 'DisplayName', 'Recommended');
  end
  if ~isempty(drop_idx)
    scatter(ax, drop_idx, filt_vals(drop_idx), 105, [0.85 0.2 0.2], 'x', ...
      'LineWidth', 2, 'DisplayName', 'Drop');
  end
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Channel');
  ylabel(ax, ylab);
  xticks(ax, 1:numel(raw_vals));
  xticklabels(ax, cellstr(get_display_channel_labels_2024a(numel(raw_vals))));
  xtickangle(ax, 45);
  add_channel_color_strip(ax, chan_colors);
  legend(ax, 'Location', 'best');
end

function plot_raw_harmonic_summary(ax, vals_60, vals_120, rec_idx, drop_idx, chan_colors, ttl, ylab)
  hold(ax, 'on');
  xx = 1:numel(vals_60);
  plot(ax, xx, vals_60, '-', 'LineWidth', 1.9, 'Color', [0.85 0.35 0.2], 'DisplayName', 'Raw 60 Hz');
  plot(ax, xx, vals_120, '-', 'LineWidth', 1.9, 'Color', [0.55 0.15 0.75], 'DisplayName', 'Raw 120 Hz');
  for cc = 1:numel(xx)
    scatter(ax, xx(cc), vals_60(cc), 54, chan_colors(cc, :), 's', ...
      'filled', 'MarkerFaceAlpha', 0.9, 'MarkerEdgeColor', [0.15 0.15 0.15], ...
      'HandleVisibility', 'off');
    scatter(ax, xx(cc), vals_120(cc), 54, chan_colors(cc, :), 'd', ...
      'filled', 'MarkerFaceAlpha', 0.9, 'MarkerEdgeColor', [0.15 0.15 0.15], ...
      'HandleVisibility', 'off');
  end
  if ~isempty(rec_idx)
    scatter(ax, rec_idx, vals_60(rec_idx), 135, [0.1 0.7 0.1], 'o', ...
      'LineWidth', 2, 'DisplayName', 'Recommended');
  end
  if ~isempty(drop_idx)
    scatter(ax, drop_idx, vals_60(drop_idx), 105, [0.85 0.2 0.2], 'x', ...
      'LineWidth', 2, 'DisplayName', 'Drop');
  end
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Channel');
  ylabel(ax, ylab);
  xticks(ax, 1:numel(vals_60));
  xticklabels(ax, cellstr(get_display_channel_labels_2024a(numel(vals_60))));
  xtickangle(ax, 45);
  add_channel_color_strip(ax, chan_colors);
  legend(ax, 'Location', 'best');
end

function plot_single_channel_summary(ax, vals, rec_idx, drop_idx, chan_colors, ttl, ylab, line_color, line_label)
  hold(ax, 'on');
  xx = 1:numel(vals);
  plot(ax, xx, vals, '-', 'LineWidth', 1.9, 'Color', line_color, 'DisplayName', line_label);
  for cc = 1:numel(xx)
    scatter(ax, xx(cc), vals(cc), 56, chan_colors(cc, :), 'o', ...
      'filled', 'MarkerFaceAlpha', 0.9, 'MarkerEdgeColor', [0.15 0.15 0.15], ...
      'HandleVisibility', 'off');
  end
  if ~isempty(rec_idx)
    scatter(ax, rec_idx, vals(rec_idx), 135, [0.1 0.7 0.1], 'o', ...
      'LineWidth', 2, 'DisplayName', 'Recommended');
  end
  if ~isempty(drop_idx)
    scatter(ax, drop_idx, vals(drop_idx), 105, [0.85 0.2 0.2], 'x', ...
      'LineWidth', 2, 'DisplayName', 'Drop');
  end
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Channel');
  ylabel(ax, ylab);
  xticks(ax, 1:numel(vals));
  xticklabels(ax, cellstr(get_display_channel_labels_2024a(numel(vals))));
  xtickangle(ax, 45);
  add_channel_color_strip(ax, chan_colors);
  legend(ax, 'Location', 'best');
end

function draw_channel_legend(ax, channel_labels, chan_colors, rec_idx, drop_idx, line_styles)
  cla(ax);
  hold(ax, 'on');
  xlim(ax, [0 1]);
  ylim(ax, [0 1]);
  set(ax, 'Visible', 'off');
  title(ax, 'Channel Legend', 'Interpreter', 'none', 'Visible', 'on');
  n = numel(channel_labels);
  x0 = [0.05 0.52];
  y = linspace(0.9, 0.08, ceil(n / 2));
  idx = 1;
  for col = 1:2
    for row = 1:numel(y)
      if idx > n
        break
      end
      plot(ax, [x0(col), x0(col) + 0.11], [y(row), y(row)], line_styles{idx}, ...
        'Color', chan_colors(idx, :), 'LineWidth', ismember(idx, rec_idx) * 2 + 5);
      if ismember(idx, drop_idx)
        plot(ax, [x0(col), x0(col) + 0.11], [y(row), y(row)], ':', ...
          'Color', chan_colors(idx, :), 'LineWidth', 5);
      end
      txt = char(channel_labels(idx));
      if ismember(idx, rec_idx)
        txt = [txt, '  [recommended]'];
      elseif ismember(idx, drop_idx)
        txt = [txt, '  [drop]'];
      end
      text(ax, x0(col) + 0.14, y(row), txt, 'Interpreter', 'none', 'VerticalAlignment', 'middle');
      idx = idx + 1;
    end
  end
  hold(ax, 'off');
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

function plot_aggregate_raw_psd(ax, ff_hz, mean_pxx_db, sem_pxx_db, chan_colors, line_styles, max_hz)
  hold(ax, 'on');
  idx = ff_hz <= max_hz;
  for cc = 1:size(mean_pxx_db, 2)
    mu = mean_pxx_db(:, cc);
    clr = chan_colors(cc, :);
    plot(ax, ff_hz, mu, 'Color', clr, 'LineStyle', line_styles{cc}, 'LineWidth', 3.2);
  end
  hold(ax, 'off');
  xlim(ax, [0 max_hz]);
  grid(ax, 'on');
end

function [trace_eeg, trace_tt] = extract_center_trace_segment(eeg, fs, seg_sec)
  n_samp = size(eeg, 2);
  seg_len = min(n_samp, max(1, round(seg_sec * fs)));
  start_idx = max(1, floor((n_samp - seg_len) / 2) + 1);
  idx = start_idx:(start_idx + seg_len - 1);
  stride = max(1, ceil(numel(idx) / 24000));
  idx = idx(1:stride:end);
  trace_eeg = eeg(:, idx);
  trace_tt = ((idx - idx(1)) / fs).';
end

function plot_stacked_trace_panel(ax, tt, eeg, channel_labels, chan_colors, ttl)
  centered = eeg - median(eeg, 2);
  display_scale = prctile(abs(centered(:)), 90);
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

function plot_channel_spectrogram_strips(ax, spec_img, tt, strip_centers, channel_labels, chan_colors, ttl)
  imagesc(ax, tt, 1:size(spec_img, 1), spec_img);
  axis(ax, 'xy');
  colormap(ax, turbo);
  colorbar(ax);
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (s)');
  ylabel(ax, 'Channel');
  yticks(ax, strip_centers);
  yticklabels(ax, cellstr(channel_labels));
  for ii = 1:numel(channel_labels)
    if ii <= numel(chan_colors)
      yl = strip_centers(ii);
      text(ax, tt(1), yl, ['  ', char(channel_labels(ii))], 'Color', chan_colors(ii, :), ...
        'Interpreter', 'none', 'FontSize', 9, 'FontWeight', 'bold', ...
        'VerticalAlignment', 'middle', 'HorizontalAlignment', 'left');
    end
  end
end

function [spec_img, tt, strip_centers] = compute_channel_spectrogram_strips(eeg, fs, channel_labels)
  [eeg_small, fs_small] = downsample_for_display_spectrogram(eeg, fs, 256);
  max_hz = min(80, fs_small / 2 - 1);
  n_chan = size(eeg_small, 1);
  gap = 3;
  strips = cell(n_chan, 1);
  tt = [];
  for cc = 1:n_chan
    [Sdb, ff_hz, tt] = compute_one_channel_spectrogram(eeg_small(cc, :), fs_small, max_hz); %#ok<ASGLU>
    strips{cc} = Sdb;
  end

  all_vals = [];
  for cc = 1:n_chan
    vv = strips{cc}(isfinite(strips{cc}));
    all_vals = [all_vals; vv(:)]; %#ok<AGROW>
  end
  if isempty(all_vals)
    clim = [-80 -20];
  else
    clim = [prctile(all_vals, 10), prctile(all_vals, 98)];
    if ~all(isfinite(clim)) || clim(1) == clim(2)
      clim = [-80 -20];
    end
  end

  n_f = size(strips{1}, 1);
  n_t = size(strips{1}, 2);
  total_rows = n_chan * n_f + (n_chan - 1) * gap;
  spec_img = nan(total_rows, n_t);
  strip_centers = nan(n_chan, 1);
  row0 = 1;
  for cc = 1:n_chan
    rows = row0:(row0 + n_f - 1);
    this_img = min(max(strips{cc}, clim(1)), clim(2));
    spec_img(rows, :) = this_img;
    strip_centers(cc) = mean(rows);
    row0 = row0 + n_f + gap;
  end
end

function [Sdb, ff_hz, tt] = compute_one_channel_spectrogram(x, fs, max_hz)
  nwin = max(64, round(0.75 * fs));
  noverlap = round(0.85 * nwin);
  nfft = max(256, 2^nextpow2(nwin));
  [S, F, T] = spectrogram(double(x - median(x)), nwin, noverlap, nfft, fs, 'yaxis');
  keep = F <= max_hz;
  ff_hz = F(keep); %#ok<NASGU>
  tt = T;
  Sdb = 10 * log10(abs(S(keep, :)).^2 + eps);
end

function [eeg_small, fs_small] = downsample_for_display_spectrogram(eeg, fs, target_fs)
  stride = max(1, round(fs / target_fs));
  eeg_small = eeg(:, 1:stride:end);
  fs_small = fs / stride;
end

function region_base_colors = get_region_phase_colors()
  region_base_colors = hsv(6);
end

function [ff_hz, mean_pxx_db, sem_pxx_db] = compute_aggregate_raw_psd(blkdir, thead, raw_store, windows_sec)
  all_pxx = [];
  ff_hz = [];
  for ww = 1:size(windows_sec, 1)
    time_range = windows_sec(ww, :).';
    [eeg, fs] = load_store_window(blkdir, thead, raw_store, time_range);
    [pxx_lin, ff_hz] = compute_psd_lin(eeg, fs);
    if isempty(all_pxx)
      all_pxx = nan([size(pxx_lin), size(windows_sec, 1)]);
    end
    all_pxx(:, :, ww) = pxx_lin;
  end
  mean_pxx = mean(all_pxx, 3, 'omitnan');
  sem_pxx = std(all_pxx, 0, 3, 'omitnan') ./ sqrt(size(all_pxx, 3));
  mean_pxx_db = 10 * log10(mean_pxx + eps);
  sem_pxx_db = 10 * log10(mean_pxx + sem_pxx + eps) - mean_pxx_db;
end

function [pxx_lin, ff_hz] = compute_psd_lin(eeg, fs)
  nfft = min(2^14, 2^floor(log2(size(eeg, 2))));
  if isempty(nfft) || nfft < 256
    nfft = min(size(eeg, 2), 256);
  end
  pxx_lin = [];
  for cc = 1:size(eeg, 1)
    [pxx, ff_hz] = pwelch(double(eeg(cc, :) - median(eeg(cc, :))), nfft, [], [], fs);
    pxx_lin(:, cc) = pxx; %#ok<AGROW>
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

function [pxx_db, ff_hz] = compute_psd_db(eeg, fs)
  nfft = min(2^14, 2^floor(log2(size(eeg, 2))));
  if isempty(nfft) || nfft < 256
    nfft = min(size(eeg, 2), 256);
  end
  pxx_db = [];
  for cc = 1:size(eeg, 1)
    [pxx, ff_hz] = pwelch(double(eeg(cc, :) - median(eeg(cc, :))), nfft, [], [], fs);
    pxx_db(:, cc) = 10 * log10(pxx + eps); %#ok<AGROW>
  end
end

function rms_vals = compute_rms_by_channel(eeg)
  centered = eeg - median(eeg, 2);
  rms_vals = sqrt(mean(centered.^2, 2));
end

function band_power_db = compute_band_power_by_channel(eeg, fs, band_hz)
  nfft = min(2^14, 2^floor(log2(size(eeg, 2))));
  if isempty(nfft) || nfft < 256
    nfft = min(size(eeg, 2), 256);
  end
  band_power_db = nan(size(eeg, 1), 1);
  for cc = 1:size(eeg, 1)
    [pxx, ff] = pwelch(double(eeg(cc, :) - median(eeg(cc, :))), nfft, [], [], fs);
    mask = ff >= band_hz(1) & ff <= band_hz(2);
    band_power_db(cc) = 10 * log10(sum(pxx(mask)) + eps);
  end
end

function [band_power, tt] = compute_motion_band_trace(eeg, fs)
  n_chan = size(eeg, 1);
  win_sec = 2;
  step_sec = 0.5;
  win_len = max(8, round(win_sec * fs));
  step_len = max(1, round(step_sec * fs));
  starts = 1:step_len:max(1, size(eeg, 2) - win_len + 1);
  band_power = nan(n_chan, numel(starts));
  tt = ((starts - 1) + win_len / 2) / fs;
  for ii = 1:numel(starts)
    idx = starts(ii):(starts(ii) + win_len - 1);
    seg = eeg(:, idx);
    for cc = 1:n_chan
      [pxx, ff] = pwelch(double(seg(cc, :) - median(seg(cc, :))), min(2^11, numel(idx)), [], [], fs);
      low_mask = ff >= 0.5 & ff <= 5;
      mid_mask = ff >= 10 & ff <= 40;
      band_power(cc, ii) = (sum(pxx(low_mask)) + eps) / (sum(pxx(mid_mask)) + eps);
    end
  end
end

function [line_score_db, harmonic_hz] = compute_line_artifact_score_at_harmonic(eeg, fs, harmonic_index)
  n_chan = size(eeg, 1);
  nfft = min(2^14, 2^floor(log2(size(eeg, 2))));
  if isempty(nfft) || nfft < 256
    nfft = min(size(eeg, 2), 256);
  end

  [f0_hz, ~, ~] = sunlab.eeg.find_linenoiseF0(eeg, fs, 60);
  if isempty(f0_hz) || ~isfinite(f0_hz)
    f0_hz = 60;
  end
  harmonics = f0_hz .* (1:max(3, harmonic_index));
  harmonics = harmonics(harmonics < min(200, fs / 2 - 1));
  if numel(harmonics) < harmonic_index
    harmonic_hz = f0_hz * harmonic_index;
  else
    harmonic_hz = harmonics(harmonic_index);
  end
  line_score_db = nan(n_chan, 1);

  for cc = 1:n_chan
    [pxx, ff] = pwelch(double(eeg(cc, :) - median(eeg(cc, :))), nfft, [], [], fs);
    peak_mask = abs(ff - harmonic_hz) <= 1;
    flank_mask = abs(ff - harmonic_hz) <= 4 & ~peak_mask;
    peak_power = sum(pxx(peak_mask));
    flank_power = sum(pxx(flank_mask));
    line_score_db(cc) = 10 * log10((peak_power + eps) / (flank_power + eps));
  end
end

function peak_db = compute_absolute_psd_peak_at_harmonic(eeg, fs, harmonic_index)
  n_chan = size(eeg, 1);
  nfft = min(2^14, 2^floor(log2(size(eeg, 2))));
  if isempty(nfft) || nfft < 256
    nfft = min(size(eeg, 2), 256);
  end

  [f0_hz, ~, ~] = sunlab.eeg.find_linenoiseF0(eeg, fs, 60);
  if isempty(f0_hz) || ~isfinite(f0_hz)
    f0_hz = 60;
  end
  harmonic_hz = f0_hz * harmonic_index;
  peak_db = nan(n_chan, 1);

  for cc = 1:n_chan
    [pxx, ff] = pwelch(double(eeg(cc, :) - median(eeg(cc, :))), nfft, [], [], fs);
    peak_mask = abs(ff - harmonic_hz) <= 1;
    if any(peak_mask)
      peak_db(cc) = max(10 * log10(pxx(peak_mask) + eps));
    else
      [~, idx] = min(abs(ff - harmonic_hz));
      peak_db(cc) = 10 * log10(pxx(idx) + eps);
    end
  end
end

function C = compute_pairwise_corr(eeg)
  decim = max(1, floor(size(eeg, 2) / 50000));
  x = eeg(:, 1:decim:end);
  x = x - median(x, 2);
  C = corrcoef(x.', 'Rows', 'pairwise');
end

function z = zscore_rows(x)
  mu = mean(x, 2, 'omitnan');
  sig = std(x, 0, 2, 'omitnan');
  sig(sig < 1e-8) = 1;
  z = (x - mu) ./ sig;
end

function print_outputs(outputs)
  fprintf('Rendered raw/filtered PSD QC figures for %s\n', outputs.block_name);
  fprintf('Representative window: %.0f-%.0f s\n', outputs.time_range_sec(1), outputs.time_range_sec(2));
  for ii = 1:numel(outputs.pair_pngs)
    fprintf('- pair %d: %s\n', ii, outputs.pair_pngs(ii));
  end
end

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end
