function fig = plot_seizures(szlist, szdatafolder, cfg)
%% plot_seizures
% Plot EEG and spectrogram of all seizures. 
%
% Supplying full seizure data table:
%   fig = plot_seizures(sztable)
%
% Retrieve seizure data files from data folder:
%   fig = plot_seizures(szlist, szdatafolder)


%% Process input arguments
tablemode = istable(szlist);
if tablemode
  nSeizures = height(szlist);
  if nargin > 1
    cfg = szdatafolder;
  end
else
  nSeizures = numel(szlist);
end

% set up config
if exist('cfg','var')
  
end


%% Plot
fig   = figure;
tiles = tiledlayout(fig, nSeizures, 5, 'Padding', 'none', 'TileSpacing', 'none');

cmap.lines = lines(7);
cmap.eeg   = cmap.lines(1,:);
      
XLIM  = [-0.5 1.5];

for ss = 1:nSeizures
  
  % load data
  if tablemode
    szdat  = tabel2struct(szlist(ss,:));
  else
    szfile = fullfile(szdatafolder, szlist{ss});
    szdat  = load(szfile);
  end
  
  % EEG
  ax1   = nexttile(tiles);
  tt    = szdat.EEG_timestamp - szdat.OnsetPatternStart__sec;
  dur   = szdat.ParoxysmalStart__sec - szdat.OnsetPatternStart__sec;
  tlim  = [XLIM(1)*dur, XLIM(2)*dur];
  tmask = tt > tlim(1) & tt < tlim(2);
  yl    = sunlab.utils.estlims(1e6*szdat.EEG.EEG_filt(tmask));
  ymax  = max(abs(yl));
  plot(ax1, tt(tmask), 1e6*szdat.EEG.EEG_filt(tmask),'Color',cmap.eeg);
  hold(ax1,'on');
  plot(ax1,[0 szdat.EndTime__sec-szdat.OnsetPatternStart__sec],[0 0],'g','LineWidth',2);
  plot(ax1,szdat.ParoxysmalStart__sec-szdat.OnsetPatternStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
  plot(ax1,szdat.BehaviorStart__sec-szdat.OnsetPatternStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
  plot(ax1,[0 0], ymax/20 * [-1 1],'g','LineWidth',2);
  plot(ax1,(szdat.EndTime__sec-szdat.OnsetPatternStart__sec) * [1 1], ymax * [-1 1],'g','LineWidth',2);
  hold(ax1,'off');
  ylim(ax1, 3*yl);
  xlim(ax1, tlim);
  ylabel(ax1, szdat.SeizureID, ...
    'FontWeight', 'bold', 'Rotation', 0, 'HorizontalAlignment', 'right', 'Interpreter', 'none')
  set(ax1,'XTickLabel',{},'XAxisLocation','origin','Clipping','off','Box','off');

  ax1   = nexttile(tiles,[1 2]);
  tt    = szdat.EEG_timestamp - szdat.OnsetPatternStart__sec;
  dur   = szdat.EndTime__sec  - szdat.OnsetPatternStart__sec;
  tlim  = [XLIM(1)*dur, XLIM(2)*dur];
  tmask = tt > tlim(1) & tt < tlim(2);
  yl    = sunlab.utils.estlims(1e6*szdat.EEG.EEG_filt(tmask));
  ymax  = max(abs(yl));
  t1    = tt(1);
  plot(ax1, tt(tmask), 1e6*szdat.EEG.EEG_filt(tmask),'Color',cmap.eeg);
  hold(ax1,'on');
  plot(ax1,[0 szdat.EndTime__sec-szdat.OnsetPatternStart__sec],[0 0],'g','LineWidth',2);
  plot(ax1,szdat.ParoxysmalStart__sec-szdat.OnsetPatternStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
  plot(ax1,szdat.BehaviorStart__sec-szdat.OnsetPatternStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
  plot(ax1,[0 0], ymax/20 * [-1 1],'g','LineWidth',2);
  plot(ax1,(szdat.EndTime__sec-szdat.OnsetPatternStart__sec) * [1 1], ymax/20 * [-1 1],'g','LineWidth',2);
  hold(ax1,'off');
  ylim(ax1, 3*yl);
  xlim(ax1, tlim);
  set(ax1,'XTickLabel',{},'XAxisLocation','origin','Clipping','off','Box','off');
  
  % Spectrogram
  spWin   = round(szdat.EEGfs__hz/3);
  spFFT   = 2^ceil(log2(spWin));
  spWinOv = round(spWin * 7/8);
  ax2 = nexttile(tiles, [1 2]);
  [~,F,T,P] = spectrogram(double(szdat.EEG.EEG_filt),spWin,spWinOv,spFFT,szdat.EEGfs__hz,'yaxis'); 
  T = T + t1;
  Tmask = T > tlim(1) & T < tlim(2);
  imagesc(ax2, T(Tmask), F, 10*log10(P(:,Tmask)+eps)) % add eps like pspectrogram does
  hold(ax2,'on');
  plot(ax2,[0 szdat.EndTime__sec-szdat.OnsetPatternStart__sec],[0 0],'g','LineWidth',2);
  plot(ax2,szdat.ParoxysmalStart__sec-szdat.OnsetPatternStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
  plot(ax2,szdat.BehaviorStart__sec-szdat.OnsetPatternStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
  plot(ax2,[0 0], 1e6*max(abs(szdat.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);
  plot(ax2,(szdat.EndTime__sec-szdat.OnsetPatternStart__sec) * [1 1], 1e6*max(abs(szdat.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);
  hold(ax2,'off');
  colormap(ax2, hot)
  axis(ax2,'xy');
  ylim(ax2,[0 500]);
  xlim(ax2, tlim);
  set(ax2,'XTickLabel',{});
%     ylabel(ax2,'Spectrogram Frequency (Hz)')

end

end