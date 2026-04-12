function matfile_path = get_default_local_mat_sample_2024a(repo_root)
% Return a small local MAT sample for headless data-load testing.

  if ~exist('repo_root', 'var') || repo_root == ""
    this_file = mfilename('fullpath');
    repo_root = fileparts(fileparts(this_file));
  end

  candidates = [
    string(fullfile(repo_root, 'RUData', 'KA_expt_RU', ...
      '016A019B020C022D-260313-164827', '016A-260313-164827.mat'))
    string(fullfile(repo_root, 'RUData', 'KA_expt_RU', ...
      '016A019B020C022D-260313-164827', '019B-260313-164827.mat'))
    string(fullfile(repo_root, 'RUData', 'KA_expt_RU', ...
      '016A019B020C022D-260313-164827', '020C-260313-164827.mat'))
    string(fullfile(repo_root, 'RUData', 'KA_expt_RU', ...
      '016A019B020C022D-260313-164827', '022D-260313-164827.mat'))
  ];

  matfile_path = "";
  for ii = 1:numel(candidates)
    if isfile(candidates(ii))
      matfile_path = candidates(ii);
      return;
    end
  end

  error('Could not find a local MAT sample under RUData.');
end
