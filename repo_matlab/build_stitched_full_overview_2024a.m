function results = build_stitched_full_overview_2024a(block_name, tile_minutes, backends)
% Build and time stitched full-record overview spectrograms from raw TDT tiles.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || isempty(tile_minutes)
    tile_minutes = 120;
  end
  if nargin < 3 || isempty(backends)
    backends = ["stft_multichannel_meanpower_overview_512", "merged_signal_stft_overview_512"];
  end

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  t0 = tic;
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);
  header_time = toc(t0);
  block_duration_sec = thead.stopTime - thead.startTime;
  tile_sec = 60 * tile_minutes;
  n_tiles = ceil(block_duration_sec / tile_sec);
  store_names = filter_eeg_raw_store_names(thead);
  assert(~isempty(store_names), 'No Raw*/EEG* stream stores found in %s', blkdir);

  results = struct();
  results.block_name = string(block_name);
  results.block_dir = string(blkdir);
  results.tile_minutes = tile_minutes;
  results.tile_sec = tile_sec;
  results.header_time_sec = header_time;
  results.block_duration_sec = block_duration_sec;
  results.n_tiles = n_tiles;
  results.backend_results = cell(1, numel(backends));

  for bb = 1:numel(backends)
    results.backend_results{bb} = run_backend(blkdir, thead, store_names, ...
      block_duration_sec, tile_sec, string(backends(bb)));
  end

  print_results(results);
end

