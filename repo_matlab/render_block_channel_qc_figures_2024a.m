function outputs = render_block_channel_qc_figures_2024a(block_name, qc_mat_path, window_index)
% Render PNG summaries from saved block channel-QC results.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || qc_mat_path == ""
    qc_mat_path = fullfile('/Users/benjamin/Downloads', sprintf('channel_qc_%s.mat', char(block_name)));
  end

  data = load(qc_mat_path, 'results');
  results = data.results;

  if nargin < 3 || isempty(window_index)
    window_index = ceil(size(results.windows_sec, 1) / 2);
  end
  window_index = max(1, min(size(results.windows_sec, 1), round(window_index)));

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);

  out_root = '/Users/benjamin/Downloads';
  outputs = struct();
  outputs.block_name = string(block_name);
  outputs.qc_mat_path = string(qc_mat_path);
  outputs.window_index = window_index;
  outputs.store_pngs = strings(1, numel(results.store_results));
  outputs.summary_png = "";

  outputs.summary_png = render_summary_figure(results, out_root);
  for ss = 1:numel(results.store_results)
    outputs.store_pngs(ss) = render_store_figure(results, ss, window_index, blkdir, thead, out_root);
  end

  print_outputs(outputs);
end

function png_path = render_summary_figure(results, out_root)
  fig = figure('Visible', 'off', 'Position', [100 100 1700 950]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

  store_names = strings(1, numel(results.store_results));
  n_good = zeros(1, numel(results.store_results));
  n_drop = zeros(1, numel(results.store_results));
  top_scores = nan(2, numel(results.store_results));
  line_means = nan(1, numel(results.store_results));
  hf_means = nan(1, numel(results.store_results));

  for ss = 1:numel(results.store_results)
    r = results.store_results{ss};
    store_names(ss) = r.store_name;
    n_good(ss) = sum(r.recommendations.keep_mask);
    n_drop(ss) = sum(r.recommendations.drop_mask);
    scores = sort(r.aggregate.combined_score, 'ascend');
    top_scores(1:min(2, numel(scores)), ss) = scores(1:min(2, numel(scores)));
    line_means(ss) = mean(r.aggregate.line_noise_db, 'omitnan');
    hf_means(ss) = mean(r.aggregate.hf_noise_db, 'omitnan');
  end

  ax = nexttile(tl);
  b = bar(ax, [n_good(:), n_drop(:)], 'stacked');
  b(1).FaceColor = [0.2 0.6 0.3];
  b(2).FaceColor = [0.8 0.2 0.2];
  title(ax, 'QC Keep vs Drop Counts');
  ylabel(ax, 'Channels');
  xticks(ax, 1:numel(store_names));
  xticklabels(ax, cellstr(store_names));

  ax = nexttile(tl);
  plot(ax, 1:numel(store_names), top_scores(1, :), '-o', 'LineWidth', 2, 'DisplayName', 'Best score');
  hold(ax, 'on');
  plot(ax, 1:numel(store_names), top_scores(2, :), '-o', 'LineWidth', 2, 'DisplayName', 'Second-best score');
  hold(ax, 'off');
  title(ax, 'Lowest Combined QC Scores');
  ylabel(ax, 'Score (lower is better)');
  xticks(ax, 1:numel(store_names));
  xticklabels(ax, cellstr(store_names));
  legend(ax, 'Location', 'best');

  ax = nexttile(tl);
  yyaxis(ax, 'left');
  bar(ax, line_means, 0.4, 'FaceColor', [0.1 0.4 0.8]);
  ylabel(ax, 'Mean line-noise score (dB)');
  yyaxis(ax, 'right');
  plot(ax, 1:numel(store_names), hf_means, '-s', 'LineWidth', 2, 'Color', [0.8 0.4 0.1]);
  ylabel(ax, 'Mean HF ratio (dB)');
  title(ax, 'Store-Level Spectral QC Summary');
  xticks(ax, 1:numel(store_names));
  xticklabels(ax, cellstr(store_names));

  ax = nexttile(tl);
  axis(ax, 'off');
  lines = {};
  for ss = 1:numel(results.store_results)
    r = results.store_results{ss};
    keep_txt = strjoin(cellstr(r.recommendations.recommended_channels), ', ');
    if isempty(r.recommendations.drop_channels)
      drop_txt = 'none';
    else
      drop_txt = strjoin(cellstr(r.recommendations.drop_channels), ', ');
    end
    lines{end + 1} = sprintf('%s keep: %s', r.store_name, keep_txt); %#ok<AGROW>
    lines{end + 1} = sprintf('%s drop: %s', r.store_name, drop_txt); %#ok<AGROW>
    lines{end + 1} = ' '; %#ok<AGROW>
  end
  text(ax, 0, 1, strjoin(lines, newline), 'Interpreter', 'none', ...
    'VerticalAlignment', 'top', 'FontName', 'Courier');

  sgtitle(fig, sprintf('%s | QC summary | %d sampled windows', results.block_name, size(results.windows_sec, 1)), ...
    'Interpreter', 'none');

  png_path = fullfile(out_root, sprintf('channel_qc_summary_%s.png', char(results.block_name)));
  exportgraphics(fig, png_path, 'Resolution', 150);
end

function png_path = render_store_figure(results, store_idx, window_index, blkdir, thead, out_root)
  r = results.store_results{store_idx};
  time_range = results.windows_sec(window_index, :).';
  [eeg, fs] = load_store_window(blkdir, thead, char(r.store_name), time_range);
  [pxx_db, ff_hz] = compute_psd_db(eeg, fs);

  fig = figure('Visible', 'off', 'Position', [100 100 1800 1200]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 4, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

  ax = nexttile(tl);
  imagesc(ax, r.aggregate.line_noise_db_by_window);
  colorbar(ax);
  title(ax, 'Line-Noise Burden By Window');
  xlabel(ax, 'Window');
  ylabel(ax, 'Channel');
  format_channel_axis(ax, r.channel_labels, size(results.windows_sec, 1));

  ax = nexttile(tl);
  imagesc(ax, r.aggregate.hf_noise_db_by_window);
  colorbar(ax);
  title(ax, 'High-Frequency Noise Ratio By Window');
  xlabel(ax, 'Window');
  ylabel(ax, 'Channel');
  format_channel_axis(ax, r.channel_labels, size(results.windows_sec, 1));

  ax = nexttile(tl);
  imagesc(ax, r.aggregate.corr_to_median_by_window);
  colorbar(ax);
  title(ax, 'Correlation To Store Median By Window');
  xlabel(ax, 'Window');
  ylabel(ax, 'Channel');
  format_channel_axis(ax, r.channel_labels, size(results.windows_sec, 1));

  ax = nexttile(tl);
  bar(ax, r.aggregate.combined_score, 'FaceColor', [0.3 0.5 0.8]);
  hold(ax, 'on');
  bad_idx = find(r.recommendations.drop_mask);
  if ~isempty(bad_idx)
    scatter(ax, bad_idx, r.aggregate.combined_score(bad_idx), 55, [0.85 0.2 0.2], 'filled', 'DisplayName', 'Drop');
  end
  good_idx = r.recommendations.recommended_indices;
  if ~isempty(good_idx)
    scatter(ax, good_idx, r.aggregate.combined_score(good_idx), 70, [0.2 0.7 0.2], 'filled', 'DisplayName', 'Recommended');
  end
  hold(ax, 'off');
  title(ax, 'Combined QC Score');
  ylabel(ax, 'Score (lower is better)');
  xticks(ax, 1:numel(r.channel_labels));
  xticklabels(ax, cellstr(r.channel_labels));
  xtickangle(ax, 45);

  ax = nexttile(tl, [1 2]);
  hold(ax, 'on');
  for cc = 1:size(pxx_db, 2)
    clr = [0.7 0.7 0.7];
    lw = 1;
    if ismember(cc, r.recommendations.recommended_indices)
      clr = [0.1 0.6 0.1];
      lw = 2.5;
    elseif r.recommendations.drop_mask(cc)
      clr = [0.8 0.2 0.2];
      lw = 2;
    end
    plot(ax, ff_hz, pxx_db(:, cc), 'Color', clr, 'LineWidth', lw);
  end
  hold(ax, 'off');
  xlim(ax, [0 min(200, fs / 2 - 1)]);
  title(ax, sprintf('Welch PSD Overlay | window %.0f-%.0f s', time_range(1), time_range(2)));
  xlabel(ax, 'Frequency (Hz)');
  ylabel(ax, 'PSD (dB)');

  ax = nexttile(tl);
  axis(ax, 'off');
  text(ax, 0, 1, build_store_text(r, window_index), 'Interpreter', 'none', ...
    'VerticalAlignment', 'top', 'FontName', 'Courier');

  sgtitle(fig, sprintf('%s | %s', results.block_name, r.store_name), 'Interpreter', 'none');

  png_path = fullfile(out_root, sprintf('channel_qc_detail_%s_%s.png', char(results.block_name), char(r.store_name)));
  exportgraphics(fig, png_path, 'Resolution', 150);
end

function txt = build_store_text(r, window_index)
  keep_txt = strjoin(cellstr(r.recommendations.recommended_channels), ', ');
  if isempty(r.recommendations.drop_channels)
    drop_txt = 'none';
  else
    drop_txt = strjoin(cellstr(r.recommendations.drop_channels), ', ');
  end

  lines = {
    sprintf('Representative window index: %d', window_index)
    sprintf('Recommended: %s', keep_txt)
    sprintf('Drop: %s', drop_txt)
    ' '
    'Top ranked channels:'
  };

  top_n = min(6, numel(r.recommendations.ranked_indices));
  for ii = 1:top_n
    idx = r.recommendations.ranked_indices(ii);
    lines{end + 1} = sprintf('%d. %s | score %.3f | corr %.3f | line %.2f | hf %.2f', ...
      ii, r.channel_labels(idx), r.aggregate.combined_score(idx), ...
      r.aggregate.corr_to_median(idx), r.aggregate.line_noise_db(idx), ...
      r.aggregate.hf_noise_db(idx)); %#ok<AGROW>
  end
  txt = strjoin(lines, newline);
end

function format_channel_axis(ax, channel_labels, n_windows)
  xticks(ax, 1:n_windows);
  yticks(ax, 1:numel(channel_labels));
  yticklabels(ax, cellstr(channel_labels));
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

function print_outputs(outputs)
  fprintf('Rendered QC figures for %s\n', outputs.qc_mat_path);
  fprintf('- summary: %s\n', outputs.summary_png);
  for ii = 1:numel(outputs.store_pngs)
    fprintf('- detail %d: %s\n', ii, outputs.store_pngs(ii));
  end
end

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end
