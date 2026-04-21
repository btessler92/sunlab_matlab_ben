function outputs = render_qc_dashboard_v4_2024a(block_name, pair_name, channel_index, figure_tag, blkdir_override)
% Render Figure 4: full-record CA1-L raw/eeg traces and spectrograms.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || pair_name == ""
    pair_name = "A";
  end
  if nargin < 3 || isempty(channel_index)
    channel_index = 1;
  end
  if nargin < 4 || figure_tag == ""
    figure_tag = "figure_4";
  end
  if nargin < 5
    blkdir_override = [];
  end

  block_name = string(block_name);
  pair_name = string(pair_name);
  channel_index = double(channel_index);
  figure_tag = string(lower(figure_tag));
  value_mode = infer_value_mode(figure_tag);

  repo_root = configure_headless_2024a();
  if ~isempty(blkdir_override)
    blkdir = char(string(blkdir_override));
  else
    blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  end
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  raw_store = "Raw" + pair_name;
  eeg_store = "EEG" + pair_name;
  channel_labels = get_display_channel_labels_2024a(12);
  assert(channel_index >= 1 && channel_index <= numel(channel_labels), ...
    'channel_index must be between 1 and %d', numel(channel_labels));
  chan_label = channel_labels(channel_index);

  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);
  duration_sec = double(thead.stopTime - thead.startTime);
  time_range = [0; duration_sec];
  timing = struct();

  t_stage = tic;
  [raw_sig, raw_fs] = load_full_channel(blkdir, thead, char(raw_store), time_range, channel_index);
  [filt_sig, filt_fs] = load_full_channel(blkdir, thead, char(eeg_store), time_range, channel_index);
  timing.full_channel_load_sec = toc(t_stage);

  t_stage = tic;
  [raw_trace, raw_tt] = extract_center_trace_segment(raw_sig, raw_fs, 10, 12000);
  [filt_trace, filt_tt] = extract_center_trace_segment(filt_sig, filt_fs, 10, 12000);
  timing.trace_extract_sec = toc(t_stage);

  t_stage = tic;
  [raw_small, raw_fs_small] = reduce_for_fullrecord_spectrogram(raw_sig, raw_fs, 128);
  [filt_small, filt_fs_small] = reduce_for_fullrecord_spectrogram(filt_sig, filt_fs, 128);
  [raw_spec_val, raw_ff, raw_spec_tt, raw_nwin, raw_noverlap] = compute_fullrecord_spectrogram(raw_small, raw_fs_small, 80, value_mode);
  [filt_spec_val, filt_ff, filt_spec_tt, filt_nwin, filt_noverlap] = compute_fullrecord_spectrogram(filt_small, filt_fs_small, 80, value_mode);
  timing.spectrogram_compute_sec = toc(t_stage);

  t_stage = tic;
  low_band_hz = [1 10];
  high_band_hz = [10 80];
  broad_band_hz = [1 80];
  raw_lowband_val = compute_band_summary_from_spectrogram(raw_spec_val, raw_ff, low_band_hz, value_mode);
  raw_highband_val = compute_band_summary_from_spectrogram(raw_spec_val, raw_ff, high_band_hz, value_mode);
  raw_broadband_val = compute_band_summary_from_spectrogram(raw_spec_val, raw_ff, broad_band_hz, value_mode);
  [raw_rms_tt, raw_rms_vals] = compute_windowed_rms(raw_small, raw_fs_small, raw_nwin, raw_noverlap);
  smooth_sec_fast = 30;
  smooth_sec_slow = 60;
  smooth_sec_med = 5 * 60;
  smooth_sec_base = 10 * 60;
  raw_lowband_val_smooth_fast = gaussian_smooth_timecourse(raw_lowband_val, raw_spec_tt, smooth_sec_fast);
  raw_lowband_val_smooth_slow = gaussian_smooth_timecourse(raw_lowband_val, raw_spec_tt, smooth_sec_slow);
  raw_highband_val_smooth_fast = gaussian_smooth_timecourse(raw_highband_val, raw_spec_tt, smooth_sec_fast);
  raw_highband_val_smooth_slow = gaussian_smooth_timecourse(raw_highband_val, raw_spec_tt, smooth_sec_slow);
  raw_broadband_val_smooth_fast = gaussian_smooth_timecourse(raw_broadband_val, raw_spec_tt, smooth_sec_fast);
  raw_broadband_val_smooth_slow = gaussian_smooth_timecourse(raw_broadband_val, raw_spec_tt, smooth_sec_slow);
  raw_rms_vals_smooth_fast = gaussian_smooth_timecourse(raw_rms_vals, raw_rms_tt, smooth_sec_fast);
  raw_rms_vals_smooth_slow = gaussian_smooth_timecourse(raw_rms_vals, raw_rms_tt, smooth_sec_slow);
  raw_rms_vals_smooth_med = gaussian_smooth_timecourse(raw_rms_vals, raw_rms_tt, smooth_sec_med);
  raw_rms_vals_smooth_base = gaussian_smooth_timecourse(raw_rms_vals, raw_rms_tt, smooth_sec_base);
  raw_rms_minus_base = raw_rms_vals - raw_rms_vals_smooth_med;
  raw_rms_fast_minus_base = raw_rms_vals_smooth_fast - raw_rms_vals_smooth_med;
  raw_rms_slow_minus_base = raw_rms_vals_smooth_slow - raw_rms_vals_smooth_med;
  raw_rms_accel_fast = compute_time_acceleration(raw_rms_fast_minus_base, raw_rms_tt);
  raw_rms_accel_slow = compute_time_acceleration(raw_rms_slow_minus_base, raw_rms_tt);
  raw_rms_accel_rms_5m_fast = moving_rms_timecourse(raw_rms_accel_fast, raw_rms_tt, smooth_sec_med);
  raw_rms_accel_rms_5m_slow = moving_rms_timecourse(raw_rms_accel_slow, raw_rms_tt, smooth_sec_med);
  timing.derived_metric_compute_sec = toc(t_stage);

  t_stage = tic;
  clim = pick_shared_spectrogram_clim(raw_spec_val, filt_spec_val, value_mode);
  [spec_value_label, band_value_label, band_title_word] = get_value_mode_labels(value_mode);

  xlim_hours = [0, duration_sec / 3600];
  include_extended_rms_rows = figure_tag == "figure_4";

  if include_extended_rms_rows
    fig_height = 4400;
    nrows = 12;
  else
    fig_height = 3700;
    nrows = 10;
  end
  fig = figure('Visible', 'off', 'Color', 'w', 'Position', [60 40 2200 fig_height]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, nrows, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

  ax = nexttile(tl);
  plot_segment_trace(ax, raw_tt, raw_trace, sprintf('%s %s centered 10 s trace', raw_store, chan_label));

  ax = nexttile(tl);
  plot_segment_trace(ax, filt_tt, filt_trace, sprintf('%s %s centered 10 s trace', eeg_store, chan_label));

  ax = nexttile(tl);
  plot_full_spectrogram(ax, raw_spec_tt, raw_ff, raw_spec_val, clim, ...
    sprintf('%s %s full-record spectrogram | %s | display-downsampled first', raw_store, chan_label, spec_value_label), xlim_hours, spec_value_label);

  ax = nexttile(tl);
  plot_full_spectrogram_linear(ax, raw_spec_tt, raw_ff, raw_spec_val, clim, ...
    sprintf('%s %s full-record spectrogram | %s | linear frequency axis', raw_store, chan_label, spec_value_label), xlim_hours, spec_value_label);

  ax = nexttile(tl);
  plot_full_spectrogram(ax, filt_spec_tt, filt_ff, filt_spec_val, clim, ...
    sprintf('%s %s full-record spectrogram | %s | display-downsampled first', eeg_store, chan_label, spec_value_label), xlim_hours, spec_value_label);

  ax = nexttile(tl);
  plot_raw_with_smooth_overlay(ax, raw_spec_tt, raw_lowband_val, raw_lowband_val_smooth_fast, raw_lowband_val_smooth_slow, xlim_hours, ...
    sprintf('Raw low-band %s over time | %.0f-%.0f Hz | 30 s and 60 s smoothed overlays', band_title_word, low_band_hz(1), low_band_hz(2)), ...
    band_value_label, raw_store);

  ax = nexttile(tl);
  plot_raw_with_smooth_overlay(ax, raw_spec_tt, raw_highband_val, raw_highband_val_smooth_fast, raw_highband_val_smooth_slow, xlim_hours, ...
    sprintf('Raw high-band %s over time | %.0f-%.0f Hz | 30 s and 60 s smoothed overlays', band_title_word, high_band_hz(1), high_band_hz(2)), ...
    band_value_label, raw_store);

  ax = nexttile(tl);
  plot_raw_with_smooth_overlay(ax, raw_spec_tt, raw_broadband_val, raw_broadband_val_smooth_fast, raw_broadband_val_smooth_slow, xlim_hours, ...
    sprintf('Raw broadband %s over time | %.0f-%.0f Hz | 30 s and 60 s smoothed overlays', band_title_word, broad_band_hz(1), broad_band_hz(2)), ...
    band_value_label, raw_store);

  ax = nexttile(tl);
  if include_extended_rms_rows
    plot_raw_with_multiscale_overlay(ax, raw_rms_tt, raw_rms_vals, ...
      raw_rms_vals_smooth_fast, raw_rms_vals_smooth_slow, raw_rms_vals_smooth_med, raw_rms_vals_smooth_base, ...
      xlim_hours, 'Raw windowed RMS over time | raw + 30 s + 60 s + 5 min + 10 min overlays', ...
      'Windowed RMS', raw_store);
  else
    plot_raw_with_smooth_overlay(ax, raw_rms_tt, raw_rms_vals, raw_rms_vals_smooth_fast, raw_rms_vals_smooth_slow, xlim_hours, ...
      sprintf('Raw windowed RMS over time | full recording | 30 s and 60 s smoothed overlays'), ...
      'Windowed RMS', raw_store);
  end

  if include_extended_rms_rows
    ax = nexttile(tl);
    plot_baseline_subtracted_rms(ax, raw_rms_tt, raw_rms_minus_base, raw_rms_fast_minus_base, raw_rms_slow_minus_base, xlim_hours, ...
      'Raw RMS minus 5 min baseline | raw + 30 s + 60 s', 'RMS minus 5 min baseline', raw_store);
  end

  ax = nexttile(tl);
  plot_dual_timecourse(ax, raw_rms_tt, raw_rms_accel_fast, raw_rms_accel_slow, xlim_hours, ...
    'RMS acceleration over time | 30 s and 60 s smoothed RMS minus 5 min baseline', ...
    'RMS acceleration', raw_store + " 30 s RMS accel", raw_store + " 60 s RMS accel");

  if include_extended_rms_rows
    [peak_locs_tt_fast, peak_vals_fast, peak_threshold_fast] = detect_threshold_segment_peaks(raw_rms_accel_rms_5m_fast, raw_rms_accel_fast, raw_rms_tt);
    [peak_locs_tt_slow, peak_vals_slow, peak_threshold_slow] = detect_threshold_segment_peaks(raw_rms_accel_rms_5m_slow, raw_rms_accel_slow, raw_rms_tt);
    ax = nexttile(tl);
    plot_peak_detection_dual_timecourse(ax, raw_rms_tt, raw_rms_accel_rms_5m_fast, raw_rms_accel_rms_5m_slow, ...
      peak_locs_tt_fast, peak_vals_fast, peak_threshold_fast, ...
      peak_locs_tt_slow, peak_vals_slow, peak_threshold_slow, xlim_hours, ...
      '5 min RMS of RMS acceleration | 30 s and 60 s overlays | candidate peaks above 3x std', ...
      '5 min RMS of RMS acceleration', raw_store + " 30 s accel RMS 5 min", raw_store + " 60 s accel RMS 5 min");
  end

  figure_title = strrep(figure_tag, "_", " ");
  sgtitle(fig, sprintf('%s | %s | %s full recording | %s vs %s | duration %.1f h', ...
    block_name, figure_title, chan_label, raw_store, eeg_store, duration_sec / 3600), 'Interpreter', 'none');
  timing.render_sec = toc(t_stage);

  organized_dir = get_qc_dashboard_output_dir_2024a(block_name, eeg_store);
  stem_name = sprintf('%s_full_record_%s', char(figure_tag), lower(regexprep(char(chan_label), '[^A-Za-z0-9]+', '')));
  organized_png = fullfile(organized_dir, stem_name + ".png");
  png_path = organized_png;
  export_tic = tic;
  exportgraphics(fig, organized_png, 'Resolution', 110);
  timing.png_export_sec = toc(export_tic);
  save_tic = tic;
  mat_payload = struct();
  mat_payload.block_name = block_name;
  mat_payload.pair_name = pair_name;
  mat_payload.channel_index = channel_index;
  mat_payload.channel_label = chan_label;
  mat_payload.figure_tag = figure_tag;
  mat_payload.value_mode = value_mode;
  mat_payload.duration_sec = duration_sec;
  mat_payload.raw_store = raw_store;
  mat_payload.eeg_store = eeg_store;
  mat_payload.raw_fs = raw_fs;
  mat_payload.eeg_fs = filt_fs;
  mat_payload.display_fs = raw_fs_small;
  mat_payload.rms_window_sec = raw_nwin / raw_fs_small;
  mat_payload.rms_step_sec = (raw_nwin - raw_noverlap) / raw_fs_small;
  mat_payload.band_edges_hz = struct('low', low_band_hz, 'high', high_band_hz, 'broadband', broad_band_hz);
  mat_payload.raw_rms_tt_sec = raw_rms_tt;
  mat_payload.raw_rms = raw_rms_vals;
  mat_payload.raw_band_tt_sec = raw_spec_tt;
  mat_payload.raw_lowband = raw_lowband_val;
  mat_payload.raw_highband = raw_highband_val;
  mat_payload.raw_broadband = raw_broadband_val;
  save(fullfile(organized_dir, stem_name + ".mat"), '-struct', 'mat_payload');
  timing.mat_save_sec = toc(save_tic);
  timing.render_export_sec = timing.render_sec + timing.png_export_sec;
  timing.total_render_sec = timing.full_channel_load_sec + timing.trace_extract_sec + timing.spectrogram_compute_sec + timing.derived_metric_compute_sec + timing.render_export_sec + timing.mat_save_sec;

  outputs = struct();
  outputs.block_name = block_name;
  outputs.pair_name = pair_name;
  outputs.channel_index = channel_index;
  outputs.channel_label = chan_label;
  outputs.png_path = string(png_path);
  outputs.organized_png = string(organized_png);
  outputs.organized_mat = string(fullfile(organized_dir, stem_name + ".mat"));
  outputs.duration_sec = duration_sec;
  outputs.timings = timing;

  fprintf('Rendered QC dashboard %s for %s\n', figure_tag, block_name);
  fprintf('- %s\n', outputs.png_path);
  fprintf('- %s\n', outputs.organized_mat);
end

function [sig, fs] = load_full_channel(blkdir, thead, store_name, time_range, channel_index)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(time_range);
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  sig = single(tdat.streams.(store_name).data(channel_index, :));
  fs = double(tdat.streams.(store_name).fs);
end

function [trace_sig, trace_tt] = extract_center_trace_segment(sig, fs, seg_sec, max_points)
  n_samp = numel(sig);
  seg_len = min(n_samp, max(1, round(seg_sec * fs)));
  start_idx = max(1, floor((n_samp - seg_len) / 2) + 1);
  idx = start_idx:(start_idx + seg_len - 1);
  stride = max(1, ceil(numel(idx) / max_points));
  idx = idx(1:stride:end);
  trace_sig = double(sig(idx));
  trace_tt = ((idx - idx(1)) / fs).';
end

function [sig_small, fs_small] = reduce_for_fullrecord_spectrogram(sig, fs, target_fs)
  stride = max(1, round(fs / target_fs));
  sig_small = double(sig(1:stride:end));
  fs_small = fs / stride;
end

function [spec_val, ff_hz, tt, nwin, noverlap] = compute_fullrecord_spectrogram(sig, fs, max_hz, value_mode)
  sig = sig(:) - median(sig(:), 'omitnan');
  nwin = max(256, round(8 * fs));
  noverlap = round(0.875 * nwin);
  nfft = max(512, 2^nextpow2(nwin));
  [S, F, T] = spectrogram(sig, nwin, noverlap, nfft, fs, 'yaxis');
  keep = F > 0 & F <= max_hz;
  ff_hz = F(keep);
  tt = T;
  spec_amp = abs(S(keep, :));
  switch lower(string(value_mode))
    case "amplitude"
      spec_val = spec_amp;
    otherwise
      spec_val = 10 * log10(spec_amp .^ 2 + eps);
  end
end

function clim = pick_shared_spectrogram_clim(raw_spec_val, filt_spec_val, value_mode)
  vv = [raw_spec_val(isfinite(raw_spec_val)); filt_spec_val(isfinite(filt_spec_val))];
  if isempty(vv)
    if strcmpi(string(value_mode), "amplitude")
      clim = [0 1];
    else
      clim = [-80 -20];
    end
    return
  end
  if strcmpi(string(value_mode), "amplitude")
    clim = [prctile(vv, 5), prctile(vv, 99)];
  else
    clim = [prctile(vv, 10), prctile(vv, 98)];
  end
  if ~all(isfinite(clim)) || clim(1) == clim(2)
    if strcmpi(string(value_mode), "amplitude")
      clim = [0 max(vv)];
    else
      clim = [-80 -20];
    end
  end
end

function plot_segment_trace(ax, tt, sig, ttl)
  centered = sig - median(sig, 'omitnan');
  display_scale = prctile(abs(centered(isfinite(centered))), 95);
  if ~isfinite(display_scale) || display_scale <= 0
    display_scale = 1;
  end
  clip_lim = 3 * display_scale;
  y = max(min(centered, clip_lim), -clip_lim);
  plot(ax, tt, y, 'k-', 'LineWidth', 0.8);
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (s)');
  ylabel(ax, 'Amplitude');
  grid(ax, 'on');
end

function plot_full_spectrogram(ax, tt, ff_hz, spec_val, clim, ttl, xlim_hours, cbar_label)
  [log_spec, log_f_plot] = interpolate_spectrogram_to_log_grid(ff_hz, spec_val);
  imagesc(ax, tt / 3600, log_f_plot, min(max(log_spec, clim(1)), clim(2)));
  axis(ax, 'xy');
  colormap(ax, turbo);
  cb = colorbar(ax);
  ylabel(cb, cbar_label);
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, 'Frequency (Hz)');
  xlim(ax, xlim_hours);
  ylim(ax, [log_f_plot(1) log_f_plot(end)]);
  tick_vals = [1 2 4 8 16 32 64];
  tick_vals = tick_vals(tick_vals >= 10.^log_f_plot(1) & tick_vals <= 10.^log_f_plot(end));
  yticks(ax, log10(tick_vals));
  yticklabels(ax, compose('%g', tick_vals));
