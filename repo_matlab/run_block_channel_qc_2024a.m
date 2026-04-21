function results = run_block_channel_qc_2024a(block_name, sample_interval_sec, window_sec, make_figures, blkdir_override)
% Run sparse-window EEG channel QC on a raw TDT block.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || isempty(sample_interval_sec)
    sample_interval_sec = 7200;
  end
  if nargin < 3 || isempty(window_sec)
    window_sec = 60;
  end
  if nargin < 4 || isempty(make_figures)
    make_figures = true;
  end
  if nargin < 5
    blkdir_override = [];
  end

  repo_root = configure_headless_2024a();
  maxNumCompThreads(1);
  if ~isempty(blkdir_override)
    blkdir = char(string(blkdir_override));
  else
    blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  end
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  t0 = tic;
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);
  header_time_sec = toc(t0);
  block_duration_sec = double(thead.stopTime - thead.startTime);

  store_names = filter_eeg_store_names(thead);
  assert(~isempty(store_names), 'No EEG* stores found in %s', blkdir);

  windows_sec = build_sample_windows(block_duration_sec, sample_interval_sec, window_sec);
  store_results = cell(1, numel(store_names));

  compute_tic = tic;
  for ss = 1:numel(store_names)
    fprintf('QC store %s (%d/%d)\n', store_names{ss}, ss, numel(store_names));
    store_results{ss} = score_one_store(blkdir, thead, store_names{ss}, windows_sec);
  end
  compute_time_sec = toc(compute_tic);

  results = struct();
  results.block_name = string(block_name);
  results.block_dir = string(blkdir);
  results.header_time_sec = header_time_sec;
  results.block_duration_sec = block_duration_sec;
  results.sample_interval_sec = sample_interval_sec;
  results.window_sec = window_sec;
  results.windows_sec = windows_sec;
  results.store_results = store_results;
  results.compute_time_sec = compute_time_sec;
  save_tic = tic;
  results.output_mat = save_results_mat(results);
  results.save_mat_sec = toc(save_tic);

  if make_figures
    save_summary_pngs(results);
  end
  print_results(results);
end

