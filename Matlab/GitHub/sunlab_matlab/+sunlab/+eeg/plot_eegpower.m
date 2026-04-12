function fig = plot_eegpower(figtitle, eegpower, timerange__sec)
%% plot_eegpower.m
%   fig = plot_eegpower(eegpower)
% Plots to review EEG ahdn HFO power.
%
% Input:
%   figtitle  - title of figure
%   eeg_power - eeg power struct to be plotted (from compute_HFOeegpower())
%   timerange__sec - time range to be plotted

nrows = 1 + isfield(eegpower,'ripple') + isfield(eegpower,'fastrip');

fig = figure;
tiles = tiledlayout(nrows,1);
ax = [];

tt = (0:(size(eegpower.bands.base,2)-1)) / eegpower.cfg.fs__hz;
trmask = tt >= timerange__sec(1) & tt <= timerange__sec(2);
tmask  = false(size(tt));
tmask(1:128:end) = true;
tmask  = tmask & trmask;

ax(1) = nexttile;
plot(tt(tmask),sunlab.eeg.powerDb(eegpower.bands.base(1,tmask)),'k');
hold on;
plot(tt(tmask),sunlab.eeg.powerDb(eegpower.bands.ripple(1,tmask)),'b');
plot(tt(tmask),sunlab.eeg.powerDb(eegpower.bands.ripple(1,tmask)),'r');
y0 = ylim;
xlabel('Time (s)');
ylabel('dB');
legend('Base band (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)', ... 
      'Location','EastOutside');

if isfield(eegpower,'ripple')
  ax(end+1) = nexttile;
  plot(tt(tmask),sunlab.eeg.powerDb(eegpower.bands.ripple(1,tmask)),':','Color',[.7 .7 .7]);
  hold on;
  plot(tt(tmask),sunlab.eeg.powerDb(eegpower.ripple.allseg(1,tmask)+eps),'Color',[0.6 0.6 1],'LineWidth',3);
  if isfield(eegpower.ripple,'isolate')
    plot(tt(tmask),sunlab.eeg.powerDb(eegpower.ripple.isolate(1,tmask)+eps),'b');
    legend('Ripple band power','Ripple segments only','Non-overlap Ripples only', ...
      'Location','EastOutside');
  else
    legend('Ripple band power','Ripple segments only', ...
        'Location','EastOutside');
  end
  yl = ylim;
  ylim([y0(1) yl(2)]);
  xlabel('Time (s)');
  ylabel('dB');
  title('Ripple band (80-200Hz)');
end

if isfield(eegpower,'fastrip')
  ax(end+1) = nexttile;
  plot(tt(tmask),sunlab.eeg.powerDb(eegpower.bands.fastrip(1,tmask)),':','Color',[.7 .7 .7]);
  hold on;
  plot(tt(tmask),sunlab.eeg.powerDb(eegpower.fastrip.allseg(1,tmask)+eps),'Color',[1 0.6 0.6],'LineWidth',3);
  if isfield(eegpower.fastrip,'isolate')
    plot(tt(tmask),sunlab.eeg.powerDb(eegpower.fastrip.isolate(1,tmask)+eps),'r');
    legend('Fast Ripple band power','Fast Ripple segments only','Non-overlap Fast Ripples only', ...
      'Location','EastOutside');
  else
    legend('Fast Ripple band power','Fast Ripple segments only', ...
      'Location','EastOutside');
  end
  yl = ylim;
  ylim([y0(1) yl(2)]);
  xlabel('Time (s)');
  ylabel('dB');
  title('Fast Ripple band (250-500Hz)');
end

linkaxes(ax,'x');
xlim(ax(1), timerange__sec);

title(tiles, figtitle);
pos = get(fig,'Position');
pos(2)   = pos(2) - pos(4);
pos(3:4) = 2*pos(3:4);
set(fig,'Position',pos);