end

function plot_full_spectrogram_linear(ax, tt, ff_hz, spec_val, clim, ttl, xlim_hours, cbar_label)
  imagesc(ax, tt / 3600, ff_hz, min(max(spec_val, clim(1)), clim(2)));
  axis(ax, 'xy');
  colormap(ax, turbo);
  cb = colorbar(ax);
  ylabel(cb, cbar_label);
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, 'Frequency (Hz)');
  xlim(ax, xlim_hours);
  ylim(ax, [0 max(ff_hz)]);
end

function [log_spec, log_f_plot] = interpolate_spectrogram_to_log_grid(ff_hz, spec_val)
  ff_hz = double(ff_hz(:));
  spec_val = double(spec_val);
  fmin = max(min(ff_hz(ff_hz > 0)), 0.5);
  fmax = max(ff_hz);
  nlog = max(256, numel(ff_hz));
  log_f_hz = logspace(log10(fmin), log10(fmax), nlog).';
  log_spec = interp1(ff_hz, spec_val, log_f_hz, 'linear', 'extrap');
  log_f_plot = log10(log_f_hz);
end

function band_val = compute_band_summary_from_spectrogram(spec_val, ff_hz, band_hz, value_mode)
  mask = ff_hz >= band_hz(1) & ff_hz <= band_hz(2);
  if ~any(mask)
    band_val = nan(size(spec_val, 2), 1);
    return
  end
  switch lower(string(value_mode))
    case "amplitude"
      band_val = sqrt(mean(spec_val(mask, :) .^ 2, 1, 'omitnan'));
    otherwise
      band_val = 10 * log10(mean(10 .^ (spec_val(mask, :) / 10), 1, 'omitnan') + eps);
  end
  band_val = band_val(:);
