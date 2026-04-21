%% Configure MATLAB path and clear the workspace
clearvars;
close all force;
clc;

repo_root = configure_headless_2024a();
repo_matlab = fullfile(repo_root, 'repo_matlab');
addpath(repo_matlab);
out_root = '/Users/benjamin/Downloads';

fprintf('repo_root: %s\n', repo_root);
fprintf('repo_matlab: %s\n', repo_matlab);
fprintf('cmocean: %s\n', which('cmocean'));

%% Pick the block/day and pair to work on
% Quick-start default:
% This shorter day is much faster for stepping section-by-section in the editor.
block_name = "016A019B020C022D-260313-164827";
pair_name = "A";

% Longer 10 h day:
% block_name = "016A019B020C022D-260324-174051";

sample_interval_sec = 7200;
window_sec = 60;
representative_window_index = [];
trace_segment_sec = 60;
max_hz = 160;
run_full_dashboard_export = false;

raw_store = "Raw" + pair_name;
eeg_store = "EEG" + pair_name;
channel_labels = get_display_channel_labels_2024a(12);

%% Ensure the sparse QC result exists for this block
qc_mat_path = fullfile(out_root, sprintf('channel_qc_%s.mat', char(block_name)));

if ~isfile(qc_mat_path)
  fprintf('No QC mat found, building one now for %s\n', block_name);
  results = run_block_channel_qc_2024a(block_name, sample_interval_sec, window_sec, false);
  qc_mat_path = char(results.output_mat);
end

fprintf('qc_mat_path: %s\n', qc_mat_path);

%% Load the QC result and summarize the selected store
data = load(qc_mat_path, 'results');
qc = data.results;

if isempty(representative_window_index)
  representative_window_index = ceil(size(qc.windows_sec, 1) / 2);
end
representative_window_index = max(1, min(size(qc.windows_sec, 1), round(representative_window_index)));
time_range = qc.windows_sec(representative_window_index, :).';

store_qc = find_store_qc_local(qc, eeg_store);
rec_idx = [];
drop_idx = [];
if ~isempty(store_qc)
  rec_idx = store_qc.recommendations.recommended_indices(:).';
  drop_idx = find(store_qc.recommendations.drop_mask(:));
end

fprintf('block_name: %s\n', qc.block_name);
fprintf('pair_name: %s\n', pair_name);
fprintf('representative_window_index: %d\n', representative_window_index);
fprintf('representative_window: %.0f-%.0f s\n', time_range(1), time_range(2));
fprintf('recommended channels: %s\n', strjoin(cellstr(channel_labels(rec_idx)), ', '));
fprintf('drop channels: %s\n', strjoin(cellstr(channel_labels(drop_idx)), ', '));

%% Load TDT headers and the representative Raw/EEG window for this pair
blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);
[thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);

[raw_eeg, raw_fs] = load_store_window_local(blkdir, thead, char(raw_store), time_range);
[filt_eeg, filt_fs] = load_store_window_local(blkdir, thead, char(eeg_store), time_range);

fprintf('Loaded representative window for %s / %s\n', raw_store, eeg_store);
fprintf('raw size: [%d x %d] @ %.3f Hz\n', size(raw_eeg, 1), size(raw_eeg, 2), raw_fs);
fprintf('filt size: [%d x %d] @ %.3f Hz\n', size(filt_eeg, 1), size(filt_eeg, 2), filt_fs);

%% Compute the aggregate Raw PSD across all sampled windows
[agg_ff_hz, agg_raw_mean_db] = compute_aggregate_raw_psd_local(blkdir, thead, char(raw_store), qc.windows_sec);

fprintf('Aggregate Raw PSD computed for %s from %d sampled windows\n', raw_store, size(qc.windows_sec, 1));