function store_result = score_one_store(blkdir, thead, store_name, windows_sec)
  metrics_by_window = cell(size(windows_sec, 1), 1);
  load_times = nan(size(windows_sec, 1), 1);
  metric_times = nan(size(windows_sec, 1), 1);
  metric_breakdown = cell(size(windows_sec, 1), 1);
  channel_labels = strings(0, 1);

  for ww = 1:size(windows_sec, 1)
    fprintf('  window %d/%d | %.0f-%.0f s\n', ww, size(windows_sec, 1), windows_sec(ww, 1), windows_sec(ww, 2));
    [eeg, fs, labels, load_times(ww)] = load_store_window(blkdir, thead, store_name, windows_sec(ww, :).');
    if isempty(channel_labels)
      channel_labels = labels;
    end
    metric_tic = tic;
    [metrics_by_window{ww}, metric_breakdown{ww}] = compute_window_metrics(eeg, fs);
    metric_times(ww) = toc(metric_tic);
  end

  agg_tic = tic;
  aggregate = aggregate_metrics(metrics_by_window);
  aggregate_sec = toc(agg_tic);
  rec_tic = tic;
  recommendations = make_recommendations(aggregate, channel_labels);
  recommendation_sec = toc(rec_tic);

  timing = struct();
  timing.window_metric_sec = metric_times;
  timing.window_metric_breakdown = metric_breakdown;
  timing.aggregate_sec = aggregate_sec;
  timing.recommendation_sec = recommendation_sec;
  timing.metric_total_sec = sum(metric_times);
  timing.center_spike_sec = sum(cellfun(@(t) t.center_spike_sec, metric_breakdown));
  timing.corr_sec = sum(cellfun(@(t) t.corr_sec, metric_breakdown));
  timing.dropout_sec = sum(cellfun(@(t) t.dropout_sec, metric_breakdown));
  timing.transient_sec = sum(cellfun(@(t) t.transient_sec, metric_breakdown));
  timing.spectral_sec = sum(cellfun(@(t) t.spectral_sec, metric_breakdown));

  store_result = struct();
  store_result.store_name = string(store_name);
  store_result.channel_labels = channel_labels;
  store_result.windows_sec = windows_sec;
  store_result.window_load_sec = load_times;
  store_result.metrics_by_window = metrics_by_window;
  store_result.aggregate = aggregate;
  store_result.recommendations = recommendations;
  store_result.timing = timing;
end

function [eeg, fs, labels, load_elapsed] = load_store_window(blkdir, thead, store_name, time_range)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(time_range);
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);

  t0 = tic;
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  load_elapsed = toc(t0);

  eeg = double(tdat.streams.(store_name).data);
  fs = double(tdat.streams.(store_name).fs);
  labels = compose("%s_%02d", string(store_name), (1:size(eeg, 1)).');
end

function [metrics, timing] = compute_window_metrics(eeg, fs)
  n_chan = size(eeg, 1);
  t_stage = tic;
  centered = eeg - median(eeg, 2);
  rms_val = sqrt(mean(centered.^2, 2));
  mad_std = 1.4826 * mad(centered, 1, 2);

  spike_frac = nan(n_chan, 1);
  for cc = 1:n_chan
    thr = max(1e-6, 8 * mad_std(cc));
    spike_frac(cc) = mean(abs(centered(cc, :)) > thr);
  end
  center_spike_sec = toc(t_stage);

  t_stage = tic;
  corr_to_median = compute_corr_to_store_median(centered);
  corr_sec = toc(t_stage);
  t_stage = tic;
  dropout_frac = compute_dropout_frac(centered, fs);
  dropout_sec = toc(t_stage);
  t_stage = tic;
  [burst_frac, burst_peak_z, diff_burst_frac, diff_burst_peak_z] = compute_transient_artifact_metrics(centered, fs);
  transient_sec = toc(t_stage);

  t_stage = tic;
  [line_noise_db, hf_noise_db, band_low_db] = compute_spectral_metrics(centered, fs);
  spectral_sec = toc(t_stage);

  metrics = struct();
  metrics.rms = rms_val(:);
  metrics.mad_std = mad_std(:);
  metrics.spike_frac = spike_frac(:);
  metrics.corr_to_median = corr_to_median(:);
  metrics.dropout_frac = dropout_frac(:);
  metrics.burst_frac = burst_frac(:);
  metrics.burst_peak_z = burst_peak_z(:);
  metrics.diff_burst_frac = diff_burst_frac(:);
  metrics.diff_burst_peak_z = diff_burst_peak_z(:);
  metrics.line_noise_db = line_noise_db(:);
  metrics.hf_noise_db = hf_noise_db(:);
  metrics.band_low_db = band_low_db(:);

  timing = struct( ...
    'center_spike_sec', center_spike_sec, ...
    'corr_sec', corr_sec, ...
    'dropout_sec', dropout_sec, ...
    'transient_sec', transient_sec, ...
    'spectral_sec', spectral_sec);
end

function corr_to_median = compute_corr_to_store_median(centered)
  decim = max(1, floor(size(centered, 2) / 50000));
  x = centered(:, 1:decim:end);
  medsig = median(x, 1);
  corr_to_median = nan(size(x, 1), 1);
  for cc = 1:size(x, 1)
    xi = x(cc, :).';
    if all(~isfinite(xi)) || std(xi) == 0 || std(medsig(:)) == 0
      corr_to_median(cc) = 0;
    else
      c = corrcoef(xi, medsig(:), 'Rows', 'complete');
      corr_to_median(cc) = c(1, 2);
    end
  end
end

function dropout_frac = compute_dropout_frac(centered, fs)
  bin_len = max(1, round(fs));
  n_chan = size(centered, 1);
  n_bins = floor(size(centered, 2) / bin_len);
  dropout_frac = zeros(n_chan, 1);
  if n_bins < 2
    return
  end

  x = centered(:, 1:(n_bins * bin_len));
  x = reshape(x, n_chan, bin_len, n_bins);
  bin_std = squeeze(std(x, 0, 2));
  if isvector(bin_std)
    bin_std = bin_std(:);
  end

  for cc = 1:n_chan
    med_std = median(bin_std(cc, :), 'omitnan');
    thr = max(1e-8, 0.05 * med_std);
    dropout_frac(cc) = mean(bin_std(cc, :) < thr);
  end
end

function [burst_frac, burst_peak_z, diff_burst_frac, diff_burst_peak_z] = compute_transient_artifact_metrics(centered, fs)
  n_chan = size(centered, 1);
  bin_sec = 0.25;
  bin_len = max(8, round(bin_sec * fs));
  n_bins = floor(size(centered, 2) / bin_len);

  burst_frac = zeros(n_chan, 1);
  burst_peak_z = zeros(n_chan, 1);
  diff_burst_frac = zeros(n_chan, 1);
  diff_burst_peak_z = zeros(n_chan, 1);
  if n_bins < 4
    return
  end

  x = centered(:, 1:(n_bins * bin_len));
  x = reshape(x, n_chan, bin_len, n_bins);
  bin_rms = squeeze(sqrt(mean(x.^2, 2)));
  if isvector(bin_rms)
    bin_rms = bin_rms(:);
  end

  dx = diff(x, 1, 2);
  diff_rms = squeeze(sqrt(mean(dx.^2, 2)));
  if isvector(diff_rms)
    diff_rms = diff_rms(:);
  end

  for cc = 1:n_chan
    z1 = local_robust_z(log10(bin_rms(cc, :) + eps));
    z2 = local_robust_z(log10(diff_rms(cc, :) + eps));
    burst_frac(cc) = mean(z1 > 6);
    burst_peak_z(cc) = max(z1);
    diff_burst_frac(cc) = mean(z2 > 6);
    diff_burst_peak_z(cc) = max(z2);
  end
end

function [line_noise_db, hf_noise_db, band_low_db] = compute_spectral_metrics(centered, fs)
  n_chan = size(centered, 1);
  nfft = min(2^14, 2^floor(log2(size(centered, 2))));
  if isempty(nfft) || nfft < 256
    nfft = min(size(centered, 2), 256);
  end

  [f0_hz, ~, ff_hz] = sunlab.eeg.find_linenoiseF0(centered, fs, 60);
  if isempty(f0_hz) || ~isfinite(f0_hz)
    f0_hz = 60;
  end
  harms = f0_hz .* (1:3);
  harms = harms(harms < min(200, fs / 2 - 1));

  line_noise_db = nan(n_chan, 1);
  hf_noise_db = nan(n_chan, 1);
  band_low_db = nan(n_chan, 1);

  for cc = 1:n_chan
    [pxx, ff_hz] = pwelch(centered(cc, :), nfft, [], [], fs);
    pxx = pxx(:);

    line_power = 0;
    flank_power = 0;
    for hh = 1:numel(harms)
      line_mask = abs(ff_hz - harms(hh)) <= 1;
      flank_mask = abs(ff_hz - harms(hh)) <= 4 & ~line_mask;
      line_power = line_power + sum(pxx(line_mask));
      flank_power = flank_power + sum(pxx(flank_mask));
    end
    line_noise_db(cc) = 10 * log10((line_power + eps) / (flank_power + eps));

    low_mask = ff_hz >= 5 & ff_hz <= 40;
    hf_mask = ff_hz >= 80 & ff_hz <= min(200, fs / 2 - 1);
    band_low_db(cc) = 10 * log10(sum(pxx(low_mask)) + eps);
    hf_noise_db(cc) = 10 * log10((sum(pxx(hf_mask)) + eps) / (sum(pxx(low_mask)) + eps));
  end
end

function aggregate = aggregate_metrics(metrics_by_window)
  fields = fieldnames(metrics_by_window{1});
  aggregate = struct();
  for ff = 1:numel(fields)
    metric_cells = cellfun(@(m) m.(fields{ff}), metrics_by_window, 'UniformOutput', false);
    metric_vals = cat(2, metric_cells{:});
    aggregate.(fields{ff}) = median(metric_vals, 2, 'omitnan');
    aggregate.([fields{ff} '_by_window']) = metric_vals;
  end

  log_rms = log10(aggregate.rms + eps);
  amp_deviation = abs(log_rms - median(log_rms, 'omitnan'));

  score_terms = [ ...
    robust_badness(aggregate.line_noise_db), ...
    robust_badness(aggregate.hf_noise_db), ...
    robust_badness(aggregate.spike_frac), ...
    robust_badness(aggregate.dropout_frac), ...
    robust_badness(aggregate.burst_frac), ...
    robust_badness(aggregate.burst_peak_z), ...
    robust_badness(aggregate.diff_burst_frac), ...
    robust_badness(aggregate.diff_burst_peak_z), ...
    robust_badness(amp_deviation), ...
    robust_goodness(aggregate.corr_to_median)];

  aggregate.amp_deviation = amp_deviation;
  aggregate.score_terms = score_terms;
  aggregate.combined_score = sum(score_terms, 2, 'omitnan');
end

function recommendations = make_recommendations(aggregate, channel_labels)
  score_z = robust_z(aggregate.combined_score);
  line_z = robust_z(aggregate.line_noise_db);
  hf_z = robust_z(aggregate.hf_noise_db);
  drop_z = robust_z(aggregate.dropout_frac);
  burst_frac_z = robust_z(aggregate.burst_frac);
  burst_peak_z = robust_z(aggregate.burst_peak_z);
  diff_burst_frac_z = robust_z(aggregate.diff_burst_frac);
  diff_burst_peak_z = robust_z(aggregate.diff_burst_peak_z);
  amp_z = robust_z(aggregate.amp_deviation);
  corr_z = robust_z(-aggregate.corr_to_median);

  severe_flag_count = ...
    (line_z > 2.5) + ...
    (hf_z > 2.5) + ...
    (drop_z > 2.5) + ...
    (burst_frac_z > 2.5) + ...
    (burst_peak_z > 2.5) + ...
    (diff_burst_frac_z > 2.5) + ...
    (diff_burst_peak_z > 2.5) + ...
    (amp_z > 2.5) + ...
    (corr_z > 2.5);

  drop_mask = score_z > 2 | severe_flag_count >= 2;
  keep_mask = ~drop_mask;

  [~, order] = sort(aggregate.combined_score, 'ascend', 'MissingPlacement', 'last');
  recommended_idx = order(keep_mask(order));
  recommended_idx = recommended_idx(1:min(2, numel(recommended_idx)));

  recommendations = struct();
  recommendations.score_z = score_z;
  recommendations.severe_flag_count = severe_flag_count;
  recommendations.drop_mask = drop_mask;
  recommendations.keep_mask = keep_mask;
  recommendations.ranked_channels = channel_labels(order);
  recommendations.ranked_indices = order;
  recommendations.recommended_indices = recommended_idx;
  recommendations.recommended_channels = channel_labels(recommended_idx);
  recommendations.drop_channels = channel_labels(drop_mask);
end

function save_summary_pngs(results)
  [out_root, ~, ~] = fileparts(fileparts(fileparts(mfilename('fullpath'))));
  for ss = 1:numel(results.store_results)
    r = results.store_results{ss};
    png_path = fullfile(out_root, sprintf('channel_qc_%s_%s.png', char(results.block_name), char(r.store_name)));
    fig = figure('Visible', 'off', 'Position', [100 100 1400 900]);
    cleanup = onCleanup(@() safe_close(fig));
    tl = tiledlayout(fig, 2, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

    ax1 = nexttile(tl);
    line_cells = cellfun(@(m) m.line_noise_db, r.metrics_by_window, 'UniformOutput', false);
    imagesc(ax1, cat(2, line_cells{:}));
    colorbar(ax1);
    title(ax1, sprintf('%s line-noise score by window', r.store_name), 'Interpreter', 'none');
    ylabel(ax1, 'Channel');
    xticks(ax1, 1:size(results.windows_sec, 1));
    yticklabels(ax1, cellstr(r.channel_labels));
    set(ax1, 'YTick', 1:numel(r.channel_labels));

    ax2 = nexttile(tl);
    bar(ax2, r.aggregate.combined_score);
    hold(ax2, 'on');
    bad_idx = find(r.recommendations.drop_mask);
    scatter(ax2, bad_idx, r.aggregate.combined_score(bad_idx), 50, 'r', 'filled');
    good_idx = r.recommendations.recommended_indices;
    scatter(ax2, good_idx, r.aggregate.combined_score(good_idx), 60, 'g', 'filled');
    hold(ax2, 'off');
    title(ax2, sprintf('%s combined QC score (lower is better)', r.store_name), 'Interpreter', 'none');
    ylabel(ax2, 'Combined badness');
    xticks(ax2, 1:numel(r.channel_labels));
    xticklabels(ax2, cellstr(r.channel_labels));
    xtickangle(ax2, 45);

    sgtitle(fig, sprintf('%s | sample interval %.1f h | window %.1f min', ...
      results.block_name, results.sample_interval_sec / 3600, results.window_sec / 60), ...
      'Interpreter', 'none');
    exportgraphics(fig, png_path);
    r.summary_png = string(png_path); %#ok<NASGU>
  end
end

function output_mat = save_results_mat(results)
  [out_root, ~, ~] = fileparts(fileparts(fileparts(mfilename('fullpath'))));
  output_mat = fullfile(out_root, sprintf('channel_qc_%s.mat', char(results.block_name)));
  save(output_mat, 'results');
end

function print_results(results)
  fprintf('Channel QC target: %s\n', results.block_dir);
  fprintf('Header discovery: %.3f s\n', results.header_time_sec);
  fprintf('Block duration: %.1f s (%.2f h)\n', ...
    results.block_duration_sec, results.block_duration_sec / 3600);
  fprintf('Sample interval: %.1f h | window: %.1f min | sampled windows: %d\n\n', ...
    results.sample_interval_sec / 3600, results.window_sec / 60, size(results.windows_sec, 1));
  fprintf('Saved results: %s\n\n', results.output_mat);

  for ss = 1:numel(results.store_results)
    r = results.store_results{ss};
    fprintf('Store %s\n', r.store_name);
    fprintf('  window loads: [%s] s\n', strjoin(compose('%.3f', r.window_load_sec.'), ', '));
    fprintf('  recommended channels: %s\n', strjoin(cellstr(r.recommendations.recommended_channels), ', '));
    if isempty(r.recommendations.drop_channels)
      fprintf('  drop channels: none\n');
    else
      fprintf('  drop channels: %s\n', strjoin(cellstr(r.recommendations.drop_channels), ', '));
    end
    fprintf('  ranking:\n');
    for ii = 1:numel(r.recommendations.ranked_indices)
      idx = r.recommendations.ranked_indices(ii);
      fprintf('    %2d. %s | score %.3f | corr %.3f | line %.3f dB | hf %.3f dB | dropout %.3f\n', ...
        ii, r.channel_labels(idx), r.aggregate.combined_score(idx), ...
        r.aggregate.corr_to_median(idx), r.aggregate.line_noise_db(idx), ...
        r.aggregate.hf_noise_db(idx), r.aggregate.dropout_frac(idx));
    end
    fprintf('\n');
  end
end

function z = robust_badness(x)
  z = max(robust_z(x), 0);
end

function z = robust_goodness(x)
  z = max(robust_z(-x), 0);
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

function windows_sec = build_sample_windows(block_duration_sec, sample_interval_sec, window_sec)
  centers = 0:sample_interval_sec:block_duration_sec;
  if centers(end) < block_duration_sec
    centers(end + 1) = block_duration_sec; %#ok<AGROW>
  end
  halfw = window_sec / 2;
  windows_sec = zeros(numel(centers), 2);
  for ii = 1:numel(centers)
    t0 = max(0, centers(ii) - halfw);
    t1 = min(block_duration_sec, centers(ii) + halfw);
    if (t1 - t0) < window_sec
      if t0 <= 0
        t1 = min(block_duration_sec, window_sec);
      else
        t0 = max(0, block_duration_sec - window_sec);
      end
    end
    windows_sec(ii, :) = [t0 t1];
  end
  windows_sec = unique(round(windows_sec, 3), 'rows', 'stable');
end

function store_names = filter_eeg_store_names(thead)
  store_names = fieldnames(thead.stores);
  mask = startsWith(store_names, {'EEG'});
  store_names = store_names(mask);
end

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end
