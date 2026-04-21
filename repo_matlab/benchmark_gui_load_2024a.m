function results = benchmark_gui_load_2024a(reps)
% Benchmark GUI load stages for RecViewer and MouseDb on macOS.

  if nargin < 1
    reps = 2;
  end

  repo_root = configure_headless_2024a();
  dbfile = get_default_dbfile_2024a(repo_root);
  recroot = fullfile(repo_root, 'RUData', 'KA_expt_RU');
  matfile_path = get_default_local_016A_matfile_2024a(repo_root);
  target_blk = "016A019B020C022D-260313-164827";
  target_rec = "016A-260313-164827";

  expinfo = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path, 'info');
  recdat = struct();
  [recdat.tdtfolder, recdat.recname] = fileparts(char(matfile_path));
  recdat.EXPID = missing;
  recdat.Mouse = string(expinfo.info.mouse);
  recdat.reviewtxt = "";
  recdat.ImplantType = "";
  recdat.ExpGroup = "";

  recviewer_times = nan(reps, 1);
  mouse_times = nan(reps, 4);

  for rep = 1:reps
    close_all_figures();

    db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS');
    t0 = tic;
    app = sunlab.app.RecViewer(db, recdat);
    drawnow;
    pause(0.2);
    drawnow;
    recviewer_times(rep) = toc(t0);
    assert(isfield(app.ui.ax.naveeg.UserData, 'eeglines'), ...
      'RecViewer did not render EEG lines on rep %d.', rep);
    assert(numel(app.ui.ax.naveeg.UserData.eeglines.h_and_l.h_line{1}) >= 12, ...
      'RecViewer rendered too few EEG channels on rep %d.', rep);
    close_all_figures();

    app = sunlab.MouseDb();
    drawnow;

    t0 = tic;
    set_dropdown_value(app.DatabaseDropDown, string(dbfile));
    app.DatabaseDropDown.ValueChangedFcn(app.DatabaseDropDown, struct());
    drawnow;
    mouse_times(rep, 1) = toc(t0);

    t0 = tic;
    set_dropdown_value(app.RecRootDropDown, string(recroot));
    app.RecFolderRefreshButton.ButtonPushedFcn(app.RecFolderRefreshButton, struct());
    drawnow;
    mouse_times(rep, 2) = toc(t0);

    rectable = app.RecTable.UserData;
    blkrow = find(rectable.rowtype == "0__blk" & rectable.blkname == target_blk, 1);
    assert(~isempty(blkrow), 'Target block missing on rep %d.', rep);
    t0 = tic;
    app.RecTable.CellSelectionCallback(app.RecTable, struct('Indices', [blkrow 1]));
    drawnow;
    mouse_times(rep, 3) = toc(t0);

    rectable = app.RecTable.UserData;
    matrow = find(rectable.rowtype == "1__mat" & rectable.recname == target_rec, 1);
    assert(~isempty(matrow), 'Target recording missing on rep %d.', rep);
    app.RecTable.CellSelectionCallback(app.RecTable, struct('Indices', [matrow 3]));
    drawnow;

    t0 = tic;
    app.LoadRecButton.ButtonPushedFcn(app.LoadRecButton, struct());
    drawnow;
    pause(0.5);
    drawnow;
    mouse_times(rep, 4) = toc(t0);

    figs_after = findall(groot, 'Type', 'figure');
    fig_names = arrayfun(@(x) string(x.Name), figs_after);
    recviewer_fig = figs_after(contains(fig_names, target_rec));
    assert(~isempty(recviewer_fig), 'MouseDb did not open the target RecViewer on rep %d.', rep);
    close_all_figures();
  end

  results = struct();
  results.reps = reps;
  results.recviewer_open_sec = recviewer_times;
  results.mousedb_stage_names = ["db_select", "rec_scan", "blk_expand", "load_recording"];
  results.mousedb_times_sec = mouse_times;

  fprintf('GUI benchmark target: %s\n', string(matfile_path));
  fprintf('Repetitions: %d\n', reps);

  fprintf('\nRecViewer direct-open timing:\n');
  print_vector_summary('recviewer_open', recviewer_times);

  fprintf('\nMouseDb staged timings:\n');
  print_matrix_summary(results.mousedb_stage_names, mouse_times);

  fprintf('\nProfiling direct RecViewer open...\n');
  close_all_figures();
  db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS');
  profile clear;
  profile on;
  app = sunlab.app.RecViewer(db, recdat); %#ok<NASGU>
  drawnow;
  pause(0.2);
  drawnow;
  profile off;
  print_profile_summary(profile('info'), 15);
  close_all_figures();