end

function mode = infer_value_mode(figure_tag)
  if contains(string(figure_tag), "figure_5")
    mode = "amplitude";
  else
    mode = "db";
  end
end

function [spec_label, band_label, band_title_word] = get_value_mode_labels(value_mode)
  switch lower(string(value_mode))
    case "amplitude"
      spec_label = 'STFT amplitude';
      band_label = 'Band amplitude';
      band_title_word = 'amplitude';
    otherwise
      spec_label = 'Spectral power (dB)';
      band_label = 'Band power (dB)';
      band_title_word = 'power';
  end
end

function [tt, rms_vals] = compute_windowed_rms(sig, fs, nwin, noverlap)
  sig = double(sig(:) - median(sig(:), 'omitnan'));
  step = max(1, nwin - noverlap);
  starts = 1:step:max(1, numel(sig) - nwin + 1);
  if isempty(starts)
    starts = 1;
  end
  rms_vals = nan(numel(starts), 1);
  tt = nan(numel(starts), 1);
  for ii = 1:numel(starts)
    idx = starts(ii):min(numel(sig), starts(ii) + nwin - 1);
    x = sig(idx);
    rms_vals(ii) = sqrt(mean(x .^ 2, 'omitnan'));
    tt(ii) = ((idx(1) + idx(end)) / 2 - 1) / fs;
  end
