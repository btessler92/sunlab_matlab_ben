function app = open_recviewer_016A_2024a(close_after_sec)
% Open RecViewer for the exact 016A-260313-164827 local recording.
% This follows the normal DB-bound load path on macOS.

  if ~exist('close_after_sec', 'var')
    close_after_sec = 0;
  end

  repo_root = configure_headless_2024a();
  dbfile = get_default_dbfile_2024a(repo_root);
  db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS');
  assert(db.is_valid, 'Database failed to load: %s', dbfile);
  matfile_path = get_default_local_016A_matfile_2024a(repo_root);
  expinfo = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path, 'info');

  recdat = struct();
  [recdat.tdtfolder, recdat.recname] = fileparts(char(matfile_path));
  recdat.EXPID = missing;
  recdat.Mouse = string(expinfo.info.mouse);
  recdat.reviewtxt = "";
  recdat.ImplantType = "";
  recdat.ExpGroup = "";

  app = sunlab.app.RecViewer(db, recdat);
  drawnow;
  pause(0.5);
  drawnow;

  assert(isprop(app, 'ui') && isfield(app.ui, 'fig') && isvalid(app.ui.fig), ...
    'RecViewer did not create a valid figure.');
  assert(isprop(app, 'db') && ~isempty(app.db) && app.db.is_valid, ...
    'RecViewer did not retain the DB-bound load path.');
  assert(isfield(app.tdtdat, 'tdtheader') && isfile(app.tdtdat.tdtheader.tevPath), ...
    'RecViewer did not resolve a local TEV path for the recording.');
  assert(isfield(app.ui.ax.naveeg.UserData, 'eeglines'), ...
    'RecViewer did not populate the navigation EEG plot state.');
  assert(isfield(app.ui.ax.zoomeeg.UserData, 'eeglines'), ...
    'RecViewer did not populate the zoom EEG plot state.');
  assert(numel(app.ui.ax.naveeg.UserData.eeglines.h_and_l.h_line{1}) == size(app.recplot.data.streams.EEG.data, 1), ...
    'RecViewer navigation EEG plot is missing one or more channels.');
  assert(numel(app.ui.ax.zoomeeg.UserData.eeglines.h_and_l.h_line{1}) == size(app.recplot.data.streams.EEG.data, 1), ...
    'RecViewer zoom EEG plot is missing one or more channels.');
  assert(numel(app.ui.ax.navspc.Children) >= 2 && numel(app.ui.ax.zoomspc.Children) >= 2, ...
    'RecViewer spectrogram axes did not render.');

  fprintf('Opened RecViewer for: %s\n', matfile_path);
  fprintf('Resolved TEV path: %s\n', string(app.tdtdat.tdtheader.tevPath));
  fprintf('RecViewer mode: %s\n', string(app.mode));
  fprintf('Rendered EEG channels: %d\n', numel(app.ui.ax.naveeg.UserData.eeglines.h_and_l.h_line{1}));

  if close_after_sec > 0
    pause(close_after_sec);
    if isfield(app.ui, 'fig') && isvalid(app.ui.fig)
      close(app.ui.fig);
      drawnow;
    end
  end
end
