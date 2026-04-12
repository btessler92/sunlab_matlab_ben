function patched_matfile = prepare_localized_matfile_2024a(source_matfile, repo_root)
% Create a temporary MAT file with tdtheader paths localized for macOS.

  if ~exist('repo_root', 'var') || repo_root == ""
    this_file = mfilename('fullpath');
    repo_root = fileparts(fileparts(this_file));
  end

  assert(isfile(source_matfile), 'Source MAT file not found: %s', source_matfile);

  source_matfile = string(source_matfile);
  src = load(source_matfile);
  [blk_folder, recname] = fileparts(source_matfile);

  tevfiles = dir(fullfile(blk_folder, '*.tev'));
  assert(~isempty(tevfiles), 'No TEV file found beside %s', source_matfile);
  local_tev = fullfile(blk_folder, tevfiles(1).name);

  if isfield(src, 'tdtheader')
    src.tdtheader.tevPath = char(local_tev);
  end
  if isfield(src, 'info')
    src.info.blockdir = char(blk_folder);
    src.info.tankpath = fileparts(char(blk_folder));
    src.info.TEV = tevfiles(1).name;
  end

  patched_matfile = fullfile(blk_folder, recname + "_maclocal.mat");
  save(patched_matfile, '-struct', 'src');
end
