function fig = plot_rmstimresp(figtitle, data_raw, data_rmstim, cfg)
%% plot_rmstimresp.m
%   fig = plot_rmstimresp(figtitle, data_raw, data_rmstim)
% Plot artefact removal results.
%
% Input:
%   figtitle    - title of figure
%   data_raw    - Stream data before artefact removal
%   data_rmstim - Stream data after artegact removal
%   cfg         - Config output from remove_stimartefact()

  fs    = cfg.fs__hz;
  [Praw1, ff] = pwelch(data_raw, 2^16, [], [], fs);
  Praw2 = pwelch(data_rmstim, 2^16, [], [], fs);

  FR = {[0 80], [80 200], [250 500]};
  fr = cellfun(@(x) ff >= x(1) & ff <= x(2), FR, 'UniformOutput', false);

  tt = 1000 * cfg.sniprng / fs;
  
  fig   = figure;
  tiles = tiledlayout(3,4);
  ax    = [];

  ax(1,1) = nexttile(1);
  plot(tt,1e6*cfg.snips');
  ylabel('uV');
  title('Direct stim response');
  ax(2,1) = nexttile(5);
  plot(tt,1e6*cfg.dsnips');
  ylabel('uV');
  title('Stim response subtracted');
  ax(3,1) = nexttile(9);
  plot(tt(cfg.svdidx),1e6*cfg.stimart');
  ylabel('uV');
  xlabel('time (ms)');
  title('Extracted stim response');

  ax(1,2) = nexttile(2);
  plot(ff(fr{1}),1e6*sqrt(Praw1(fr{1})));
  title('Amplitude spectrum (0-80Hz)')
  ax(2,2) = nexttile(6);
  plot(ff(fr{1}),1e6*sqrt(Praw2(fr{1})));
  ax(3,2) = nexttile(10);
  plot(ff(fr{1}),100*(1-sqrt(Praw2(fr{1}))./sqrt(Praw1(fr{1}))));
  ylabel('%');
  xlabel('Hz');
  title('Reduction');

  ax(1,3) = nexttile(3);
  plot(ff(fr{2}),1e6*sqrt(Praw1(fr{2})));
  title('Amplitude spectrum (80-200Hz)')
  ax(2,3) = nexttile(7);
  plot(ff(fr{2}),1e6*sqrt(Praw2(fr{2})));
  ax(3,3) = nexttile(11);
  plot(ff(fr{2}),100*(1-sqrt(Praw2(fr{2}))./sqrt(Praw1(fr{2}))));
  xlabel('Hz');

  ax(1,4) = nexttile(4);
  plot(ff(fr{3}),1e6*sqrt(Praw1(fr{3})));
  title('Amplitude spectrum (250-500Hz)')
  ax(2,4) = nexttile(8);
  plot(ff(fr{3}),1e6*sqrt(Praw2(fr{3})));
  ax(3,4) = nexttile(12);
  plot(ff(fr{3}),100*(1-sqrt(Praw2(fr{3}))./sqrt(Praw1(fr{3}))));
  xlabel('Hz');

  linkaxes(ax(:,1));
  ylim(ax(1,1), 4*1e6*sunlab.utils.estlims(cfg.snips(:)));
  
  linkaxes(ax(:,2),'x');
  linkaxes(ax(:,3),'x');
  linkaxes(ax(:,4),'x');
  xlim(ax(1,1),tt([1 end]));
  xlim(ax(1,2),FR{1});
  xlim(ax(1,3),FR{2});
  xlim(ax(1,4),FR{3});
  ylim(ax(3,2),[0 100]);
  ylim(ax(3,3),[0 100]);
  ylim(ax(3,4),[0 100]);

  title(tiles, figtitle, 'interpreter', 'none');
  pos = get(fig,'Position');
  pos(2)   = pos(2) - pos(4);
  pos(3:4) = 2*pos(3:4);
  set(fig,'Position',pos)
end