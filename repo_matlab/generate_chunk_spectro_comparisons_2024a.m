function results = generate_chunk_spectro_comparisons_2024a(block_name, chunk_starts_sec, chunk_duration_sec)
% Generate visual spectrogram comparisons for selected raw TDT chunks.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || isempty(chunk_starts_sec)
    chunk_starts_sec = [0 7200];
  end
  if nargin < 3 || isempty(chunk_duration_sec)
    chunk_duration_sec = 7200;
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
  results.chunk_results = cell(1, numel(chunk_starts_sec));

  for ii = 1:numel(chunk_starts_sec)
    t0 = double(chunk_starts_sec(ii));
    t1 = min(double(thead.stopTime - thead.startTime), t0 + chunk_duration_sec);
    results.chunk_results{ii} = process_one_chunk(blkdir, thead, store_names, [t0; t1], out_root);
  end

  print_results(results);
end

function chunk_result = process_one_chunk(blkdir, thead, store_names, time_range, out_root)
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
  cfg = get_base_cfg(time_range(1));

  specs = cell(1, 3);
  labels = strings(1, 3);

  labels(1) = "Current loop spectrogram";
  [specs{1}, backend_times(1)] = time_backend(@() run_current_loop_pipeline(eeg, fs, cfg)); %#ok<AGROW>

  labels(2) = "Vectorized multichannel STFT overview 512";
  [specs{2}, backend_times(2)] = time_backend(@() run_multichannel_pipeline(eeg, fs, cfg, "stft_multichannel_meanpower_overview", 512)); %#ok<AGROW>

  labels(3) = "Merged-signal STFT overview 512";
  [specs{3}, backend_times(3)] = time_backend(@() run_merged_signal_pipeline(eeg, fs, cfg, "stft", 512)); %#ok<AGROW>

  allvals = [];
  for ii = 1:numel(specs)
    allvals = [allvals; specs{ii}.spectroP(:)]; %#ok<AGROW>
  end
  clim = quantile(double(allvals), [0.1 0.999]);

  [~, block_label] = fileparts(blkdir);
  png_name = sprintf('chunk_compare_%s_%ds_to_%ds.png', block_label, round(time_range(1)), round(time_range(2)));
  png_path = fullfile(out_root, png_name);

  fig = figure('Visible', 'off', 'Position', [100 100 1800 900]);
  cleanup = onCleanup(@() safe_close(fig));
  tl = tiledlayout(fig, 3, 1, 'Padding', 'compact', 'TileSpacing', 'compact');
  for ii = 1:numel(specs)
    ax = nexttile(tl);
    imagesc(ax, specs{ii}.spectroT, specs{ii}.spectroF, specs{ii}.spectroP);
    axis(ax, 'xy');
    ylim(ax, [0 200]);
    ax.CLim = clim;
    colormap(ax, jet);
    ylabel(ax, 'Hz');
    title(ax, sprintf('%s | %.3f s', labels(ii), backend_times(ii)), 'Interpreter', 'none');
    if ii == numel(specs)
      xlabel(ax, 'Time (s)');
    end
  end
  sgtitle(fig, sprintf('%s | %.1f h chunk starting at %.1f min | load %.3f s', ...
    block_label, (time_range(2) - time_range(1)) / 3600, time_range(1) / 60, load_elapsed), ...
    'Interpreter', 'none');
  exportgraphics(fig, png_path);

  chunk_result = struct();
  chunk_result.time_range_sec = double(time_range(:)');
  chunk_result.output_png = string(png_path);
  chunk_result.labels = labels;
  chunk_result.load_elapsed_sec = load_elapsed;
  chunk_result.backend_elapsed_sec = backend_times;
  chunk_result.sizes = cellfun(@(s) size(s.spectroP), specs, 'UniformOutput', false);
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
  fprintf('Generated chunk spectrogram comparisons for %s\n', results.block_dir);
  for ii = 1:numel(results.chunk_results)
    r = results.chunk_results{ii};
    fprintf('- chunk %.0f to %.0f s | load %.3f s | backends [%s]: %s\n', ...
      r.time_range_sec(1), r.time_range_sec(2), r.load_elapsed_sec, ...
      strjoin(compose('%.3f', r.backend_elapsed_sec), ', '), r.output_png);
  end
end