end

function plot_raw_with_smooth_overlay(ax, tt, y_raw, y_smooth_fast, y_smooth_slow, xlim_hours, ttl, ylab, raw_store)
  plot(ax, tt / 3600, y_raw, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 0.8, 'DisplayName', raw_store + " raw");
  hold(ax, 'on');
  plot(ax, tt / 3600, y_smooth_fast, '-', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.6, 'DisplayName', raw_store + " 30 s smooth");
  plot(ax, tt / 3600, y_smooth_slow, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.6, 'DisplayName', raw_store + " 60 s smooth");
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, ylab);
  xlim(ax, xlim_hours);
  grid(ax, 'on');
  legend(ax, 'Location', 'best');
end

function plot_single_timecourse(ax, tt, yy, xlim_hours, ttl, ylab, display_name)
  plot(ax, tt / 3600, yy, '-', 'Color', [0.45 0.05 0.65], 'LineWidth', 1.4, 'DisplayName', display_name);
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, ylab);
  xlim(ax, xlim_hours);
  grid(ax, 'on');
  legend(ax, 'Location', 'best');
end

function plot_dual_timecourse(ax, tt, y_fast, y_slow, xlim_hours, ttl, ylab, fast_name, slow_name)
  plot(ax, tt / 3600, y_fast, '-', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.5, 'DisplayName', fast_name);
  hold(ax, 'on');
  plot(ax, tt / 3600, y_slow, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.5, 'DisplayName', slow_name);
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, ylab);
  xlim(ax, xlim_hours);
  grid(ax, 'on');
  legend(ax, 'Location', 'best');
