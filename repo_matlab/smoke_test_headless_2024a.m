function smoke_test_headless_2024a()
% Smoke-test headless MATLAB R2024a startup for this repository.

  repo_root = configure_headless_2024a();
  release_name = version('-release');

  fprintf('MATLAB release: %s\n', release_name);
  fprintf('Working directory: %s\n', pwd);
  fprintf('Repo root: %s\n', repo_root);
  fprintf('sunlab.addpath: %s\n', which('sunlab.addpath'));
  fprintf('TDTbin2mat: %s\n', which('TDTbin2mat'));

  assert(strcmp(release_name, '2024a'), ...
    'Expected MATLAB release 2024a but found %s', release_name);
  assert(~isempty(which('sunlab.addpath')), ...
    'sunlab.addpath is not available on the MATLAB path');
  assert(~isempty(which('TDTbin2mat')), ...
    'TDTbin2mat is not available on the MATLAB path');

  disp('Headless MATLAB R2024a smoke test passed.');
end