function backend_result = run_backend(blkdir, thead, store_names, block_duration_sec, tile_sec, backend_name)
  tile_ranges = build_tile_ranges(block_duration_sec, tile_sec);
  tile_stream_load_sec = nan(1, size(tile_ranges, 1));
  tile_spectro_sec = nan(1, size(tile_ranges, 1));
  stitched = [];
  freq_ref = [];
  fs_ref = nan;

  for ii = 1:size(tile_ranges, 1)
    time_range = tile_ranges(ii, :).';

    t0 = tic;
    [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
    tdat.tdtheader = thead;
    tdat.info.blockdir = blkdir;
    tdat.time_ranges = double(time_range);
    for ss = 1:numel(store_names)
      tdat.streams.(store_names{ss}).getstreamdata = ...
        sprintf('Deferred load for %s', store_names{ss});
    end
    tdat = sunlab.tdt.getstreamdata(tdat, store_names);
    tile_stream_load_sec(ii) = toc(t0);

    sfields = fieldnames(tdat.streams);
    eegid = sfields(startsWith(sfields, 'EEG'));
    assert(~isempty(eegid), 'No EEG stream found after raw load for %s', blkdir);
    eegid = eegid{1};
    eeg = double(tdat.streams.(eegid).data);
    fs_ref = double(tdat.streams.(eegid).fs);

    cfg = get_overview_cfg(time_range(1), backend_name);
    t0 = tic;
    S = compute_backend_spectro(eeg, fs_ref, cfg, backend_name);
    tile_spectro_sec(ii) = toc(t0);

    if isempty(freq_ref)
      freq_ref = S.spectroF;
      stitched = S;
    else
      assert(numel(freq_ref) == numel(S.spectroF), ...
        'Frequency bin mismatch while stitching backend %s', backend_name);
      keep_mask = S.spectroT > stitched.spectroT(end);
      stitched.spectroT = [stitched.spectroT(:); S.spectroT(keep_mask)];
      stitched.spectroP = [stitched.spectroP, S.spectroP(:, keep_mask)];
    end
  end

  png_path = save_overview_png(stitched, blkdir, backend_name, round(tile_sec / 60));

  backend_result = struct();
  backend_result.backend = backend_name;
  backend_result.tile_ranges_sec = tile_ranges;
  backend_result.tile_stream_load_sec = tile_stream_load_sec;
  backend_result.tile_spectro_sec = tile_spectro_sec;
  backend_result.total_stream_load_sec = sum(tile_stream_load_sec, 'omitnan');
  backend_result.total_spectro_sec = sum(tile_spectro_sec, 'omitnan');
  backend_result.total_elapsed_sec = backend_result.total_stream_load_sec + backend_result.total_spectro_sec;
  backend_result.stitched_size = size(stitched.spectroP);
  backend_result.stitched_span_sec = double(stitched.spectroT(end) - stitched.spectroT(1));
  backend_result.freq_max = double(max(stitched.spectroF));
  backend_result.fs = fs_ref;
  backend_result.output_png = string(png_path);
end

function tile_ranges = build_tile_ranges(block_duration_sec, tile_sec)
  t_start = 0:tile_sec:(block_duration_sec - eps);
  t_end = min(block_duration_sec, t_start + tile_sec);
  tile_ranges = [t_start(:), t_end(:)];
end

function cfg = get_overview_cfg(toffset, backend_name)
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

  switch backend_name
    case "stft_multichannel_meanpower_overview_512"
      cfg.backend = "stft_multichannel_meanpower_overview";
      cfg.merge_mode = "meanpower";
      cfg.target_fs = 512;
    case "merged_signal_stft_overview_512"
      cfg.backend = "stft";
      cfg.target_fs = 512;
    otherwise
      error('Unsupported backend for stitched overview: %s', backend_name);
  end
end

function S = compute_backend_spectro(eeg, fs, cfg, backend_name)
  switch backend_name
    case "stft_multichannel_meanpower_overview_512"
      S = sunlab.eeg.getEEGSpectroMulti(eeg, fs, cfg);
    case "merged_signal_stft_overview_512"
      merged = mean(eeg, 1, 'omitnan');
      S = sunlab.eeg.getEEGSpectro(merged, fs, cfg);
    otherwise
      error('Unsupported backend for stitched overview: %s', backend_name);
  end

  if isfield(cfg, 'maxfreq')
    fmask = S.spectroF <= cfg.maxfreq;
    S.spectroF = S.spectroF(fmask);
    S.spectroP = S.spectroP(fmask, :);
  end
  S.spectroP = single(S.spectroP - mean(S.spectroP, 2));
  if isfield(cfg, 'wfilt2') && ~isempty(cfg.wfilt2)
    S.spectroP = wiener2(S.spectroP, cfg.wfilt2);
  end
end

function store_names = filter_eeg_raw_store_names(thead)
  store_names = fieldnames(thead.stores);
  mask = startsWith(store_names, {'Raw','EEG'});
  store_names = store_names(mask);
end

function png_path = save_overview_png(S, blkdir, backend_name, tile_minutes)
  [repo_root, ~, ~] = fileparts(fileparts(fileparts(mfilename('fullpath'))));
  block_label = string(blkdir);
  [~, block_label] = fileparts(block_label);
  filename = sprintf('stitched_overview_%s_%s_%dmin.png', ...
    char(block_label), char(backend_name), tile_minutes);
  png_path = fullfile(repo_root, filename);

  fig = figure('Visible', 'off');
  cleanup = onCleanup(@() safe_close(fig));
  ax = axes('Parent', fig);
  imagesc(ax, S.spectroT, S.spectroF, S.spectroP);
  axis(ax, 'xy');
  ylim(ax, [0 200]);
  title(ax, sprintf('%s | %s', char(block_label), char(backend_name)), 'Interpreter', 'none');
  xlabel(ax, 'Time (s)');
  ylabel(ax, 'Frequency (Hz)');
  colormap(ax, jet);
  exportgraphics(ax, png_path);
  clear cleanup;
end

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end

function print_results(results)
  fprintf('Stitched full overview target: %s\n', results.block_dir);
  fprintf('Header discovery: %.3f s\n', results.header_time_sec);
  fprintf('Block duration: %.1f s (%.2f h)\n', ...
    results.block_duration_sec, results.block_duration_sec / 3600);
  fprintf('Tile size: %.1f min (%d tiles)\n\n', ...
    results.tile_minutes, results.n_tiles);

  for ii = 1:numel(results.backend_results)
    r = results.backend_results{ii};
    fprintf('Backend: %s\n', r.backend);
    fprintf('  total stream load: %.3f s\n', r.total_stream_load_sec);
    fprintf('  total spectro compute: %.3f s\n', r.total_spectro_sec);
    fprintf('  total elapsed: %.3f s\n', r.total_elapsed_sec);
    fprintf('  stitched size: %d freq bins x %d time bins\n', ...
      r.stitched_size(1), r.stitched_size(2));
    fprintf('  stitched span: %.1f s\n', r.stitched_span_sec);
    fprintf('  output png: %s\n\n', r.output_png);
  end
end
