function results = benchmark_figure1_export_methods_2024a(block_name, pair_name)
% Benchmark single-file PNG export options for Figure 1 after rendering once.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || pair_name == ""
    pair_name = "A";
  end

  block_name = string(block_name);
  pair_name = string(pair_name);
  qc_mat_path = fullfile('/Users/benjamin/Downloads', sprintf('channel_qc_%s.mat', char(block_name)));
  if ~isfile(qc_mat_path)
    error('QC MAT not found: %s', qc_mat_path);
  end

  total_tic = tic;
  out = render_raw_filtered_psd_qc_figures_2024a(block_name, qc_mat_path, [], pair_name, "benchmark_exports");
  total_sec = toc(total_tic);

  results = struct();
  results.block_name = block_name;
  results.pair_name = pair_name;
  results.total_sec = total_sec;
  results.render = out.pair_timings{1};
  results.export_benchmarks = out.pair_export_benchmarks{1};

  print_results(results);
end

function print_results(results)
  fprintf('\n=== Figure 1 Export Benchmark ===\n');
  fprintf('Block: %s\n', results.block_name);
  fprintf('Pair:  %s\n', results.pair_name);
  fprintf('Total wall: %.3f s\n', results.total_sec);
  fprintf('Render-only pre-export work\n');
  fprintf('  representative raw/eeg load: %.3f s\n', results.render.load_representative_sec);
  fprintf('  aggregate PSD across sampled windows: %.3f s\n', results.render.aggregate_psd_sec);
  fprintf('  metrics compute: %.3f s\n', results.render.metrics_compute_sec);
  fprintf('  render figure: %.3f s\n', results.render.render_sec);

  fprintf('\nSingle-file PNG export methods\n');
  export_rows = results.export_benchmarks;
  [~, order] = sort([export_rows.sec], 'ascend');
  for ii = 1:numel(order)
    rr = export_rows(order(ii));
    fprintf('  %-22s  %7.3f s   %8.2f MB\n', rr.name, rr.sec, rr.bytes / 1024 / 1024);
  end
end