end

function plot_peak_detection_timecourse(ax, tt, yy, peak_locs_tt, peak_vals, peak_threshold, xlim_hours, ttl, ylab, display_name)
  plot(ax, tt / 3600, yy, '-', 'Color', [0.45 0.05 0.65], 'LineWidth', 1.4, 'DisplayName', display_name);
  hold(ax, 'on');
  yline(ax, peak_threshold, ':', 'Color', [0.2 0.2 0.2], 'LineWidth', 1.4, ...
    'DisplayName', sprintf('3x std = %.3g', peak_threshold));
  if ~isempty(peak_locs_tt)
    scatter(ax, peak_locs_tt / 3600, peak_vals, 40, 'filled', ...
      'MarkerFaceColor', [0.9 0.2 0.15], 'MarkerEdgeColor', 'k', ...
      'DisplayName', 'candidate peaks');
  end
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, ylab);
  xlim(ax, xlim_hours);
  grid(ax, 'on');
  legend(ax, 'Location', 'best');
end

function plot_peak_detection_dual_timecourse(ax, tt, y_fast, y_slow, ...
  peak_locs_tt_fast, peak_vals_fast, peak_threshold_fast, ...
  peak_locs_tt_slow, peak_vals_slow, peak_threshold_slow, ...
  xlim_hours, ttl, ylab, fast_name, slow_name)
  plot(ax, tt / 3600, y_fast, '-', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.5, 'DisplayName', fast_name);
  hold(ax, 'on');
  plot(ax, tt / 3600, y_slow, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.5, 'DisplayName', slow_name);
  if isfinite(peak_threshold_fast)
    yline(ax, peak_threshold_fast, ':', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.4, ...
      'DisplayName', sprintf('30 s 3x std = %.3g', peak_threshold_fast));
  end
  if isfinite(peak_threshold_slow)
    yline(ax, peak_threshold_slow, ':', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.4, ...
      'DisplayName', sprintf('60 s 3x std = %.3g', peak_threshold_slow));
  end
  if ~isempty(peak_locs_tt_fast)
    scatter(ax, peak_locs_tt_fast / 3600, peak_vals_fast, 42, 'filled', ...
      'MarkerFaceColor', [0.1 0.25 0.85], 'MarkerEdgeColor', 'k', ...
      'DisplayName', '30 s candidate peaks');
  end
  if ~isempty(peak_locs_tt_slow)
    scatter(ax, peak_locs_tt_slow / 3600, peak_vals_slow, 42, 'filled', ...
      'MarkerFaceColor', [0.85 0.25 0.15], 'MarkerEdgeColor', 'k', ...
      'DisplayName', '60 s candidate peaks');
  end
  all_y = [y_fast(:); y_slow(:)];
  if isfinite(peak_threshold_fast)
    all_y(end + 1, 1) = peak_threshold_fast; %#ok<AGROW>
  end
  if isfinite(peak_threshold_slow)
    all_y(end + 1, 1) = peak_threshold_slow; %#ok<AGROW>
  end
  all_y = all_y(isfinite(all_y));
  if ~isempty(all_y)
    ymin = min(all_y);
    ymax = max(all_y);
    yrng = ymax - ymin;
    if ~isfinite(yrng) || yrng <= 0
      yrng = max(abs(ymax), 1);
    end
    text_pad = 0.14 * yrng;
    ylim(ax, [ymin - 0.05 * yrng, ymax + text_pad]);
  end
  add_peak_time_labels(ax, peak_locs_tt_fast, peak_vals_fast, [0.1 0.25 0.85]);
  add_peak_time_labels(ax, peak_locs_tt_slow, peak_vals_slow, [0.85 0.25 0.15]);
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, ylab);
  xlim(ax, xlim_hours);
  grid(ax, 'on');
  legend(ax, 'Location', 'best');
