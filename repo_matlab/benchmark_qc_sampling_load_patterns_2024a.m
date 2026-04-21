function out = benchmark_qc_sampling_load_patterns_2024a(block_name, store_name)
% Compare sparse QC sampling patterns on one store of a raw TDT block.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || store_name == ""
    store_name = "EEGA";
  end

  repo_root = configure_headless_2024a();
  maxNumCompThreads(1);
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  fprintf('Benchmarking sampling patterns for %s / %s\n', block_name, store_name);
  t0 = tic;
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);
  header_time_sec = toc(t0);
  duration_sec = double(thead.stopTime - thead.startTime);
  fprintf('Header discovery: %.3f s | duration: %.1f s (%.2f h)\n', ...
    header_time_sec, duration_sec, duration_sec / 3600);

  patterns = {
    struct('name', "every_2h_3min", 'windows_sec', build_uniform_windows(duration_sec, 7200, 180))
    struct('name', "every_1h_2min", 'windows_sec', build_uniform_windows(duration_sec, 3600, 120))
    struct('name', "middle_1min_plus_10s_every_2h", 'windows_sec', build_hybrid_windows(duration_sec, 7200, 10, 60))
    struct('name', "middle_1min_plus_20s_every_2h", 'windows_sec', build_hybrid_windows(duration_sec, 7200, 20, 60))
  };

  rows = [];
  for ii = 1:numel(patterns)
    pat = patterns{ii};
    [load_total_sec, per_window_sec] = benchmark_pattern(blkdir, thead, char(store_name), pat.windows_sec);
    total_sampled_sec = sum(pat.windows_sec(:, 2) - pat.windows_sec(:, 1));
    rows = [rows; struct( ...
      'name', pat.name, ...
      'n_windows', size(pat.windows_sec, 1), ...
      'total_sampled_sec', total_sampled_sec, ...
      'load_total_sec', load_total_sec, ...
      'load_mean_sec', mean(per_window_sec, 'omitnan'), ...
      'load_median_sec', median(per_window_sec, 'omitnan'))]; %#ok<AGROW>

    fprintf('\n%s\n', pat.name);
    fprintf('  windows: %d\n', size(pat.windows_sec, 1));
    fprintf('  sampled: %.1f s (%.2f min)\n', total_sampled_sec, total_sampled_sec / 60);
    fprintf('  total load: %.3f s\n', load_total_sec);
    fprintf('  mean per window: %.3f s | median: %.3f s\n', ...
      mean(per_window_sec, 'omitnan'), median(per_window_sec, 'omitnan'));
  end

  out = struct();
  out.block_name = string(block_name);
  out.store_name = string(store_name);
  out.header_time_sec = header_time_sec;
  out.duration_sec = duration_sec;
  out.rows = rows;
end

function [load_total_sec, per_window_sec] = benchmark_pattern(blkdir, thead, store_name, windows_sec)
  per_window_sec = nan(size(windows_sec, 1), 1);
  for ww = 1:size(windows_sec, 1)
    [~, ~, per_window_sec(ww)] = load_store_window(blkdir, thead, store_name, windows_sec(ww, :).');
  end
  load_total_sec = sum(per_window_sec, 'omitnan');
end

function [eeg, fs, load_elapsed] = load_store_window(blkdir, thead, store_name, time_range)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(time_range);
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);

  t0 = tic;
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  load_elapsed = toc(t0);

  eeg = tdat.streams.(store_name).data; %#ok<NASGU>
  fs = double(tdat.streams.(store_name).fs); %#ok<NASGU>
end

function windows_sec = build_uniform_windows(duration_sec, interval_sec, window_sec)
  centers = 0:interval_sec:duration_sec;
  halfw = window_sec / 2;
  windows_sec = zeros(numel(centers), 2);
  for ii = 1:numel(centers)
    t0 = max(0, centers(ii) - halfw);
    t1 = min(duration_sec, centers(ii) + halfw);
    if (t1 - t0) < window_sec
      if t0 <= 0
        t1 = min(duration_sec, window_sec);
      else
        t0 = max(0, duration_sec - window_sec);
      end
    end
    windows_sec(ii, :) = [t0 t1];
  end
  windows_sec = unique(round(windows_sec, 3), 'rows', 'stable');
end

function windows_sec = build_hybrid_windows(duration_sec, interval_sec, sparse_window_sec, middle_window_sec)
  sparse = build_uniform_windows(duration_sec, interval_sec, sparse_window_sec);
  mid_center = duration_sec / 2;
  mid = [max(0, mid_center - middle_window_sec / 2), min(duration_sec, mid_center + middle_window_sec / 2)];
  if (mid(2) - mid(1)) < middle_window_sec
    if mid(1) <= 0
      mid(2) = min(duration_sec, middle_window_sec);
    else
      mid(1) = max(0, duration_sec - middle_window_sec);
    end
  end
  windows_sec = [mid; sparse];
  windows_sec = unique(round(windows_sec, 3), 'rows', 'stable');
end