%% Compute the same secondary metrics the dashboard uses
[raw_line_score, line_harmonics] = compute_line_artifact_score_local(raw_eeg, raw_fs);
[filt_line_score, ~] = compute_line_artifact_score_local(filt_eeg, filt_fs);
raw_broadband = compute_band_power_by_channel_local(raw_eeg, raw_fs, [1 min(max_hz, raw_fs / 2 - 1)]);
filt_broadband = compute_band_power_by_channel_local(filt_eeg, filt_fs, [1 min(max_hz, filt_fs / 2 - 1)]);
raw_rms = compute_rms_by_channel_local(raw_eeg);
filt_rms = compute_rms_by_channel_local(filt_eeg);
[raw_motion, motion_tt] = compute_motion_band_trace_local(raw_eeg, raw_fs);
[filt_motion, ~] = compute_motion_band_trace_local(filt_eeg, filt_fs);
raw_motion_med = median(log10(raw_motion + eps), 2, 'omitnan');
filt_motion_med = median(log10(filt_motion + eps), 2, 'omitnan');
filt_corr = compute_pairwise_corr_local(filt_eeg);
[trace_eeg, trace_tt] = extract_center_trace_segment_local(raw_eeg, raw_fs, trace_segment_sec);

%% Define the paired region colors used in the current dashboard
region_base_colors = hsv(6);
region_colors = zeros(12, 3);
region_colors(1:2:end, :) = region_base_colors;
region_colors(2:2:end, :) = max(0, 0.85 * region_base_colors);

assignin('base', 'region_colors', region_colors);
assignin('base', 'channel_labels', channel_labels);

