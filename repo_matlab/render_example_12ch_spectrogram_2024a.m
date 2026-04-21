function outputs = render_example_12ch_spectrogram_2024a(block_name, pair_name, qc_mat_path, window_index, segment_sec)
% Render a 12-channel spectrogram sheet for one sampled QC segment.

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

  eeg_store = "EEG" + pair_name;
  pair_window = qc.windows_sec(window_index, :);
  time_range = choose_center_segment(pair_window, segment_sec);

  [filt_eeg, filt_fs] = load_store_window(blkdir, thead, char(eeg_store), time_range);
  [filt_eeg, filt_fs] = reduce_for_display_spectrogram(filt_eeg, filt_fs);

  n_chan = size(filt_eeg, 1);
  channel_labels = get_display_channel_labels_2024a(n_chan);
  region_colors = paired_region_colors(n_chan);

  win_sec = 0.75;
  ovl_frac = 0.85;
  max_hz = min(160, filt_fs / 2 - 1);

  fig = figure('Visible', 'off', 'Position', [100 60 1800 1500], 'Color', 'w');
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 6, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

  clim = [];
  specs = cell(n_chan, 1);
  freqs = cell(n_chan, 1);
  times = cell(n_chan, 1);
  for cc = 1:n_chan
    [specs{cc}, freqs{cc}, times{cc}] = compute_one_spectrogram(filt_eeg(cc, :), filt_fs, win_sec, ovl_frac, max_hz);
    vv = specs{cc}(isfinite(specs{cc}));
    if ~isempty(vv)
      lo = prctile(vv, 10);
      hi = prctile(vv, 98);
      if isempty(clim)
        clim = [lo hi];
      else
        clim = [min(clim(1), lo), max(clim(2), hi)];
      end
    end
  end
  if isempty(clim) || any(~isfinite(clim)) || clim(1) == clim(2)
    clim = [-80 -20];
  end

  last_ax = [];
  for cc = 1:n_chan
    ax = nexttile(tl);
    imagesc(ax, times{cc}, freqs{cc}, specs{cc}, clim);
    axis(ax, 'xy');
    ylim(ax, [0 max_hz]);
    title(ax, char(channel_labels(cc)), 'Color', region_colors(cc, :), 'Interpreter', 'none');
    xlabel(ax, 'Time (s)');
    ylabel(ax, 'Hz');
    colormap(ax, turbo);
    last_ax = ax;
  end
  if ~isempty(last_ax)
    colorbar(last_ax);
  end

  sgtitle(fig, sprintf('%s | %s 12-channel spectrograms | sampled QC window %d | %.0f-%.0f s | %.0f s example segment', ...
    qc.block_name, eeg_store, window_index, time_range(1), time_range(2), time_range(2) - time_range(1)), ...
    'Interpreter', 'none');

  png_path = fullfile('/Users/benjamin/Downloads', ...
    sprintf('example_12ch_spectrogram_%s_%s_%ds.png', char(qc.block_name), char(eeg_store), round(segment_sec)));
  exportgraphics(fig, png_path, 'Resolution', 180);

  outputs = struct();
  outputs.block_name = string(block_name);
  outputs.pair_name = string(pair_name);
  outputs.window_index = window_index;
  outputs.time_range_sec = time_range;
  outputs.png_path = string(png_path);
  outputs.display_fs = filt_fs;
  print_outputs(outputs);
end

function [spec_db, ff_hz, tt] = compute_one_spectrogram(x, fs, win_sec, ovl_frac, max_hz)
  nwin = max(64, round(win_sec * fs));
  noverlap = round(ovl_frac * nwin);
  nfft = max(256, 2^nextpow2(nwin));
  [S, F, T] = spectrogram(double(x - median(x)), nwin, noverlap, nfft, fs, 'yaxis');
  keep = F <= max_hz;
  spec_db = 10 * log10(abs(S(keep, :)).^2 + eps);
  ff_hz = F(keep);
  tt = T;
end

function [eeg_small, fs_small] = reduce_for_display_spectrogram(eeg, fs)
  stride = max(1, round(fs / 1024));
  eeg_small = eeg(:, 1:stride:end);
  fs_small = fs / stride;
end

function region_colors = paired_region_colors(n_chan)
  base = hsv(6);
  region_colors = zeros(n_chan, 3);
  region_colors(1:2:end, :) = base;
  region_colors(2:2:end, :) = max(0, 0.85 * base);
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
  fprintf('Rendered example 12-channel spectrograms for %s | pair %s\n', outputs.block_name, outputs.pair_name);
  fprintf('Representative segment: %.0f-%.0f s | display fs %.2f Hz\n', ...
    outputs.time_range_sec(1), outputs.time_range_sec(2), outputs.display_fs);
  fprintf('- png: %s\n', outputs.png_path);
end
