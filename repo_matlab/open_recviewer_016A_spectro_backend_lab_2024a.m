function app = open_recviewer_016A_spectro_backend_lab_2024a(backend, target_fs)
% Open the local RecViewer fixture, then re-render spectrogram panes with a
% lab backend so visual behavior can be compared without changing the app.

  if nargin < 1 || isempty(backend)
    backend = "stft_multichannel_meanpower";
  end
  if nargin < 2
    target_fs = [];
  end

  app = open_recviewer_016A_2024a();

  cfg = struct( ...
    'parfeval', false, ...
    'spwin__s', 2/3, ...
    'spovl__pc', 0, ...
    'movwin__s', 1, ...
    'getnew', true, ...
    'chan', 0, ...
    'merged', true, ...
    'maxfreq', 250, ...
    'wfilt2', [3 2], ...
    'backend', string(backend));

  if ~isempty(target_fs)
    cfg.target_fs = target_fs;
  elseif contains(string(backend), "overview")
    cfg.target_fs = 512;
  end

  t0 = tic;
  H = app.recplot.plotSpectro([app.ui.ax.navspc, app.ui.ax.zoomspc], cfg);
  app.plotSpectroReady(H);
  elapsed = toc(t0);

  app.ui.fig.Name = sprintf('%s [%s]', app.ui.fig.Name, string(backend));
  fprintf('Re-rendered RecViewer spectrogram panes with backend %s in %.3f s\n', ...
    string(backend), elapsed);
end
