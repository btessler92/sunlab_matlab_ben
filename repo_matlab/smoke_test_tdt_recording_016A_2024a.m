function smoke_test_tdt_recording_016A_2024a()
% Smoke-test the exact 016A-260313-164827 TDT Recording Manager item.

  repo_root = configure_headless_2024a();
  rec_root = fullfile(repo_root, 'RUData', 'KA_expt_RU');
  blk_folder = fullfile(rec_root, '016A019B020C022D-260313-164827');
  matfile_path = fullfile(blk_folder, '016A-260313-164827.mat');

  assert(isfolder(rec_root), 'Recording root not found: %s', rec_root);
  assert(isfolder(blk_folder), 'Block folder not found: %s', blk_folder);
  assert(isfile(matfile_path), 'MAT file not found: %s', matfile_path);

  matfiles = dir(fullfile(blk_folder, '*.mat'));
  matnames = string({matfiles.name})';
  recname = erase(string(matfile_path), ".mat");
  [~, recname] = fileparts(recname);

  assert(any(matnames == "016A-260313-164827.mat"), ...
    '016A-260313-164827.mat was not discovered in the block folder.');

  tevfiles = dir(fullfile(blk_folder, '*.tev'));
  assert(~isempty(tevfiles), 'No .tev file found in block folder: %s', blk_folder);

  dbfile = get_default_dbfile_2024a(repo_root);
  db = sunlab.szdb.SunLabExcelDb4(dbfile, 'AS-IS');
  assert(db.is_valid, 'Database failed to load: %s', dbfile);

  exact_db_match = any(strcmp(string(db.recdb.MATFile), recname));
  tank_paths = replace(string(db.recdb.TankPath), filesep, '/');
  ru_rows = contains(tank_paths, 'RUData/KA_expt_RU');

  expdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path);
  assert(isfield(expdat, 'tdtheader') && isfield(expdat.tdtheader, 'tevPath'), ...
    'Exact recording loaded, but tdtheader.tevPath is missing.');
  assert(isfile(expdat.tdtheader.tevPath), ...
    'Exact recording loaded, but tdtheader.tevPath was not repaired to a local file: %s', ...
    string(expdat.tdtheader.tevPath));
  expdat = sunlab.tdt.getstreamdata(expdat, {'EEGA', 'RawA'});
  stream_fields = string(fieldnames(expdat.streams));

  assert(isfield(expdat, 'streams') && ~isempty(stream_fields), ...
    'Exact recording loaded, but no streams were present.');
  assert(isfield(expdat, 'info') && isfield(expdat.info, 'blockname'), ...
    'Exact recording loaded, but info.blockname is missing.');

  fprintf('MATLAB release: %s\n', version('-release'));
  fprintf('Recording root: %s\n', rec_root);
  fprintf('Block folder: %s\n', blk_folder);
  fprintf('Selected recname: %s\n', recname);
  fprintf('MAT files discovered in block: %d\n', numel(matfiles));
  fprintf('TEV files discovered in block: %d\n', numel(tevfiles));
  fprintf('Loaded blockname: %s\n', string(expdat.info.blockname));
  fprintf('Resolved TEV path: %s\n', string(expdat.tdtheader.tevPath));
  fprintf('Loaded stream count: %d\n', numel(stream_fields));
  fprintf('First streams: %s\n', strjoin(stream_fields(1:min(6,end)), ', '));
  fprintf('RUData rows in CA1 DB: %d\n', sum(ru_rows));
  fprintf('Exact DB match for recname: %d\n', exact_db_match);

  if ~exact_db_match
    fprintf(['Note: this recording is discoverable from the TDT Recording Manager scan, ' ...
      'but it does not currently have an exact MATFile row in the selected CA1 DB.\n']);
  end

  disp('Exact TDT recording smoke test passed.');
end