end

function add_peak_time_labels(ax, peak_locs_tt, peak_vals, txt_color)
  if isempty(peak_locs_tt)
    return
  end
  yl = ylim(ax);
  yoff = 0.025 * (yl(2) - yl(1));
  for ii = 1:numel(peak_locs_tt)
    xh = peak_locs_tt(ii) / 3600;
    yh = peak_vals(ii);
    txt = sprintf('%.4g h', xh);
    text(ax, xh + 0.015, yh + yoff, txt, ...
      'Color', txt_color, 'FontSize', 9, 'FontWeight', 'bold', ...
      'HorizontalAlignment', 'left', 'VerticalAlignment', 'bottom', ...
      'Clipping', 'off');
  end
end

function plot_raw_with_multiscale_overlay(ax, tt, y_raw, y_30, y_60, y_5m, y_10m, xlim_hours, ttl, ylab, raw_store)
  plot(ax, tt / 3600, y_raw, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 0.8, 'DisplayName', raw_store + " raw");
  hold(ax, 'on');
  plot(ax, tt / 3600, y_30, '-', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.4, 'DisplayName', raw_store + " 30 s");
  plot(ax, tt / 3600, y_60, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.4, 'DisplayName', raw_store + " 60 s");
  plot(ax, tt / 3600, y_5m, '-', 'Color', [0.1 0.55 0.2], 'LineWidth', 1.5, 'DisplayName', raw_store + " 5 min");
  plot(ax, tt / 3600, y_10m, '-', 'Color', [0.55 0.1 0.55], 'LineWidth', 1.5, 'DisplayName', raw_store + " 10 min");
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, ylab);
  xlim(ax, xlim_hours);
  grid(ax, 'on');
  legend(ax, 'Location', 'best');
