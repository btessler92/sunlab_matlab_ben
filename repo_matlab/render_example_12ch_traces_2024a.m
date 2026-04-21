function outputs = render_example_12ch_traces_2024a(block_name, pair_name, qc_mat_path, window_index, segment_sec)
% Render a simple example figure showing all 12 signals for one sampled segment.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || pair_name == ""
    pair_name = "A";
  end
  if nargin < 3 || qc_mat_path == ""
    qc_mat_path = fullfile('/Users/benjamin/Downloads', sprintf('channel_qc_%s.mat', char(block_name)));
  end
  if nargin < 4 || isempty(window_index)
    data = load(qc_mat_path, 'results');
    window_index = ceil(size(data.results.windows_sec, 1) / 2);
  end
  if nargin < 5 || isempty(segment_sec)
    segment_sec = 60;
  end

  data = load(qc_mat_path, 'results');
  qc = data.results;
  window_index = max(1, min(size(qc.windows_sec, 1), round(window_index)));

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);

  raw_store = "Raw" + pair_name;
  eeg_store = "EEG" + pair_name;
  pair_window = qc.windows_sec(window_index, :);
  time_range = choose_center_segment(pair_window, segment_sec);

  [raw_eeg, raw_fs] = load_store_window(blkdir, thead, char(raw_store), time_range);
  [filt_eeg, filt_fs] = load_store_window(blkdir, thead, char(eeg_store), time_range);

  n_chan = size(raw_eeg, 1);
  chan_colors = hsv(n_chan);
  channel_labels = get_display_channel_labels_2024a(n_chan);

  [raw_plot, raw_tt] = downsample_for_plot(raw_eeg, raw_fs, 24000);
  [filt_plot, filt_tt] = downsample_for_plot(filt_eeg, filt_fs, 24000);

  fig = figure('Visible', 'off', 'Position', [100 100 1900 1200]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

  ax = nexttile(tl);
  plot_stacked_traces(ax, raw_plot, raw_tt, channel_labels, chan_colors, char(raw_store));
  title(ax, sprintf('%s stacked traces | representative sampled %.0f s segment | median-centered, common offset scale', ...
    raw_store, time_range(2) - time_range(1)), 'Interpreter', 'none');

  ax = nexttile(tl);
  plot_stacked_traces(ax, filt_plot, filt_tt, channel_labels, chan_colors, char(eeg_store));
  title(ax, sprintf('%s stacked traces | representative sampled %.0f s segment | median-centered, common offset scale', ...
    eeg_store, time_range(2) - time_range(1)), 'Interpreter', 'none');

  ax = nexttile(tl);
  imagesc(ax, raw_tt, 1:n_chan, zscore_rows(raw_plot));
  axis(ax, 'xy');
  colorbar(ax);
  title(ax, sprintf('%s heatmap | same %.0f s segment | row-wise z-scored for visibility', raw_store, time_range(2) - time_range(1)), ...
    'Interpreter', 'none');
  xlabel(ax, 'Time (s)');
  ylabel(ax, 'Channel');
  yticks(ax, 1:n_chan);
  yticklabels(ax, cellstr(channel_labels));

  ax = nexttile(tl);
  imagesc(ax, filt_tt, 1:n_chan, zscore_rows(filt_plot));
  axis(ax, 'xy');
  colorbar(ax);
  title(ax, sprintf('%s heatmap | same %.0f s segment | row-wise z-scored for visibility', eeg_store, time_range(2) - time_range(1)), ...
    'Interpreter', 'none');
  xlabel(ax, 'Time (s)');
  ylabel(ax, 'Channel');
  yticks(ax, 1:n_chan);
  yticklabels(ax, cellstr(channel_labels));

  sgtitle(fig, sprintf('%s | %s vs %s | example 12-channel traces from sampled QC window %d | %.0f-%.0f s', ...
    qc.block_name, raw_store, eeg_store, window_index, time_range(1), time_range(2)), 'Interpreter', 'none');

  png_path = fullfile('/Users/benjamin/Downloads', ...
    sprintf('example_12ch_traces_%s_%s_%s_%ds.png', char(qc.block_name), char(raw_store), char(eeg_store), round(segment_sec)));
  exportgraphics(fig, png_path, 'Resolution', 180);

  outputs = struct();
  outputs.block_name = string(block_name);
  outputs.pair_name = string(pair_name);
  outputs.window_index = window_index;
  outputs.time_range_sec = time_range;
  outputs.png_path = string(png_path);
  print_outputs(outputs);
end

function time_range = choose_center_segment(pair_window, segment_sec)
  full_len = pair_window(2) - pair_window(1);
  seg_len = min(segment_sec, full_len);
  center_t = mean(pair_window);
  t1 = center_t - seg_len / 2;
  t2 = center_t + seg_len / 2;
  if t1 < pair_window(1)
    t1 = pair_window(1);
    t2 = t1 + seg_len;
  end
  if t2 > pair_window(2)
    t2 = pair_window(2);
    t1 = t2 - seg_len;
  end
  time_range = [t1; t2];
end

function plot_stacked_traces(ax, eeg, tt, channel_labels, chan_colors, store_name)
  centered = eeg - median(eeg, 2);
  trace_scale = prctile(abs(centered(:)), 95);
  if ~isfinite(trace_scale) || trace_scale <= 0
    trace_scale = 1;
  end
  spacing = 4 * trace_scale;

  hold(ax, 'on');
  n_chan = size(centered, 1);
  for cc = 1:n_chan
    y = centered(cc, :) + (n_chan - cc) * spacing;
    plot(ax, tt, y, 'Color', chan_colors(cc, :), 'LineWidth', 0.8);
  end
  hold(ax, 'off');
  xlabel(ax, 'Time (s)');
  ylabel(ax, sprintf('%s channels', store_name), 'Interpreter', 'none');
  ytick_vals = (0:(n_chan - 1)) * spacing;
  yticks(ax, ytick_vals);
  yticklabels(ax, cellstr(flip(channel_labels)));
  grid(ax, 'on');
end

function [eeg_plot, tt] = downsample_for_plot(eeg, fs, max_points)
  n_samp = size(eeg, 2);
  stride = max(1, ceil(n_samp / max_points));
  idx = 1:stride:n_samp;
  eeg_plot = eeg(:, idx);
  tt = (idx - 1) / fs;
end

function vals = zscore_rows(x)
  mu = mean(x, 2, 'omitnan');
  sd = std(x, 0, 2, 'omitnan');
  sd(sd == 0 | ~isfinite(sd)) = 1;
  vals = (x - mu) ./ sd;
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

function safe_close(fig)
  if ~isempty(fig) && isgraphics(fig)
    close(fig);
  end
end

function print_outputs(outputs)
  fprintf('Rendered example 12-channel traces for %s | pair %s\n', outputs.block_name, outputs.pair_name);
  fprintf('Representative segment: %.0f-%.0f s\n', outputs.time_range_sec(1), outputs.time_range_sec(2));
  fprintf('- png: %s\n', outputs.png_path);
end
