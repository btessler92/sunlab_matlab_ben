function results = benchmark_backend_load_2024a(reps)
% Benchmark backend load stages for the local macOS test fixture.

  if nargin < 1
    reps = 3;
  end

  repo_root = configure_headless_2024a();
  dbfile = get_default_dbfile_2024a(repo_root);
  matfile_path = get_default_local_016A_matfile_2024a(repo_root);

  stage_names = ["db_ctor", "load_info_epocs", "load_full_mat", "stream_data", "recplot_ctor"];
  times = nan(reps, numel(stage_names));

  for rep = 1:reps
    t0 = tic;
    db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS');
    times(rep, 1) = toc(t0);
    assert(db.is_valid, 'Database failed to load on rep %d.', rep);

    t0 = tic;
    expinfo = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path, 'info', 'epocs');
    times(rep, 2) = toc(t0);
    assert(isfield(expinfo, 'info') && isfield(expinfo, 'epocs'), ...
      'Info/epocs load failed on rep %d.', rep);

    t0 = tic;
    expdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path);
    times(rep, 3) = toc(t0);

    sfields = fieldnames(expdat.streams);
    rqdata = startsWith(sfields, {'Raw','EEG','GC','RC','IG','IR','Wav','Lux'});
    t0 = tic;
    expdat = sunlab.tdt.getstreamdata(expdat, sfields(rqdata));
    times(rep, 4) = toc(t0);

    t0 = tic;
    recplot = sunlab.seizurego.RecPlotter(expdat); %#ok<NASGU>
    times(rep, 5) = toc(t0);
  end

  results = struct();
  results.reps = reps;
  results.stage_names = stage_names;
  results.times_sec = times;
  results.mean_sec = mean(times, 1, 'omitnan');
  results.first_run_sec = times(1, :);
  if reps > 1
    results.warm_mean_sec = mean(times(2:end, :), 1, 'omitnan');
  else
    results.warm_mean_sec = times(1, :);
  end

  fprintf('Backend benchmark target: %s\n', string(matfile_path));
  fprintf('Repetitions: %d\n', reps);
  print_stage_summary(results, times);

  fprintf('\nProfiling DB constructor...\n');
  profile clear;
  profile on;
  db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS'); %#ok<NASGU>
  profile off;
  print_profile_summary(profile('info'), 12);

  fprintf('\nProfiling full MAT load...\n');
  profile clear;
  profile on;
  expdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path); %#ok<NASGU>
  profile off;
  print_profile_summary(profile('info'), 12);

  fprintf('\nProfiling TEV-backed stream load...\n');
  expdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path);
  sfields = fieldnames(expdat.streams);
  rqdata = startsWith(sfields, {'Raw','EEG','GC','RC','IG','IR','Wav','Lux'});
  profile clear;
  profile on;
  expdat = sunlab.tdt.getstreamdata(expdat, sfields(rqdata)); %#ok<NASGU>
  profile off;
  print_profile_summary(profile('info'), 12);
end

function print_stage_summary(results, times)
  fprintf('\n%-20s %10s %10s %10s\n', 'Stage', 'first(s)', 'warm(s)', 'mean(s)');
  fprintf('%s\n', repmat('-', 1, 56));
  for ii = 1:numel(results.stage_names)
    fprintf('%-20s %10.3f %10.3f %10.3f\n', ...
      results.stage_names(ii), ...
      results.first_run_sec(ii), ...
      results.warm_mean_sec(ii), ...
      results.mean_sec(ii));
  end

  total_first = sum(results.first_run_sec, 'omitnan');
  total_warm = sum(results.warm_mean_sec, 'omitnan');
  total_mean = sum(results.mean_sec, 'omitnan');
  fprintf('%s\n', repmat('-', 1, 56));
  fprintf('%-20s %10.3f %10.3f %10.3f\n', 'total_backend', total_first, total_warm, total_mean);

  [~, order] = sort(results.mean_sec, 'descend');
  fprintf('\nBackend stages by mean time:\n');
  for rank = 1:numel(order)
    ii = order(rank);
    share = 100 * results.mean_sec(ii) / total_mean;
    fprintf('%2d. %-20s %8.3f s  (%5.1f%% of backend total)\n', ...
      rank, results.stage_names(ii), results.mean_sec(ii), share);
  end

  if size(times, 1) > 1
    fprintf('\nPer-repetition backend totals:\n');
    rep_totals = sum(times, 2, 'omitnan');
    for rep = 1:numel(rep_totals)
      fprintf('rep %d: %.3f s\n', rep, rep_totals(rep));
    end
  end
end

function print_profile_summary(pinfo, topn)
  if nargin < 2
    topn = 10;
  end

  if isempty(pinfo.FunctionTable)
    fprintf('No profile data captured.\n');
    return;
  end

  ft = struct2table(pinfo.FunctionTable);
  vars = string(ft.Properties.VariableNames);
  name_var = vars(contains(vars, "FunctionName", 'IgnoreCase', true));
  time_var = vars(contains(vars, "TotalTime", 'IgnoreCase', true));
  calls_var = vars(contains(vars, "NumCalls", 'IgnoreCase', true));

  if isempty(name_var) || isempty(time_var)
    disp(ft(1:min(height(ft), topn), :));
    return;
  end

  ft = sortrows(ft, char(time_var(1)), 'descend');
  total_time = sum(ft.(time_var(1)), 'omitnan');
  topn = min(topn, height(ft));

  fprintf('%-3s %-60s %10s %8s %8s\n', '#', 'Function', 'time(s)', 'share', 'calls');
  fprintf('%s\n', repmat('-', 1, 98));
  for ii = 1:topn
    calls = nan;
    if ~isempty(calls_var)
      calls = ft.(calls_var(1))(ii);
    end
    share = 100 * ft.(time_var(1))(ii) / total_time;
    fprintf('%-3d %-60s %10.3f %7.1f%% %8g\n', ...
      ii, ...
      string(ft.(name_var(1))(ii)), ...
      ft.(time_var(1))(ii), ...
      share, ...
      calls);
  end
end