end

function plot_baseline_subtracted_rms(ax, tt, y_raw, y_30, y_60, xlim_hours, ttl, ylab, raw_store)
  plot(ax, tt / 3600, y_raw, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 0.8, 'DisplayName', raw_store + " raw - 10 min");
  hold(ax, 'on');
  plot(ax, tt / 3600, y_30, '-', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.5, 'DisplayName', raw_store + " 30 s - 10 min");
  plot(ax, tt / 3600, y_60, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.5, 'DisplayName', raw_store + " 60 s - 10 min");
  yline(ax, 0, ':', 'Color', [0.3 0.3 0.3], 'HandleVisibility', 'off');
  hold(ax, 'off');
  title(ax, ttl, 'Interpreter', 'none');
  xlabel(ax, 'Time (h)');
  ylabel(ax, ylab);
  xlim(ax, xlim_hours);
  grid(ax, 'on');
  legend(ax, 'Location', 'best');
end

function y_sm = gaussian_smooth_timecourse(y, tt, sigma_sec)
  y = double(y(:));
  tt = double(tt(:));
  if numel(y) < 3 || numel(tt) ~= numel(y)
    y_sm = y;
    return
  end
  dt = median(diff(tt), 'omitnan');
  if ~isfinite(dt) || dt <= 0
    y_sm = y;
    return
  end
  sigma_bins = max(1, sigma_sec / dt);
  half_width = max(3, ceil(4 * sigma_bins));
  kk = (-half_width:half_width).';
  ww = exp(-0.5 * (kk / sigma_bins) .^ 2);
  ww = ww / sum(ww);
  y_fill = y;
  bad = ~isfinite(y_fill);
  if any(bad)
    y_fill(bad) = interp1(find(~bad), y_fill(~bad), find(bad), 'linear', 'extrap');
  end
  y_sm = conv(y_fill, ww, 'same');