%% Quick dev figure in the MATLAB session
fig = figure('Color', 'w', 'Position', [100 100 1800 980]);
tl = tiledlayout(fig, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

ax = nexttile(tl);
plot_aggregate_raw_psd_local(ax, agg_ff_hz, agg_raw_mean_db, region_colors, max_hz);
title(ax, sprintf('%s aggregate PSD | %d sampled windows', raw_store, size(qc.windows_sec, 1)), 'Interpreter', 'none');
xlabel(ax, 'Frequency (Hz)');
ylabel(ax, 'Mean Welch PSD (dB)');

ax = nexttile(tl);
draw_channel_legend_local(ax, channel_labels, region_colors, rec_idx, drop_idx);

ax = nexttile(tl);
plot_stacked_trace_panel_local(ax, trace_tt, trace_eeg, channel_labels, region_colors, ...
  sprintf('%s stacked traces | centered %.0f s sample', raw_store, trace_segment_sec));

ax = nexttile(tl);
imagesc(ax, filt_corr, [-1 1]);
axis(ax, 'square');
colorbar(ax);
title(ax, sprintf('%s cross-correlation | representative window', eeg_store), 'Interpreter', 'none');
xticks(ax, 1:numel(channel_labels));
yticks(ax, 1:numel(channel_labels));
xticklabels(ax, cellstr(channel_labels));
yticklabels(ax, cellstr(channel_labels));
xtickangle(ax, 45);
xlabel(ax, 'Channel');
ylabel(ax, 'Channel');

sgtitle(fig, sprintf('%s | %s/%s | quick workbench view', block_name, raw_store, eeg_store), 'Interpreter', 'none');

%% Export the current quick workbench figure
quick_png = fullfile(out_root, sprintf('dev_workbench_%s_%s_%s.png', char(block_name), char(raw_store), char(eeg_store)));
exportgraphics(fig, quick_png, 'Resolution', 180);
disp(quick_png);

%% Optional: run the full production dashboard export for this block
if run_full_dashboard_export
  render_raw_filtered_psd_qc_figures_2024a(block_name, qc_mat_path, representative_window_index);
else
  fprintf('Skipping full production dashboard export because run_full_dashboard_export=false\n');
end

%% Show the latest exported dashboard path for the selected pair
pair_png = fullfile(out_root, sprintf('psd_qc_pair_%s_%s_%s_4x3.png', char(block_name), char(raw_store), char(eeg_store)));
disp(pair_png);

%% Local helper functions
function store_qc = find_store_qc_local(qc, store_name)
  store_qc = [];
  for ii = 1:numel(qc.store_results)
    if qc.store_results{ii}.store_name == store_name
      store_qc = qc.store_results{ii};
      return
    end
  end
end

function [eeg, fs] = load_store_window_local(blkdir, thead, store_name, time_range)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(time_range);
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  eeg = double(tdat.streams.(store_name).data);
  fs = double(tdat.streams.(store_name).fs);
end

function [ff_hz, mean_pxx_db] = compute_aggregate_raw_psd_local(blkdir, thead, raw_store, windows_sec)
  all_pxx = [];
  ff_hz = [];
  for ww = 1:size(windows_sec, 1)
    [eeg, fs] = load_store_window_local(blkdir, thead, raw_store, windows_sec(ww, :).');
    [pxx_lin, ff_hz] = compute_psd_lin_local(eeg, fs);
    if isempty(all_pxx)
      all_pxx = nan([size(pxx_lin), size(windows_sec, 1)]);
    end
    all_pxx(:, :, ww) = pxx_lin;
  end
  mean_pxx = mean(all_pxx, 3, 'omitnan');
  mean_pxx_db = 10 * log10(mean_pxx + eps);
end

function [pxx_lin, ff_hz] = compute_psd_lin_local(eeg, fs)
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

function plot_aggregate_raw_psd_local(ax, ff_hz, mean_pxx_db, region_colors, max_hz)
  hold(ax, 'on');
  for cc = 1:size(mean_pxx_db, 2)
    plot(ax, ff_hz, mean_pxx_db(:, cc), 'Color', region_colors(cc, :), 'LineWidth', 2.6);
  end
  hold(ax, 'off');
  xlim(ax, [0 max_hz]);
  grid(ax, 'on');
end

function draw_channel_legend_local(ax, channel_labels, chan_colors, rec_idx, drop_idx)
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
      plot(ax, [x0(col), x0(col) + 0.11], [y(row), y(row)], '-', ...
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

function [trace_eeg, trace_tt] = extract_center_trace_segment_local(eeg, fs, seg_sec)
  n_samp = size(eeg, 2);
  seg_len = min(n_samp, max(1, round(seg_sec * fs)));
  start_idx = max(1, floor((n_samp - seg_len) / 2) + 1);
  idx = start_idx:(start_idx + seg_len - 1);
  stride = max(1, ceil(numel(idx) / 24000));
  idx = idx(1:stride:end);
  trace_eeg = eeg(:, idx);
  trace_tt = ((idx - idx(1)) / fs).';
end

function plot_stacked_trace_panel_local(ax, tt, eeg, channel_labels, chan_colors, ttl)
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

function rms_vals = compute_rms_by_channel_local(eeg)
  centered = eeg - median(eeg, 2);
  rms_vals = sqrt(mean(centered.^2, 2));
end

function band_power_db = compute_band_power_by_channel_local(eeg, fs, band_hz)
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

function [line_score, harmonics] = compute_line_artifact_score_local(eeg, fs)
  harmonics = [60 120 180];
  nfft = min(2^14, 2^floor(log2(size(eeg, 2))));
  if isempty(nfft) || nfft < 256
    nfft = min(size(eeg, 2), 256);
  end
  line_score = nan(size(eeg, 1), 1);
  for cc = 1:size(eeg, 1)
    [pxx, ff] = pwelch(double(eeg(cc, :) - median(eeg(cc, :))), nfft, [], [], fs);
    score = 0;
    for hh = 1:numel(harmonics)
      f0 = harmonics(hh);
      peak_mask = ff >= (f0 - 0.75) & ff <= (f0 + 0.75);
      flank_mask = (ff >= (f0 - 3) & ff <= (f0 - 1.5)) | (ff >= (f0 + 1.5) & ff <= (f0 + 3));
      if any(peak_mask) && any(flank_mask)
        score = score + 10 * log10(mean(pxx(peak_mask)) + eps) - 10 * log10(mean(pxx(flank_mask)) + eps);
      end
    end
    line_score(cc) = score;
  end
end

function [band_power, tt] = compute_motion_band_trace_local(eeg, fs)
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

function C = compute_pairwise_corr_local(eeg)
  decim = max(1, floor(size(eeg, 2) / 50000));
  x = eeg(:, 1:decim:end);
  x = x - median(x, 2);
  C = corrcoef(x.', 'Rows', 'pairwise');
end
