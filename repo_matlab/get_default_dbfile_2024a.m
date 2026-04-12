function dbfile = get_default_dbfile_2024a(repo_root)
% Return the default seizure/recording database file for this repo.

  if ~exist('repo_root', 'var') || repo_root == ""
    this_file = mfilename('fullpath');
    repo_root = fileparts(fileparts(this_file));
  end

  candidates = [
    string(fullfile(repo_root, 'ExperimentDB', 'CA1-KA-DosageS_V4.xls'))
    string(fullfile(repo_root, 'ExperimentDB', 'CA1-KA-DosageS_V4 copy.xls'))
  ];

  dbfile = "";
  for ii = 1:numel(candidates)
    if isfile(candidates(ii))
      dbfile = candidates(ii);
      return;
    end
  end

  error('Could not find a default CA1 database file under ExperimentDB.');
end
