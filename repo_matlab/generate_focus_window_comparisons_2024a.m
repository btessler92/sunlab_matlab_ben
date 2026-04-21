function results = generate_focus_window_comparisons_2024a(block_name, chunk_starts_sec, chunk_duration_sec, focus_window_sec, num_windows_per_chunk)
% Generate tighter zoom spectrogram comparisons around automatically selected windows.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || isempty(chunk_starts_sec)
    chunk_starts_sec = [0 7200];
  end
  if nargin < 3 || isempty(chunk_duration_sec)
    chunk_duration_sec = 7200;
  end
  if nargin < 4 || isempty(focus_window_sec)
    focus_window_sec = 300;
  end
  if nargin < 5 || isempty(num_windows_per_chunk)
    num_windows_per_chunk = 2;
  end

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);
  store_names = filter_eeg_store_names(thead);
  assert(~isempty(store_names), 'No EEG* stream stores found in %s', blkdir);

  [out_root, ~, ~] = fileparts(fileparts(fileparts(mfilename('fullpath'))));
  results = struct();
  results.block_name = string(block_name);
  results.block_dir = string(blkdir);
  results.chunk_duration_sec = chunk_duration_sec;
  results.focus_window_sec = focus_window_sec;
  results.chunk_results = cell(1, numel(chunk_starts_sec));

  for ii = 1:numel(chunk_starts_sec)
    t0 = double(chunk_starts_sec(ii));
    t1 = min(double(thead.stopTime - thead.startTime), t0 + chunk_duration_sec);
    results.chunk_results{ii} = process_one_chunk( ...
      blkdir, thead, store_names, [t0; t1], focus_window_sec, num_windows_per_chunk, out_root);
  end

  print_results(results);
end

