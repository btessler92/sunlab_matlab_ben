function outputs = render_channel_correlation_qc_figures_2024a(block_name, qc_mat_path, window_index)
% Render correlation-focused QC figures for EEG stores.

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
  window_index = max(1, min(size(qc.windows_sec, 1), round(window_index)));

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);

  out_root = '/Users/benjamin/Downloads';
  outputs = struct();
  outputs.block_name = string(block_name);
  outputs.window_index = window_index;
  outputs.window_sec = qc.windows_sec(window_index, :);
  outputs.store_pngs = strings(1, numel(qc.store_results));

  for ss = 1:numel(qc.store_results)
    outputs.store_pngs(ss) = render_store_figure(qc, ss, blkdir, thead, window_index, out_root);
  end

  print_outputs(outputs);
end

function png_path = render_store_figure(qc, store_idx, blkdir, thead, window_index, out_root)
  r = qc.store_results{store_idx};
  eeg_store = char(r.store_name);
  raw_store = ['Raw', eeg_store(end)];
  time_range = qc.windows_sec(window_index, :).';

  [raw_eeg, raw_fs] = load_store_window(blkdir, thead, raw_store, time_range);
  [filt_eeg, filt_fs] = load_store_window(blkdir, thead, eeg_store, time_range);

  raw_corr = compute_pairwise_corr(raw_eeg);
  filt_corr = compute_pairwise_corr(filt_eeg);

  corr_by_window = r.aggregate.corr_to_median_by_window;
  median_corr = r.aggregate.corr_to_median(:);
  corr_std = std(corr_by_window, 0, 2, 'omitnan');
  score = r.aggregate.combined_score(:);
  line_noise = r.aggregate.line_noise_db(:);
  rec_idx = r.recommendations.recommended_indices(:).';
  drop_idx = find(r.recommendations.drop_mask(:));
  display_labels = get_display_channel_labels_2024a(numel(r.channel_labels));

  [~, best_single_idx] = min(score - 2 * median_corr + 0.25 * corr_std);

  fig = figure('Visible', 'off', 'Position', [100 100 1850 1200]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 3, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

  ax = nexttile(tl);
  imagesc(ax, raw_corr, [-1 1]);
  axis(ax, 'square');
  colorbar(ax);
  title(ax, sprintf('%s pairwise correlation', raw_store), 'Interpreter', 'none');
  format_square_channel_axes(ax, display_labels);

  ax = nexttile(tl);
  imagesc(ax, filt_corr, [-1 1]);
  axis(ax, 'square');
  colorbar(ax);
  title(ax, sprintf('%s pairwise correlation', eeg_store), 'Interpreter', 'none');
  format_square_channel_axes(ax, display_labels);

  ax = nexttile(tl);
  imagesc(ax, corr_by_window, [0 1]);
  colorbar(ax);
  title(ax, 'Correlation To Store Median By Window');
  xlabel(ax, 'Sampled window');
  ylabel(ax, 'Channel');
  yticks(ax, 1:numel(r.channel_labels));
  yticklabels(ax, cellstr(display_labels));
  xticks(ax, 1:size(corr_by_window, 2));

  ax = nexttile(tl);
  hold(ax, 'on');
  scatter(ax, median_corr, score, 55, line_noise, 'filled');
  if ~isempty(rec_idx)
    scatter(ax, median_corr(rec_idx), score(rec_idx), 90, [0.1 0.7 0.1], 'filled', 'DisplayName', 'Recommended');
  end
  if ~isempty(drop_idx)
    scatter(ax, median_corr(drop_idx), score(drop_idx), 90, [0.85 0.2 0.2], 'filled', 'DisplayName', 'Drop');
  end
  scatter(ax, median_corr(best_single_idx), score(best_single_idx), 120, 'k', 'x', 'LineWidth', 2, 'DisplayName', 'Best single');
  hold(ax, 'off');
  xlabel(ax, 'Median corr to store median');
  ylabel(ax, 'Combined QC score');
  title(ax, 'Best-Channel Selection Space');
  cb = colorbar(ax);
  cb.Label.String = 'Line-noise score (dB)';

  ax = nexttile(tl);
  yyaxis(ax, 'left');
  bar(ax, 1:numel(median_corr), median_corr, 'FaceColor', [0.2 0.5 0.8]);
  ylabel(ax, 'Median corr to store median');
  yyaxis(ax, 'right');
  plot(ax, 1:numel(corr_std), corr_std, '-o', 'Color', [0.8 0.4 0.1], 'LineWidth', 2);
  ylabel(ax, 'Corr std across windows');
  xlabel(ax, 'Channel');
  title(ax, 'Correlation Strength And Stability');
  xticks(ax, 1:numel(r.channel_labels));
  xticklabels(ax, cellstr(display_labels));
  xtickangle(ax, 45);

  ax = nexttile(tl);
  axis(ax, 'off');
  text(ax, 0, 1, build_store_text(r, best_single_idx, median_corr, corr_std, time_range), ...
    'Interpreter', 'none', 'VerticalAlignment', 'top', 'FontName', 'Courier');

  sgtitle(fig, sprintf('%s | %s correlation QC', qc.block_name, eeg_store), 'Interpreter', 'none');

  png_path = fullfile(out_root, sprintf('corr_qc_detail_%s_%s.png', char(qc.block_name), eeg_store));
  exportgraphics(fig, png_path, 'Resolution', 150);
end

function txt = build_store_text(r, best_single_idx, median_corr, corr_std, time_range)
  display_labels = get_display_channel_labels_2024a(numel(r.channel_labels));
  if isempty(r.recommendations.recommended_channels)
    keep_txt = 'none';
  else
    keep_txt = strjoin(cellstr(display_labels(r.recommendations.recommended_indices)), ', ');
  end
  if isempty(r.recommendations.drop_channels)
    drop_txt = 'none';
  else
    drop_txt = strjoin(cellstr(display_labels(r.recommendations.drop_mask(:))), ', ');
  end

  lines = {
    sprintf('Representative window: %.0f-%.0f s', time_range(1), time_range(2))
    sprintf('Recommended set: %s', keep_txt)
    sprintf('Likely drop: %s', drop_txt)
    sprintf('Best single channel: %s', display_labels(best_single_idx))
    ' '
    'Top candidates:'
  };

  top_n = min(5, numel(r.recommendations.ranked_indices));
  for ii = 1:top_n
    idx = r.recommendations.ranked_indices(ii);
    lines{end + 1} = sprintf('%d. %s | score %.3f | corr %.3f | corr std %.3f', ...
      ii, display_labels(idx), r.aggregate.combined_score(idx), median_corr(idx), corr_std(idx)); %#ok<AGROW>
  end

  txt = strjoin(lines, newline);
end

function C = compute_pairwise_corr(eeg)
  decim = max(1, floor(size(eeg, 2) / 50000));
  x = eeg(:, 1:decim:end);
  x = x - median(x, 2);
  C = corrcoef(x.', 'Rows', 'pairwise');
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

function format_square_channel_axes(ax, display_labels)
  n_chan = numel(display_labels);
  xticks(ax, 1:n_chan);
  yticks(ax, 1:n_chan);
  xticklabels(ax, cellstr(display_labels));
  yticklabels(ax, cellstr(display_labels));
  xtickangle(ax, 45);
  xlabel(ax, 'Channel');
  ylabel(ax, 'Channel');
end

function print_outputs(outputs)
  fprintf('Rendered correlation QC figures for %s\n', outputs.block_name);
  fprintf('Representative window: %.0f-%.0f s\n', outputs.window_sec(1), outputs.window_sec(2));
  for ii = 1:numel(outputs.store_pngs)
    fprintf('- store %d: %s\n', ii, outputs.store_pngs(ii));
  end
end

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end
