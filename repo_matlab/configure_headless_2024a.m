function repo_root = configure_headless_2024a()
% Configure MATLAB R2024a for headless runs from this repository.

  this_file = mfilename('fullpath');
  repo_root = fileparts(fileparts(this_file));
  code_root = fullfile(repo_root, 'Matlab', 'GitHub', 'sunlab_matlab');

  assert(isfolder(code_root), ...
    'sunlab_matlab code root not found: %s', code_root);

  % Put the +sunlab package root on path first.
  addpath(code_root);

  % Use the upstream bootstrap where possible.
  sunlab.addpath(false);
end
