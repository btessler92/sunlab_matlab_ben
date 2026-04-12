function smoke_test_mousedb_tdt_recording_016A_gui_2024a()
% GUI integration test for MouseDb -> TDT Recording Manager -> RecViewer.

  repo_root = configure_headless_2024a();
  dbfile = get_default_dbfile_2024a(repo_root);
  recroot = fullfile(repo_root, 'RUData', 'KA_expt_RU');
  target_blk = "016A019B020C022D-260313-164827";
  target_rec = "016A-260313-164827";

  cleanup = onCleanup(@close_all_figures);
  app = sunlab.MouseDb();
  drawnow;

  set_dropdown_value(app.DatabaseDropDown, string(dbfile));
  app.DatabaseDropDown.ValueChangedFcn(app.DatabaseDropDown, struct());
  drawnow;

  set_dropdown_value(app.RecRootDropDown, string(recroot));
  app.RecFolderRefreshButton.ButtonPushedFcn(app.RecFolderRefreshButton, struct());
  drawnow;

  rectable = app.RecTable.UserData;
  assert(~isempty(rectable), 'MouseDb recording table stayed empty after scanning %s', recroot);

  blkrow = find(rectable.rowtype == "0__blk" & rectable.blkname == target_blk, 1);
  assert(~isempty(blkrow), 'Target block %s was not visible in MouseDb.', target_blk);

  app.RecTable.CellSelectionCallback(app.RecTable, struct('Indices', [blkrow 1]));
  drawnow;

  rectable = app.RecTable.UserData;
  matrow = find(rectable.rowtype == "1__mat" & rectable.recname == target_rec, 1);
  assert(~isempty(matrow), 'Target recording %s was not exposed after expanding %s.', target_rec, target_blk);

  app.RecTable.CellSelectionCallback(app.RecTable, struct('Indices', [matrow 3]));
  drawnow;

  rec = app.LoadRecButton.UserData;
  assert(~isempty(rec) && any(string(rec.recname) == target_rec), ...
    'MouseDb did not stage %s on the Load Recording button.', target_rec);

  app.LoadRecButton.ButtonPushedFcn(app.LoadRecButton, struct());
  pause(2);
  drawnow;

  figs_after = findall(groot, 'Type', 'figure');
  fig_names = arrayfun(@(x) string(x.Name), figs_after);
  recviewer_fig = figs_after(contains(fig_names, target_rec));
  assert(~isempty(recviewer_fig), ...
    'MouseDb loaded %s, but no RecViewer figure appeared.', target_rec);
  recviewer_axes = findall(recviewer_fig(1), 'Type', 'axes');
  eeg_axes = recviewer_axes(arrayfun(@(ax) strcmp(get(ax, 'Tag'), 'NavEEG') || strcmp(get(ax, 'Tag'), 'ZoomEEG'), recviewer_axes));
  assert(~isempty(eeg_axes), ...
    'MouseDb opened a figure for %s, but the expected RecViewer EEG axes were missing.', target_rec);
  has_eeg_plot = any(arrayfun(@(ax) numel(ax.Children) >= 12, eeg_axes));
  assert(has_eeg_plot, ...
    'MouseDb opened %s, but the RecViewer EEG axes did not render the expected channels.', target_rec);

  fprintf('Loaded DB: %s\n', string(dbfile));
  fprintf('Scanned root: %s\n', string(recroot));
  fprintf('Expanded block: %s\n', target_blk);
  fprintf('Opened recording from MouseDb: %s\n', target_rec);
  fprintf('RecViewer figure: %s\n', recviewer_fig(1).Name);
  disp('MouseDb TDT Recording Manager GUI smoke test passed.');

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
