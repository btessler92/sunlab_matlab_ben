function fig = plot_hfo(figtitle, eeg_raw, eeg_filt, ripple, fastrip, timerange__sec)
%% plot_hfo.m
%   fig = plot_hfo(figtitle, eeg_raw, eeg_filt, ripple, fastrip)
% Plot HFO output.
%
% Input:
%   figtitle - title of figure
%   eeg_raw  - EEG bandpass on raw eeg data
%   eeg_filt - EEG bandpass on filtered eeg data
%   ripple   - Extracted ripple struct 
%   timerange__sec - time range to be plotted

  fs = ripple.cfg.fs__hz;
  tt = (0:numel(eeg_filt.base)-1)/fs;
  trmask = tt >= timerange__sec(1) & tt <= timerange__sec(2);
  tmask2 = false(size(tt));
  tmask4 = false(size(tt));
  tmask2(1:1:end) = true;
  tmask4(1:4:end) = true;
  tmask2 = tmask2 & trmask;
  tmask4 = tmask4 & trmask;

  fig   = figure;
  tiles = tiledlayout(4,1);
  cmap.lines = lines(7);
  cmap.raw   = [0.9 0.9 0.9];
  cmap.eeg   = cmap.lines(1,:);
  cmap.ripp  = cmap.lines(3,:);
  cmap.frip  = cmap.lines(6,:);
  cmap.rippo = 0.5 * cmap.ripp;
  cmap.fripo = 0.4 * cmap.frip;

  ax = [];
  ax(1) = nexttile;
  sd = std(eeg_filt.base);
  if ~isempty(eeg_raw)
    plotBig(tt,eeg_raw.base/sd,'Color',cmap.raw,'LineWidth',2);
  end
  hold on
  plotBig(tt,eeg_filt.base/sd,'Color',cmap.eeg);
  ylim([-15 15]);
  set(gca,'YTick',[-3 0 3],'YGrid','on');
  ylabel('z-score');
  legend('Raw','Stim artefact removed');
  title('EEG');

  ax(2) = nexttile;
  if ~isempty(eeg_raw)
    plotBig(tt,eeg_raw.ripple/ripple.sd,'Color',cmap.raw,'LineWidth',2);
  end
  hold on
  ttnan  = [nan, tt];
  signan = [nan eeg_filt.ripple/ripple.sd];
  plot(tt, signan(2:end),'Color',cmap.eeg);
  ridx = arrayfun(@(x,y) 1+[x:y, 0], ripple.segments.starti, ripple.segments.endi, 'UniformOutput', false);
  ridx = cat(2, ridx{:});
  h1 = plot(ttnan(ridx),signan(ridx),'Color',cmap.ripp);
  isolate_starti = ripple.segments.starti(~ripple.segments.overlap);
  isolate_endi   = ripple.segments.endi(~ripple.segments.overlap);
  ridx = arrayfun(@(x,y) 1+[x:y, 0], isolate_starti, isolate_endi, 'UniformOutput', false);
  ridx = cat(2, ridx{:});
  h2 = plot(ttnan(ridx),signan(ridx),'Color',cmap.rippo);
  h3 = plot(ttnan(isolate_starti+1),signan(isolate_starti+1),'g.', 'MarkerSize', 7);
  ylim([-15 15]);
  set(gca,'YTick',[-3 0 3],'YGrid','on');
  ylabel('z-score');
  title('Ripple (80-200Hz)');
  legend([h3 h2 h1],'Start of non-overlap segment','Non-overlap segments','All valid segments');
  
  
  ax(3) = nexttile;
  if ~isempty(eeg_raw)
    plotBig(tt,eeg_raw.fastrip/fastrip.sd,'Color',cmap.raw,'LineWidth',2);
  end
  hold on
  signan = [nan eeg_filt.fastrip/fastrip.sd];
  plotBig(tt, signan(2:end), 'Color', cmap.eeg);
  ridx = arrayfun(@(x,y) 1+[x:y, 0], fastrip.segments.starti, fastrip.segments.endi, 'UniformOutput', false);
  ridx = cat(2, ridx{:});
  h1 = plot(ttnan(ridx),signan(ridx), 'Color', cmap.frip);
  isolate_starti = fastrip.segments.starti(~fastrip.segments.overlap);
  isolate_endi   = fastrip.segments.endi(~fastrip.segments.overlap);
  ridx = arrayfun(@(x,y) 1+[x:y, 0], isolate_starti, isolate_endi, 'UniformOutput', false);
  ridx = cat(2, ridx{:});
  h2 = plot(ttnan(ridx),signan(ridx), 'Color', cmap.fripo);
  h3 = plot(ttnan(isolate_starti+1),signan(isolate_starti+1),'g.', 'MarkerSize', 7);
  ylim([-15 15]);
  set(gca,'YTick',[-3 0 3],'YGrid','on');
  ylabel('z-score');
  title('Fast Ripple (250-500Hz)');
  legend([h3 h2 h1],'Start of non-overlap segment','Non-overlap segments','All valid segments');

  
  ax(4) = nexttile;
  histT = ripple.histT__sec;
  bar(histT,ripple.hist/ripple.hist_cfg.binsize__sec,1.5,'FaceColor',cmap.ripp,'EdgeColor',cmap.ripp,'LineWidth',1);
  hold on
  bar(histT,ripple.isolate_hist/ripple.hist_cfg.binsize__sec,1,'FaceColor',cmap.rippo,'LineStyle','none');
  bar(histT,-fastrip.hist/ripple.hist_cfg.binsize__sec,1.5,'FaceColor',cmap.frip,'EdgeColor',cmap.frip,'LineWidth',1);
  bar(histT,-fastrip.isolate_hist/ripple.hist_cfg.binsize__sec,1,'FaceColor',cmap.fripo,'LineStyle','none');
  xlabel('time (s)');
  ylabel('Rate (evts/s)');
  legend('Ripple (all)','FastRipple (all)','Ripple (non-overlap)','FastRipple (non-overlap)');
  title(sprintf('HFO Rate (binsize = %.2f sec)', ripple.hist_cfg.binsize__sec));

  pos = get(fig,'Position');
  pos(2)   = pos(2) - pos(4);
  pos(3:4) = 2*pos(3:4);
  set(fig,'Position',pos);
  
  title(tiles, figtitle, 'interpreter', 'none');
  
  linkaxes(ax,'x');
  xlim(ax(1), timerange__sec);
end