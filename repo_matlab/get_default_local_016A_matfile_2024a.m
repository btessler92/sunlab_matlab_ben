function matfile_path = get_default_local_016A_matfile_2024a(repo_root)
% Return the exact 016A MAT file from the local RUData sample.

  if ~exist('repo_root', 'var') || repo_root == ""
    this_file = mfilename('fullpath');
    repo_root = fileparts(fileparts(this_file));
  end

  matfile_path = fullfile(repo_root, 'RUData', 'KA_expt_RU', ...
    '016A019B020C022D-260313-164827', '016A-260313-164827.mat');

  assert(isfile(matfile_path), ...
    'Expected local 016A MAT file not found: %s', matfile_path);
end
