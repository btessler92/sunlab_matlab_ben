function results = benchmark_recviewer_stage_diagnostics_2024a(reps)
% Detailed stage timings for the current default RecViewer pipeline.

  if nargin < 1
    reps = 1;
  end

  repo_root = configure_headless_2024a();
  dbfile = get_default_dbfile_2024a(repo_root);
  matfile_path = get_default_local_016A_matfile_2024a(repo_root);

  stage_names = [ ...
    "db_ctor" ...
    "load_info_epocs" ...
    "load_full_mat" ...
    "sev_stream_load" ...
    "db_seizure_lookup" ...
    "recplot_ctor" ...
    "eeg_plot_total" ...
    "spectro_compute_current" ...
    "spectro_render_only" ...
    "spectro_total_current" ...
    "direct_recviewer_open" ...
    ];
  times = nan(reps, numel(stage_names));
  details = cell(reps, 1);

  for rep = 1:reps
    close_all_figures();

    rep_details = struct();

    t0 = tic;
    db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS');
    times(rep, 1) = toc(t0);
    assert(db.is_valid, 'Database failed to load on rep %d.', rep);

    t0 = tic;
    expinfo = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path, 'info', 'epocs');
    times(rep, 2) = toc(t0);

    t0 = tic;
    expdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path);
    times(rep, 3) = toc(t0);

    sfields = fieldnames(expdat.streams);
    rqdata = startsWith(sfields, {'Raw','EEG','GC','RC','IG','IR','Wav','Lux'});
    t0 = tic;
    expdat = sunlab.tdt.getstreamdata(expdat, sfields(rqdata));
    times(rep, 4) = toc(t0);

    t0 = tic;
    expid = db.findExpID(expdat);
    szlist = db.getExpSeizureList(expid); %#ok<NASGU>
    times(rep, 5) = toc(t0);

    t0 = tic;
    recplot = sunlab.seizurego.RecPlotter(expdat);
    times(rep, 6) = toc(t0);

    fig = figure('Visible', 'off');
    cleanup_fig = onCleanup(@() safe_close(fig));
    ax_naveeg = axes('Parent', fig);
    ax_zoomeeg = axes('Parent', fig);
    ax_navspc = axes('Parent', fig);
    ax_zoomspc = axes('Parent', fig);

    eegcfg = struct('chan', 0, 'photom', 1, 'parfeval', false);
    eegcfg.plotcfg = struct('plot_orgdata', {false true}, ...
      'XLim', {recplot.data.time_ranges(1) + [0 7200], ...
               recplot.data.time_ranges(1) + [0 120]});
    t0 = tic;
    F_eeg = recplot.plotEEG([ax_naveeg, ax_zoomeeg], eegcfg);
    if ~iscell(F_eeg)
      wait(F_eeg);
    end
    drawnow;
    times(rep, 7) = toc(t0);

    scfg = get_current_spectro_cfg(recplot.data.time_ranges(1));

    t0 = tic;
    spectro = compute_current_recviewer_spectro(recplot.data.streams.EEG, scfg);
    times(rep, 8) = toc(t0);
    rep_details.spectro_size = size(spectro.spectroP);
    rep_details.spectro_freq_max = double(max(spectro.spectroF));
    rep_details.spectro_time_bins = size(spectro.spectroP, 2);

    t0 = tic;
    render_spectro_on_axes(spectro, [ax_navspc, ax_zoomspc], scfg);
    drawnow;
    times(rep, 9) = toc(t0);

    cla(ax_navspc);
    cla(ax_zoomspc);
    drawnow;
    t0 = tic;
    recplot.plotSpectro([ax_navspc, ax_zoomspc], scfg);
    drawnow;
    times(rep, 10) = toc(t0);

    recdat = struct();
    [recdat.tdtfolder, recdat.recname] = fileparts(char(matfile_path));
    recdat.EXPID = missing;
    recdat.Mouse = string(expinfo.info.mouse);
    recdat.reviewtxt = "";
    recdat.ImplantType = "";
    recdat.ExpGroup = "";

    close_all_figures();
    t0 = tic;
    app = sunlab.app.RecViewer(db, recdat); %#ok<NASGU>
    drawnow;
    pause(0.2);
    drawnow;
    times(rep, 11) = toc(t0);
    close_all_figures();

    details{rep} = rep_details;
    clear cleanup_fig;
  end

  results = struct();
  results.reps = reps;
  results.matfile_path = string(matfile_path);
  results.stage_names = stage_names;
  results.times_sec = times;
  results.mean_sec = mean(times, 1, 'omitnan');
  results.details = details;

  fprintf('RecViewer stage diagnostics target: %s\n', string(matfile_path));
  print_stage_summary(results);

  fprintf('\nProfiling direct RecViewer open...\n');
  profile clear;
  profile on;
  db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS');
  expinfo = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path, 'info');
  recdat = struct();
  [recdat.tdtfolder, recdat.recname] = fileparts(char(matfile_path));
  recdat.EXPID = missing;
  recdat.Mouse = string(expinfo.info.mouse);
  recdat.reviewtxt = "";
  recdat.ImplantType = "";
  recdat.ExpGroup = "";
  app = sunlab.app.RecViewer(db, recdat); %#ok<NASGU>
  drawnow;
  pause(0.2);
  drawnow;
  profile off;
  print_profile_summary(profile('info'), 18);
  close_all_figures();
