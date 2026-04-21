function outputs = render_qc_dashboard_v4c_2024a(block_name, pair_name, channel_a, channel_b, figure_tag)
% Render Figure 4c: full-record derived channel (channel_a - channel_b).

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || pair_name == ""
    pair_name = "A";
  end
  if nargin < 3 || isempty(channel_a)
    channel_a = 1;
  end
  if nargin < 4 || isempty(channel_b)
    channel_b = 7;
  end
  if nargin < 5 || figure_tag == ""
    figure_tag = "figure_4c";
  end

  block_name = string(block_name);
  pair_name = string(pair_name);
  channel_a = double(channel_a);
  channel_b = double(channel_b);
  figure_tag = string(lower(figure_tag));

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  raw_store = "Raw" + pair_name;
  eeg_store = "EEG" + pair_name;
  channel_labels = get_display_channel_labels_2024a(12);
  assert(channel_a >= 1 && channel_a <= numel(channel_labels), 'channel_a out of range');
  assert(channel_b >= 1 && channel_b <= numel(channel_labels), 'channel_b out of range');
  chan_label = channel_labels(channel_a) + " - " + channel_labels(channel_b);
  value_mode = infer_value_mode(figure_tag);

  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);
  duration_sec = double(thead.stopTime - thead.startTime);
  time_range = [0; duration_sec];

  [raw_a, raw_fs] = load_full_channel(blkdir, thead, char(raw_store), time_range, channel_a);
  [raw_b, raw_fs_b] = load_full_channel(blkdir, thead, char(raw_store), time_range, channel_b);
  [filt_a, filt_fs] = load_full_channel(blkdir, thead, char(eeg_store), time_range, channel_a);
  [filt_b, filt_fs_b] = load_full_channel(blkdir, thead, char(eeg_store), time_range, channel_b);
  assert(abs(raw_fs - raw_fs_b) < 1e-6, 'Raw fs mismatch');
  assert(abs(filt_fs - filt_fs_b) < 1e-6, 'EEG fs mismatch');

  raw_sig = single(raw_a - raw_b);
  filt_sig = single(filt_a - filt_b);

  [raw_trace, raw_tt] = extract_center_trace_segment(raw_sig, raw_fs, 10, 12000);
  [filt_trace, filt_tt] = extract_center_trace_segment(filt_sig, filt_fs, 10, 12000);

  [raw_small, raw_fs_small] = reduce_for_fullrecord_spectrogram(raw_sig, raw_fs, 128);
  [filt_small, filt_fs_small] = reduce_for_fullrecord_spectrogram(filt_sig, filt_fs, 128);
  [raw_spec_val, raw_ff, raw_spec_tt, raw_nwin, raw_noverlap] = compute_fullrecord_spectrogram(raw_small, raw_fs_small, 80, value_mode);
  [filt_spec_val, filt_ff, filt_spec_tt, ~, ~] = compute_fullrecord_spectrogram(filt_small, filt_fs_small, 80, value_mode);
  low_band_hz = [1 10];
  high_band_hz = [10 80];
  broad_band_hz = [1 80];
  raw_lowband_val = compute_band_summary_from_spectrogram(raw_spec_val, raw_ff, low_band_hz, value_mode);
  raw_highband_val = compute_band_summary_from_spectrogram(raw_spec_val, raw_ff, high_band_hz, value_mode);
  raw_broadband_val = compute_band_summary_from_spectrogram(raw_spec_val, raw_ff, broad_band_hz, value_mode);
  [raw_rms_tt, raw_rms_vals] = compute_windowed_rms(raw_small, raw_fs_small, raw_nwin, raw_noverlap);

  smooth_sec_fast = 30;
  smooth_sec_slow = 60;
  raw_lowband_val_smooth_fast = gaussian_smooth_timecourse(raw_lowband_val, raw_spec_tt, smooth_sec_fast);
  raw_lowband_val_smooth_slow = gaussian_smooth_timecourse(raw_lowband_val, raw_spec_tt, smooth_sec_slow);
  raw_highband_val_smooth_fast = gaussian_smooth_timecourse(raw_highband_val, raw_spec_tt, smooth_sec_fast);
  raw_highband_val_smooth_slow = gaussian_smooth_timecourse(raw_highband_val, raw_spec_tt, smooth_sec_slow);
  raw_broadband_val_smooth_fast = gaussian_smooth_timecourse(raw_broadband_val, raw_spec_tt, smooth_sec_fast);
  raw_broadband_val_smooth_slow = gaussian_smooth_timecourse(raw_broadband_val, raw_spec_tt, smooth_sec_slow);
  raw_rms_vals_smooth_fast = gaussian_smooth_timecourse(raw_rms_vals, raw_rms_tt, smooth_sec_fast);
  raw_rms_vals_smooth_slow = gaussian_smooth_timecourse(raw_rms_vals, raw_rms_tt, smooth_sec_slow);
  raw_rms_accel_slow = compute_time_acceleration(raw_rms_vals_smooth_slow, raw_rms_tt);

  clim = pick_shared_spectrogram_clim(raw_spec_val, filt_spec_val, value_mode);
  [spec_value_label, band_value_label, band_title_word] = get_value_mode_labels(value_mode);
  xlim_hours = [0, duration_sec / 3600];

  fig = figure('Visible', 'off', 'Color', 'w', 'Position', [60 40 2200 3700]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 10, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

  ax = nexttile(tl);
  plot_segment_trace(ax, raw_tt, raw_trace, sprintf('%s %s centered 10 s trace', raw_store, chan_label));

  ax = nexttile(tl);
  plot_segment_trace(ax, filt_tt, filt_trace, sprintf('%s %s centered 10 s trace', eeg_store, chan_label));

  ax = nexttile(tl);
  plot_full_spectrogram(ax, raw_spec_tt, raw_ff, raw_spec_val, clim, ...
    sprintf('%s %s full-record spectrogram | %s', raw_store, chan_label, spec_value_label), xlim_hours, spec_value_label);

  ax = nexttile(tl);
  plot_full_spectrogram_linear(ax, raw_spec_tt, raw_ff, raw_spec_val, clim, ...
    sprintf('%s %s full-record spectrogram | %s | linear frequency axis', raw_store, chan_label, spec_value_label), xlim_hours, spec_value_label);

  ax = nexttile(tl);
  plot_full_spectrogram(ax, filt_spec_tt, filt_ff, filt_spec_val, clim, ...
    sprintf('%s %s full-record spectrogram | %s', eeg_store, chan_label, spec_value_label), xlim_hours, spec_value_label);

  ax = nexttile(tl);
  plot_raw_with_smooth_overlay(ax, raw_spec_tt, raw_lowband_val, raw_lowband_val_smooth_fast, raw_lowband_val_smooth_slow, xlim_hours, ...
    sprintf('Raw low-band %s over time | %.0f-%.0f Hz | 30 s and 60 s smoothed overlays', band_title_word, low_band_hz(1), low_band_hz(2)), ...
    band_value_label, raw_store + " diff");

  ax = nexttile(tl);
  plot_raw_with_smooth_overlay(ax, raw_spec_tt, raw_highband_val, raw_highband_val_smooth_fast, raw_highband_val_smooth_slow, xlim_hours, ...
    sprintf('Raw high-band %s over time | %.0f-%.0f Hz | 30 s and 60 s smoothed overlays', band_title_word, high_band_hz(1), high_band_hz(2)), ...
    band_value_label, raw_store + " diff");

  ax = nexttile(tl);
  plot_raw_with_smooth_overlay(ax, raw_spec_tt, raw_broadband_val, raw_broadband_val_smooth_fast, raw_broadband_val_smooth_slow, xlim_hours, ...
    sprintf('Raw broadband %s over time | %.0f-%.0f Hz | 30 s and 60 s smoothed overlays', band_title_word, broad_band_hz(1), broad_band_hz(2)), ...
    band_value_label, raw_store + " diff");

  ax = nexttile(tl);
  plot_raw_with_smooth_overlay(ax, raw_rms_tt, raw_rms_vals, raw_rms_vals_smooth_fast, raw_rms_vals_smooth_slow, xlim_hours, ...
    'Raw windowed RMS over time | full recording | 30 s and 60 s smoothed overlays', ...
    'Windowed RMS', raw_store + " diff");

  ax = nexttile(tl);
  plot_single_timecourse(ax, raw_rms_tt, raw_rms_accel_slow, xlim_hours, ...
    'Raw RMS acceleration over time | second derivative of 60 s smoothed windowed RMS', ...
    'RMS acceleration', raw_store + " diff 60 s RMS accel");

  sgtitle(fig, sprintf('%s | %s | %s full recording | %s vs %s | duration %.1f h', ...
    block_name, strrep(figure_tag, "_", " "), chan_label, raw_store, eeg_store, duration_sec / 3600), 'Interpreter', 'none');

  out_root = '/Users/benjamin/Downloads';
  png_path = fullfile(out_root, sprintf('%s_%s_%s_%s.png', char(figure_tag), char(block_name), char(raw_store), lower(regexprep(char(chan_label), '[^A-Za-z0-9]+', ''))));
  organized_dir = get_qc_dashboard_output_dir_2024a(block_name, eeg_store);
  organized_png = fullfile(organized_dir, sprintf('%s_full_record_ca1lminuscgl.png', char(figure_tag)));
  exportgraphics(fig, png_path, 'Resolution', 170);
  exportgraphics(fig, organized_png, 'Resolution', 170);

  outputs = struct();
  outputs.block_name = block_name;
  outputs.pair_name = pair_name;
  outputs.channel_label = chan_label;
  outputs.png_path = string(png_path);
  outputs.organized_png = string(organized_png);
  outputs.duration_sec = duration_sec;

  fprintf('Rendered QC dashboard %s for %s\n', figure_tag, block_name);
  fprintf('- %s\n', outputs.png_path);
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

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end