function chunk_result = process_one_chunk(blkdir, thead, store_names, time_range, focus_window_sec, num_windows_per_chunk, out_root)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(time_range);
  for ii = 1:numel(store_names)
    tdat.streams.(store_names{ii}).getstreamdata = sprintf('Deferred load for %s', store_names{ii});
  end

  t_load = tic;
  tdat = sunlab.tdt.getstreamdata(tdat, store_names);
  load_elapsed = toc(t_load);

  sfields = fieldnames(tdat.streams);
  eegid = sfields(startsWith(sfields, 'EEG'));
  assert(~isempty(eegid), 'No EEG stream found after raw load for %s', blkdir);
  eegid = eegid{1};
  eeg = double(tdat.streams.(eegid).data);
  fs = double(tdat.streams.(eegid).fs);

  selector_cfg = get_base_cfg(time_range(1));
  selector_cfg.backend = "stft";
  selector_cfg.target_fs = 512;
  [selector_spectro, selector_elapsed] = time_backend(@() run_merged_signal_pipeline(eeg, fs, selector_cfg, "stft", 512));

  candidates = pick_candidate_windows(selector_spectro, time_range, focus_window_sec, num_windows_per_chunk);
  window_results = cell(1, size(candidates, 1));
  for ii = 1:size(candidates, 1)
    window_results{ii} = render_focus_window( ...
      eeg, fs, time_range, candidates(ii, :), focus_window_sec, blkdir, out_root, selector_elapsed);
  end

  chunk_result = struct();
  chunk_result.time_range_sec = double(time_range(:)');
  chunk_result.load_elapsed_sec = load_elapsed;
  chunk_result.selector_elapsed_sec = selector_elapsed;
  chunk_result.candidate_windows_sec = candidates;
  chunk_result.window_results = window_results;
end

function window_result = render_focus_window(eeg, fs, chunk_range, center_range, focus_window_sec, blkdir, out_root, selector_elapsed)
  [~, block_label] = fileparts(blkdir);
  win_t0 = max(chunk_range(1), center_range(1));
  win_t1 = min(chunk_range(2), center_range(2));
  local_t0 = win_t0 - chunk_range(1);
  local_t1 = win_t1 - chunk_range(1);
  idx0 = max(1, floor(local_t0 * fs) + 1);
  idx1 = min(size(eeg, 2), ceil(local_t1 * fs));
  eeg_win = eeg(:, idx0:idx1);

  cfg = get_base_cfg(win_t0);

  labels = [ ...
    "Current loop full-res", ...
    "Vectorized multichannel STFT full-res", ...
    "Vectorized multichannel STFT overview 512", ...
    "Merged-signal STFT overview 512"];

  specs = cell(1, numel(labels));
  backend_times = nan(1, numel(labels));

  [specs{1}, backend_times(1)] = time_backend(@() run_current_loop_pipeline(eeg_win, fs, cfg));
  [specs{2}, backend_times(2)] = time_backend(@() run_multichannel_pipeline(eeg_win, fs, cfg, "stft_multichannel_meanpower", []));
  [specs{3}, backend_times(3)] = time_backend(@() run_multichannel_pipeline(eeg_win, fs, cfg, "stft_multichannel_meanpower_overview", 512));
  [specs{4}, backend_times(4)] = time_backend(@() run_merged_signal_pipeline(eeg_win, fs, cfg, "stft", 512));

  png_name = sprintf('focus_compare_%s_%ds_to_%ds.png', block_label, round(win_t0), round(win_t1));
  png_path = fullfile(out_root, png_name);

  fig = figure('Visible', 'off', 'Position', [100 100 1900 1200]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, numel(specs), 1, 'Padding', 'compact', 'TileSpacing', 'compact');
  for ii = 1:numel(specs)
    ax = nexttile(tl);
    imagesc(ax, specs{ii}.spectroT, specs{ii}.spectroF, specs{ii}.spectroP);
    axis(ax, 'xy');
    ylim(ax, [0 200]);
    ax.CLim = quantile(double(specs{ii}.spectroP(:)), [0.02 0.998]);
    colormap(ax, jet);
    ylabel(ax, 'Hz');
    title(ax, sprintf('%s | %.3f s', labels(ii), backend_times(ii)), 'Interpreter', 'none');
    if ii == numel(specs)
      xlabel(ax, 'Time (s)');
    end
  end
  sgtitle(fig, sprintf('%s | focus %.1f min window at %.1f-%.1f min | selector %.3f s', ...
    block_label, focus_window_sec / 60, win_t0 / 60, win_t1 / 60, selector_elapsed), ...
    'Interpreter', 'none');
  exportgraphics(fig, png_path);

  window_result = struct();
  window_result.time_range_sec = [win_t0 win_t1];
  window_result.output_png = string(png_path);
  window_result.backend_elapsed_sec = backend_times;
  window_result.labels = labels;
end

function candidates = pick_candidate_windows(selector_spectro, time_range, focus_window_sec, num_windows_per_chunk)
  freq_mask = selector_spectro.spectroF >= 5 & selector_spectro.spectroF <= 80;
  score = mean(selector_spectro.spectroP(freq_mask, :), 1, 'omitnan');
  dt = median(diff(double(selector_spectro.spectroT)));
  if ~isfinite(dt) || dt <= 0
    dt = focus_window_sec / 10;
  end
  smooth_bins = max(1, round(30 / dt));
  score = movmean(double(score), smooth_bins);

  [~, order] = sort(score, 'descend');
  chosen_idx = [];
  min_sep_bins = max(1, round(focus_window_sec / dt));
  for ii = 1:numel(order)
    idx = order(ii);
    if all(abs(idx - chosen_idx) >= min_sep_bins)
      chosen_idx(end + 1) = idx; %#ok<AGROW>
    end
    if numel(chosen_idx) >= num_windows_per_chunk
      break
    end
  end

  if isempty(chosen_idx)
    chosen_idx = round(numel(selector_spectro.spectroT) / 2);
  end

  center_times = sort(double(selector_spectro.spectroT(chosen_idx)));
  halfwin = focus_window_sec / 2;
  candidates = zeros(numel(center_times), 2);
  for ii = 1:numel(center_times)
    t0 = max(time_range(1), center_times(ii) - halfwin);
    t1 = min(time_range(2), center_times(ii) + halfwin);
    if (t1 - t0) < focus_window_sec
      if t0 <= time_range(1)
        t1 = min(time_range(2), t0 + focus_window_sec);
      else
        t0 = max(time_range(1), t1 - focus_window_sec);
      end
    end
    candidates(ii, :) = [t0 t1];
  end
end

function [spectro, elapsed] = time_backend(fn)
  tt = tic;
  spectro = fn();
  elapsed = toc(tt);
end

function cfg = get_base_cfg(toffset)
  cfg = struct( ...
    'spwin__s', 2/3, ...
    'spovl__pc', 0, ...
    'movwin__s', 1, ...
    'getnew', false, ...
    'chan', 0, ...
    'merged', true, ...
    'maxfreq', 250, ...
    'wfilt2', [3 2], ...
    'toffset__s', double(toffset));
end

function store_names = filter_eeg_store_names(thead)
  store_names = fieldnames(thead.stores);
  mask = startsWith(store_names, {'EEG'});
  store_names = store_names(mask);
end

function spectro = run_current_loop_pipeline(eeg, fs, cfg)
  nChan = size(eeg, 1);
  sbase = cell(1, nChan);
  for cc = 1:nChan
    sbase{cc} = sunlab.eeg.getEEGSpectro(eeg(cc, :), fs, cfg);
    sbase{cc} = crop_and_cast(sbase{cc}, cfg);
  end

  spectro = sbase{1};
  FF = fieldnames(spectro);
  for ff = 1:numel(FF)
    for cc = 2:nChan
      spectro.(FF{ff}) = spectro.(FF{ff}) + sbase{cc}.(FF{ff});
    end
    spectro.(FF{ff}) = spectro.(FF{ff}) / nChan;
  end

  spectro = normalize_and_filter(spectro, cfg);
end

function spectro = run_multichannel_pipeline(eeg, fs, cfg, backend, target_fs)
  cfg.backend = backend;
  cfg.merge_mode = "meanpower";
  if ~isempty(target_fs)
    cfg.target_fs = target_fs;
  end
  spectro = sunlab.eeg.getEEGSpectroMulti(eeg, fs, cfg);
  spectro = crop_and_cast(spectro, cfg);
  spectro = normalize_and_filter(spectro, cfg);
end

function spectro = run_merged_signal_pipeline(eeg, fs, cfg, backend, target_fs)
  merged = mean(eeg, 1, 'omitnan');
  cfg.backend = backend;
  if ~isempty(target_fs)
    cfg.target_fs = target_fs;
  end
  spectro = sunlab.eeg.getEEGSpectro(merged, fs, cfg);
  spectro = crop_and_cast(spectro, cfg);
  spectro = normalize_and_filter(spectro, cfg);
end

function spectro = crop_and_cast(spectro, cfg)
  if isfield(cfg, 'maxfreq')
    fmask = spectro.spectroF <= cfg.maxfreq;
    spectro.spectroF = spectro.spectroF(fmask);
    spectro.spectroP = spectro.spectroP(fmask, :);
  end
  spectroT = spectro.spectroT;
  spectro = structfun(@single, spectro, 'UniformOutput', false);
  spectro.spectroT = spectroT;
end

function spectro = normalize_and_filter(spectro, cfg)
  spectro.spectroP = single(spectro.spectroP - mean(spectro.spectroP, 2));
  if isfield(cfg, 'wfilt2') && ~isempty(cfg.wfilt2)
    spectro.spectroP = wiener2(spectro.spectroP, cfg.wfilt2);
  end
end

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end

function print_results(results)
  fprintf('Generated focus-window spectrogram comparisons for %s\n', results.block_dir);
  for ii = 1:numel(results.chunk_results)
    r = results.chunk_results{ii};
    fprintf('- chunk %.0f to %.0f s | load %.3f s | selector %.3f s\n', ...
      r.time_range_sec(1), r.time_range_sec(2), r.load_elapsed_sec, r.selector_elapsed_sec);
    for jj = 1:numel(r.window_results)
      wr = r.window_results{jj};
      fprintf('    focus %.0f to %.0f s | backends [%s]: %s\n', ...
        wr.time_range_sec(1), wr.time_range_sec(2), ...
        strjoin(compose('%.3f', wr.backend_elapsed_sec), ', '), wr.output_png);
    end
  end
end