end

function print_vector_summary(label, values)
  if numel(values) > 1
    warm_mean = mean(values(2:end), 'omitnan');
  else
    warm_mean = values(1);
  end
  fprintf('%-20s first=%7.3f s  warm=%7.3f s  mean=%7.3f s\n', ...
    label, values(1), warm_mean, mean(values, 'omitnan'));
  for ii = 1:numel(values)
    fprintf('rep %d: %.3f s\n', ii, values(ii));
  end
end

function print_matrix_summary(stage_names, times)
  first_run = times(1, :);
  if size(times, 1) > 1
    warm_mean = mean(times(2:end, :), 1, 'omitnan');
  else
    warm_mean = first_run;
  end
  mean_vals = mean(times, 1, 'omitnan');
  total_mean = sum(mean_vals, 'omitnan');

  fprintf('%-18s %10s %10s %10s\n', 'Stage', 'first(s)', 'warm(s)', 'mean(s)');
  fprintf('%s\n', repmat('-', 1, 54));
  for ii = 1:numel(stage_names)
    fprintf('%-18s %10.3f %10.3f %10.3f\n', ...
      stage_names(ii), first_run(ii), warm_mean(ii), mean_vals(ii));
  end
  fprintf('%s\n', repmat('-', 1, 54));
  fprintf('%-18s %10.3f %10.3f %10.3f\n', 'mouse_total', ...
    sum(first_run, 'omitnan'), sum(warm_mean, 'omitnan'), total_mean);

  [~, order] = sort(mean_vals, 'descend');
  fprintf('\nMouseDb stages by mean time:\n');
  for rank = 1:numel(order)
    ii = order(rank);
    fprintf('%2d. %-18s %8.3f s  (%5.1f%% of MouseDb total)\n', ...
      rank, stage_names(ii), mean_vals(ii), 100 * mean_vals(ii) / total_mean);
  end
end

function print_profile_summary(pinfo, topn)
  if isempty(pinfo.FunctionTable)
    fprintf('No profile data captured.\n');
    return;
  end
  ft = struct2table(pinfo.FunctionTable);
  vars = string(ft.Properties.VariableNames);
  name_var = vars(contains(vars, "FunctionName", 'IgnoreCase', true));
  time_var = vars(contains(vars, "TotalTime", 'IgnoreCase', true));
  calls_var = vars(contains(vars, "NumCalls", 'IgnoreCase', true));
  ft = sortrows(ft, char(time_var(1)), 'descend');
  topn = min(topn, height(ft));
  total_time = sum(ft.(time_var(1)), 'omitnan');

  fprintf('%-3s %-60s %10s %8s %8s\n', '#', 'Function', 'time(s)', 'share', 'calls');
  fprintf('%s\n', repmat('-', 1, 98));
  for ii = 1:topn
    calls = nan;
    if ~isempty(calls_var)
      calls = ft.(calls_var(1))(ii);
    end
    fprintf('%-3d %-60s %10.3f %7.1f%% %8g\n', ...
      ii, string(ft.(name_var(1))(ii)), ft.(time_var(1))(ii), ...
      100 * ft.(time_var(1))(ii) / total_time, calls);
  end
end

function set_dropdown_value(dropdown, value)
  items = string(dropdown.Items);
  items = unique([items(:); value(:)], 'stable');
  dropdown.Items = cellstr(items);
  dropdown.Value = char(value(1));
end

function close_all_figures()
  figs = findall(groot, 'Type', 'figure');
  for ii = 1:numel(figs)
    if isvalid(figs(ii))
      try
        close(figs(ii));
      catch
      end
    end
  end
end
