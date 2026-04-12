function smoke_test_db_and_local_data_2024a()
% Headless smoke-test for the DB backend plus one local MAT sample.

  repo_root = configure_headless_2024a();
  dbfile = get_default_dbfile_2024a(repo_root);
  matfile_path = get_default_local_mat_sample_2024a(repo_root);

  db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS');

  assert(db.is_valid, 'Database failed to load: %s', dbfile);
  assert(~isempty(db.mousemaster) && db.mousemaster.is_valid, ...
    'Linked mouse database failed to load: %s', string(db.dbsettings.MouseDb));

  expdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path, 'info', 'epocs');

  assert(isfield(expdat, 'info'), 'Loaded MAT sample is missing info.');
  assert(isfield(expdat, 'epocs'), 'Loaded MAT sample is missing epocs.');
  assert(isfield(expdat.info, 'blockname'), 'Loaded MAT sample is missing info.blockname.');

  tank_paths = replace(string(db.recdb.TankPath), filesep, '/');
  local_ru_rows = contains(tank_paths, 'RUData/KA_expt_RU');
  assert(any(local_ru_rows), ...
    'Database loaded, but no RUData/KA_expt_RU rows were found in recdb.');

  exact_match = any(strcmp(string(db.recdb.MATFile), string(erase(matfile_path, ".mat"))));

  fprintf('MATLAB release: %s\n', version('-release'));
  fprintf('Database file: %s\n', dbfile);
  fprintf('Mouse DB file: %s\n', db.mousemaster.excelfile);
  fprintf('Recording rows: %d\n', height(db.recdb));
  fprintf('RUData rows in DB: %d\n', sum(local_ru_rows));
  fprintf('Local MAT sample: %s\n', matfile_path);
  fprintf('Loaded sample blockname: %s\n', string(expdat.info.blockname));
  fprintf('Exact DB match for sample MATFile: %d\n', exact_match);

  if ~exact_match
    fprintf(['Note: the selected local sample is not represented by an exact MATFile row ' ...
      'in the current CA1 database, so this smoke test validates DB loading and local ' ...
      'sample loading as two backend checks.\n']);
  end

  disp('Database + local data smoke test passed.');
end