end

function scfg = get_current_spectro_cfg(toffset)
  scfg = struct( ...
    'parfeval', false, ...
    'spwin__s', 2/3, ...
    'spovl__pc', 0, ...
    'movwin__s', 1, ...
    'getnew', false, ...
    'chan', 0, ...
    'merged', true, ...
    'maxfreq', 250, ...
    'wfilt2', [3 2], ...
    'qlim', [1e-4 0.999], ...
    'cmap', sunlab.utils.fake_cmap_gamma(@jet, 256, 0.55), ...
    'hotkeys', '', ...
    'toffset__s', double(toffset), ...
    'is_multispectro', false);
end

function spectro = compute_current_recviewer_spectro(eegdat, scfg)
  if isfield(eegdat, 'channels')
    chan = eegdat.channels;
  elseif isfield(eegdat, 'channel')
    chan = eegdat.channel;
  else
    chan = 1:size(eegdat.data, 1);
  end

  sbase = cell(1, numel(chan));
  for cc = 1:numel(chan)
    sbase{chan(cc)} = sunlab.eeg.getEEGSpectro(eegdat.data(chan(cc), :), eegdat.fs, scfg);
    sbase{chan(cc)} = crop_and_cast_spectro(sbase{chan(cc)}, scfg);
  end

  spectro = sbase{chan(1)};
  FF = fieldnames(spectro);
  for ff = 1:numel(FF)
    for cc = 2:numel(chan)
      spectro.(FF{ff}) = spectro.(FF{ff}) + sbase{chan(cc)}.(FF{ff});
    end
    spectro.(FF{ff}) = spectro.(FF{ff}) / numel(chan);
  end

  spectro.spectroP = spectro.spectroP - mean(spectro.spectroP, 2);
  if isfield(scfg, 'wfilt2') && ~isempty(scfg.wfilt2)
    spectro.spectroP = wiener2(spectro.spectroP, scfg.wfilt2);
  end
end

function spectro = crop_and_cast_spectro(spectro, scfg)
  if isfield(scfg, 'maxfreq')
    fmask = spectro.spectroF <= scfg.maxfreq;
    spectro.spectroF = spectro.spectroF(fmask);
    spectro.spectroP = spectro.spectroP(fmask, :);
  end
  spectroT = spectro.spectroT;
  spectro = structfun(@single, spectro, 'UniformOutput', false);
  spectro.spectroT = spectroT;
end

function print_stage_summary(results)
  fprintf('%-28s %10s\n', 'Stage', 'mean(s)');
  fprintf('%s\n', repmat('-', 1, 42));
  for ii = 1:numel(results.stage_names)
    fprintf('%-28s %10.3f\n', results.stage_names(ii), results.mean_sec(ii));
  end
  fprintf('%s\n', repmat('-', 1, 42));
  fprintf('%-28s %10.3f\n', 'sum_measured_stages', sum(results.mean_sec, 'omitnan'));
end

function print_profile_summary(pinfo, topn)
  if nargin < 2
    topn = 12;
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
      ii, string(ft.(name_var(1))(ii)), ft.(time_var(1))(ii), share, calls);
  end
end

function render_spectro_on_axes(spectro, axes_list, scfg)
  for aa = 1:numel(axes_list)
    ax = axes_list(aa);
    cla(ax);
    imagesc(ax, spectro.spectroT, spectro.spectroF, spectro.spectroP);
    colormap(ax, scfg.cmap);
    axis(ax, 'xy');
    ylim(ax, [0 200]);
    tticks = unique(round(spectro.spectroT/300)) * 300;
    set(ax, 'XTick', tticks, 'YTickMode', 'auto', 'YTickLabelMode', 'auto');
    clim = quantile(spectro.spectroP(:), [0.1 0.999]);
    ax.CLim = clim + [-1 1] * eps('single');
  end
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

function safe_close(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end
