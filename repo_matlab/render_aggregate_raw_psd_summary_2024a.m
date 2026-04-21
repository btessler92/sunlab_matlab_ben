function outputs = render_aggregate_raw_psd_summary_2024a(block_name, pair_name, qc_mat_path, max_hz)
% Render a simple aggregate Raw PSD summary across sampled QC windows.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || pair_name == ""
    pair_name = "A";
  end
  if nargin < 3 || qc_mat_path == ""
    qc_mat_path = fullfile('/Users/benjamin/Downloads', sprintf('channel_qc_%s.mat', char(block_name)));
  end
  if nargin < 4 || isempty(max_hz)
    max_hz = 160;
  end

  data = load(qc_mat_path, 'results');
  qc = data.results;

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);

  raw_store = "Raw" + pair_name;
  n_chan = 12;
  display_labels = get_display_channel_labels_2024a(n_chan);
  chan_colors = get_region_colors();
  chan_styles = get_side_linestyles();

  [ff_hz, mean_pxx_db, sem_pxx_db] = compute_aggregate_raw_psd(blkdir, thead, char(raw_store), qc.windows_sec);

  fig = figure('Visible', 'off', 'Position', [100 100 1850 900]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 2, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

  ax = nexttile(tl);
  hold(ax, 'on');
  for cc = 1:n_chan
    clr = chan_colors(cc, :);
    ls = chan_styles{cc};
    mu = mean_pxx_db(:, cc);
    se = sem_pxx_db(:, cc);
    plot(ax, ff_hz, mu, 'Color', clr, 'LineStyle', ls, 'LineWidth', 2.1);
    idx = ff_hz <= max_hz;
    xpatch = [ff_hz(idx); flipud(ff_hz(idx))];
    ypatch = [mu(idx) - se(idx); flipud(mu(idx) + se(idx))];
    patch(ax, xpatch, ypatch, clr, 'FaceAlpha', 0.09, 'EdgeColor', 'none', 'HandleVisibility', 'off');
  end
  hold(ax, 'off');
  xlim(ax, [0 max_hz]);
  xlabel(ax, 'Frequency (Hz)');
  ylabel(ax, 'Mean Welch PSD across sampled windows (dB)');
  title(ax, sprintf('%s aggregate PSD | mean across %d sampled QC windows | each window loaded separately then averaged in PSD space', ...
    raw_store, size(qc.windows_sec, 1)), 'Interpreter', 'none');
  grid(ax, 'on');

  ax = nexttile(tl);
  axis(ax, 'off');
  draw_region_side_legend(ax, display_labels, chan_colors, chan_styles, qc.windows_sec, max_hz, raw_store);

  sgtitle(fig, sprintf('%s | %s | aggregate Raw PSD summary | sampled-window average, not one single segment', ...
    qc.block_name, raw_store), 'Interpreter', 'none');

  png_path = fullfile('/Users/benjamin/Downloads', ...
    sprintf('aggregate_raw_psd_summary_%s_%s.png', char(qc.block_name), char(raw_store)));
  exportgraphics(fig, png_path, 'Resolution', 180);

  outputs = struct();
  outputs.block_name = string(block_name);
  outputs.raw_store = raw_store;
  outputs.n_windows = size(qc.windows_sec, 1);
  outputs.window_sec = median(qc.windows_sec(:, 2) - qc.windows_sec(:, 1));
  outputs.png_path = string(png_path);
  print_outputs(outputs);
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
  pxx_lin = nan(numel(0:(nfft/2)), size(eeg, 1));
  for cc = 1:size(eeg, 1)
    [pxx, ff_hz] = pwelch(double(eeg(cc, :) - median(eeg(cc, :))), nfft, [], [], fs);
    pxx_lin(:, cc) = pxx;
  end
end

function draw_region_side_legend(ax, display_labels, chan_colors, chan_styles, windows_sec, max_hz, raw_store)
  xlim(ax, [0 1]);
  ylim(ax, [0 1]);
  hold(ax, 'on');
  title(ax, 'How To Read This Figure', 'Interpreter', 'none', 'Visible', 'on');

  txt = {
    sprintf('%s only', raw_store)
    sprintf('X-axis limited to 0-%.0f Hz', max_hz)
    sprintf('Mean Welch PSD across %d sampled windows', size(windows_sec, 1))
    sprintf('Current sampled window length: %.0f s', median(windows_sec(:, 2) - windows_sec(:, 1)))
    'Solid = Left'
    'Dotted = Right'
    'One color per region pair'
    'Shaded band = +/- SEM across sampled windows'
    'This is an aggregate across windows, not one representative segment'
  };
  text(ax, 0.03, 0.96, strjoin(txt, newline), 'VerticalAlignment', 'top', ...
    'Interpreter', 'none', 'FontName', 'Courier');

  x0 = 0.55;
  y0 = 0.88;
  dy = 0.11;
  for cc = 1:numel(display_labels)
    yy = y0 - (cc - 1) * 0.06;
    plot(ax, [x0, x0 + 0.08], [yy, yy], 'Color', chan_colors(cc, :), ...
      'LineStyle', chan_styles{cc}, 'LineWidth', 2.5);
    text(ax, x0 + 0.1, yy, char(display_labels(cc)), 'Interpreter', 'none', ...
      'VerticalAlignment', 'middle');
  end
  hold(ax, 'off');
end

function chan_colors = get_region_colors()
  base = [
    0.90 0.25 0.20
    0.95 0.65 0.10
    0.70 0.80 0.20
    0.15 0.70 0.25
    0.15 0.55 0.90
    0.75 0.25 0.85
  ];
  chan_colors = repelem(base, 2, 1);
end

function chan_styles = get_side_linestyles()
  chan_styles = repmat({'-'}, 12, 1);
  chan_styles(2:2:end) = {':'};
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
  fprintf('Rendered aggregate Raw PSD summary for %s | %s\n', outputs.block_name, outputs.raw_store);
  fprintf('Sampled windows: %d | median sampled length: %.0f s\n', outputs.n_windows, outputs.window_sec);
  fprintf('- png: %s\n', outputs.png_path);
end
