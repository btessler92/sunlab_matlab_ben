function results = benchmark_qc_figure_pipeline_2024a(block_name, pair_name)
% Benchmark from-scratch generation of Figure 1, Figure 2b, and Figure 4a.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || pair_name == ""
    pair_name = "A";
  end

  block_name = string(block_name);
  pair_name = string(pair_name);
  eeg_store = "EEG" + pair_name;

  total_tic = tic;

  qc_tic = tic;
  qc_results = run_block_channel_qc_2024a(block_name, 7200, 60, false);
  qc_total_sec = toc(qc_tic);
  qc_mat_path = string(qc_results.output_mat);

  store_idx = [];
  for ii = 1:numel(qc_results.store_results)
    if qc_results.store_results{ii}.store_name == eeg_store
      store_idx = ii;
      break
    end
  end
  assert(~isempty(store_idx), 'Could not find %s in QC results', eeg_store);
  pair_qc = qc_results.store_results{store_idx};

  fig1_tic = tic;
  fig1_out = render_raw_filtered_psd_qc_figures_2024a(block_name, qc_mat_path, [], pair_name);
  fig1_total_sec = toc(fig1_tic);

  fig2b_tic = tic;
  fig2b_out = render_qc_dashboard_v2_2024a(block_name, qc_mat_path, [], pair_name, "transient2b");
  fig2b_total_sec = toc(fig2b_tic);

  fig4a_tic = tic;
  fig4a_out = render_qc_dashboard_v4_2024a(block_name, pair_name, 1, "figure_4");
  fig4a_total_sec = toc(fig4a_tic);

  total_pipeline_sec = toc(total_tic);

  results = struct();
  results.block_name = block_name;
  results.pair_name = pair_name;
  results.qc_mat_path = qc_mat_path;
  results.total_pipeline_sec = total_pipeline_sec;

  results.qc = struct();
  results.qc.total_sec = qc_total_sec;
  results.qc.header_parse_sec = qc_results.header_time_sec;
  results.qc.all_store_window_load_sec = sum(cellfun(@(s) sum(s.window_load_sec), qc_results.store_results));
  results.qc.compute_sec = qc_results.compute_time_sec - results.qc.all_store_window_load_sec;
  results.qc.save_mat_sec = qc_results.save_mat_sec;
  results.qc.other_overhead_sec = results.qc.total_sec - results.qc.header_parse_sec - results.qc.all_store_window_load_sec - results.qc.save_mat_sec;
  results.qc.target_store_window_load_sec = sum(pair_qc.window_load_sec);
  results.qc.num_windows = size(qc_results.windows_sec, 1);
  results.qc.num_stores = numel(qc_results.store_results);

  results.figure1 = fig1_out.pair_timings{1};
  results.figure1.total_wall_sec = fig1_total_sec;
  results.figure1.png_path = fig1_out.pair_pngs(1);

  results.figure2b = fig2b_out.pair_timings{1};
  results.figure2b.total_wall_sec = fig2b_total_sec;
  results.figure2b.png_path = fig2b_out.png_paths(1);

  results.figure4a = fig4a_out.timings;
  results.figure4a.total_wall_sec = fig4a_total_sec;
  results.figure4a.png_path = fig4a_out.organized_png;

  print_results(results);
end

function print_results(results)
  fprintf('\n=== QC Figure Pipeline Benchmark ===\n');
  fprintf('Block: %s\n', results.block_name);
  fprintf('Pair:  %s\n', results.pair_name);
  fprintf('Total pipeline: %.3f s\n', results.total_pipeline_sec);

  fprintf('\nQC build from scratch\n');
  fprintf('  total: %.3f s\n', results.qc.total_sec);
  fprintf('  header parse: %.3f s\n', results.qc.header_parse_sec);
  fprintf('  all-store window loads: %.3f s\n', results.qc.all_store_window_load_sec);
  fprintf('  target-store (%s) window loads: %.3f s\n', "EEG" + results.pair_name, results.qc.target_store_window_load_sec);
  fprintf('  compute (excluding loads): %.3f s\n', results.qc.compute_sec);
  fprintf('  save MAT: %.3f s\n', results.qc.save_mat_sec);
  fprintf('  other overhead: %.3f s\n', results.qc.other_overhead_sec);
  fprintf('  windows x stores: %d x %d\n', results.qc.num_windows, results.qc.num_stores);

  fprintf('\nFigure 1\n');
  fprintf('  total wall: %.3f s\n', results.figure1.total_wall_sec);
  fprintf('  representative raw/eeg load: %.3f s\n', results.figure1.load_representative_sec);
  fprintf('  aggregate PSD across sampled windows: %.3f s\n', results.figure1.aggregate_psd_sec);
  fprintf('  metrics compute: %.3f s\n', results.figure1.metrics_compute_sec);
  fprintf('  render: %.3f s\n', results.figure1.render_sec);
  fprintf('  PNG export: %.3f s\n', results.figure1.png_export_sec);
  fprintf('  render + export: %.3f s\n', results.figure1.render_export_sec);

  fprintf('\nFigure 2b\n');
  fprintf('  total wall: %.3f s\n', results.figure2b.total_wall_sec);
  fprintf('  load all sampled windows: %.3f s\n', results.figure2b.load_all_windows_sec);
  fprintf('  compute transient metrics: %.3f s\n', results.figure2b.compute_metrics_sec);
  fprintf('  concatenate traces: %.3f s\n', results.figure2b.concatenate_traces_sec);
  fprintf('  render: %.3f s\n', results.figure2b.render_sec);
  fprintf('  PNG export: %.3f s\n', results.figure2b.png_export_sec);
  fprintf('  render + export: %.3f s\n', results.figure2b.render_export_sec);

  fprintf('\nFigure 4a\n');
  fprintf('  total wall: %.3f s\n', results.figure4a.total_wall_sec);
  fprintf('  full raw/eeg channel load: %.3f s\n', results.figure4a.full_channel_load_sec);
  fprintf('  extract center traces: %.3f s\n', results.figure4a.trace_extract_sec);
  fprintf('  spectrogram compute: %.3f s\n', results.figure4a.spectrogram_compute_sec);
  fprintf('  derived metrics/peaks: %.3f s\n', results.figure4a.derived_metric_compute_sec);
  fprintf('  render: %.3f s\n', results.figure4a.render_sec);
  fprintf('  PNG export: %.3f s\n', results.figure4a.png_export_sec);
  fprintf('  render + export: %.3f s\n', results.figure4a.render_export_sec);

  fprintf('\nOutputs\n');
  fprintf('  Figure 1:  %s\n', results.figure1.png_path);
  fprintf('  Figure 2b: %s\n', results.figure2b.png_path);
  fprintf('  Figure 4a: %s\n', results.figure4a.png_path);
end