end

function accel = compute_time_acceleration(y, tt)
  y = double(y(:));
  tt = double(tt(:));
  if numel(y) < 3 || numel(tt) ~= numel(y)
    accel = nan(size(y));
    return
  end
  bad = ~isfinite(y) | ~isfinite(tt);
  if any(bad)
    good = find(~bad);
    if numel(good) < 3
      accel = nan(size(y));
      return
    end
    y(bad) = interp1(tt(good), y(good), tt(bad), 'linear', 'extrap');
  end
  vel = gradient(y, tt);
  accel = gradient(vel, tt);
end

function y_rms = moving_rms_timecourse(y, tt, window_sec)
  y = double(y(:));
  tt = double(tt(:));
  if numel(y) < 3 || numel(tt) ~= numel(y)
    y_rms = nan(size(y));
    return
  end
  bad = ~isfinite(y) | ~isfinite(tt);
  if any(bad)
    good = find(~bad);
    if numel(good) < 3
      y_rms = nan(size(y));
      return
    end
    y(bad) = interp1(tt(good), y(good), tt(bad), 'linear', 'extrap');
  end
  dt = median(diff(tt), 'omitnan');
  if ~isfinite(dt) || dt <= 0
    y_rms = abs(y);
    return
  end
  win_bins = max(3, round(window_sec / dt));
  kernel = ones(win_bins, 1) / win_bins;
  y_rms = sqrt(conv(y .^ 2, kernel, 'same'));
end

function [peak_locs_tt, peak_vals, peak_threshold] = detect_threshold_segment_peaks(envelope_y, accel_y, tt)
  envelope_y = double(envelope_y(:));
  accel_y = double(accel_y(:));
  tt = double(tt(:));
  peak_locs_tt = [];
  peak_vals = [];
  peak_threshold = nan;
  if numel(envelope_y) < 3 || numel(tt) ~= numel(envelope_y) || numel(accel_y) ~= numel(envelope_y)
    return
  end
  good = isfinite(envelope_y) & isfinite(accel_y) & isfinite(tt);
  if nnz(good) < 3
    return
  end
  envelope_y = envelope_y(good);
  accel_y = accel_y(good);
  tt = tt(good);
  peak_threshold = 3 * std(envelope_y, 0, 'omitnan');
  if ~isfinite(peak_threshold) || peak_threshold <= 0
    return
  end
  above = envelope_y > peak_threshold;
  if ~any(above)
    return
  end
  d = diff([false; above; false]);
  run_starts = find(d == 1);
  run_ends = find(d == -1) - 1;
  peak_locs_tt = nan(numel(run_starts), 1);
  peak_vals = nan(numel(run_starts), 1);
  for ii = 1:numel(run_starts)
    idx = run_starts(ii):run_ends(ii);
    [~, rel_idx] = max(abs(accel_y(idx)));
    pick_idx = idx(rel_idx);
    peak_locs_tt(ii) = tt(pick_idx);
    peak_vals(ii) = envelope_y(pick_idx);
  end
end

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end
