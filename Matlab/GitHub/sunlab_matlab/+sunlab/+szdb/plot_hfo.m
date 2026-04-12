function fig = plot_hfo(szlist, szdatafolder, cfg)
%% plot_hfo
% Plot Power and HFO histogram across all seizures. 
%
% Supplying full seizure data table:
%   fig = plot_hfo(sztable)
%
% Retrieve seizure data files from data folder:
%   fig = plot_hfo(szlist, szdatafolder)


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
tiles = tiledlayout(fig, nSeizures, 3, 'Padding', 'none', 'TileSpacing', 'none');

cmap.lines = lines(7);
cmap.beta  = cmap.lines(2,:);
cmap.theta = cmap.lines(4,:);
cmap.ripp  = cmap.lines(3,:);
cmap.frip  = cmap.lines(6,:);
      
XLIM = [-0.5 1.5];

for ss = 1:nSeizures
  
  % load data
  if tablemode
    szdat  = tabel2struct(szlist(ss,:));
  else
    szfile = fullfile(szdatafolder, szlist{ss});
    szdat  = load(szfile);
  end
  
  tt    = szdat.EEG_timestamp - szdat.OnsetPatternStart__sec;
  dur   = szdat.EndTime__sec  - szdat.OnsetPatternStart__sec;
  tlim  = [XLIM(1)*dur, XLIM(2)*dur];
  tmask = tt > tlim(1) & tt < tlim(2);
  
  % Theta and Beta power
  ax3 = nexttile(tiles);
  pw.theta = powerprep(tt,szdat.EEG.Power_thetaband);
  pw.beta  = powerprep(tt,szdat.EEG.Power_betaband);
  plot(ax3,[0 szdat.EndTime__sec-szdat.OnsetPatternStart__sec],[0 0],'g','LineWidth',3);
  hold(ax3,'on');
  plot(ax3,tt(tmask), pw.beta(tmask), 'Color',cmap.beta);
  plot(ax3,tt(tmask), pw.theta(tmask),'Color',cmap.theta);
  plot(ax3,szdat.ParoxysmalStart__sec-szdat.OnsetPatternStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
  plot(ax3,szdat.BehaviorStart__sec-szdat.OnsetPatternStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
  plot(ax3,[0 0], max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
  plot(ax3,(szdat.EndTime__sec-szdat.OnsetPatternStart__sec) * [1 1], max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
  hold(ax3,'off');
  xlim(ax3,tlim);
  ylim(ax3,[-10 20]);
  set(ax3,'XTickLabel',{},'XAxisLocation','origin','Clipping','off','Box','off');
  ylabel(ax3, szdat.SeizureID, ...
    'FontWeight', 'bold', 'Rotation', 0, 'HorizontalAlignment', 'right', 'Interpreter', 'none')
%   ylabel(ax3,'Power (dB)');

  % Ripple and Fast Ripple power
  ax3 = nexttile(tiles);
  pw.ripp  = powerprep(tt,szdat.EEG.Power_rippleband);
  pw.frip  = powerprep(tt,szdat.EEG.Power_fripband);
  plot(ax3,[0 szdat.EndTime__sec-szdat.OnsetPatternStart__sec],[0 0],'g','LineWidth',3);
  hold(ax3,'on');
  plot(ax3,tt(tmask), pw.frip(tmask), 'Color',cmap.frip);
  plot(ax3,tt(tmask), pw.ripp(tmask), 'Color',cmap.ripp);
  plot(ax3,szdat.ParoxysmalStart__sec-szdat.OnsetPatternStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
  plot(ax3,szdat.BehaviorStart__sec-szdat.OnsetPatternStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
  plot(ax3,[0 0], max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
  plot(ax3,(szdat.EndTime__sec-szdat.OnsetPatternStart__sec) * [1 1], max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
  hold(ax3,'off');
  xlim(ax3,tlim);
  ylim(ax3,[-10 20]);
  set(ax3,'XTickLabel',{},'XAxisLocation','origin','Clipping','off','Box','off');
%   ylabel(ax3,'Power (dB)');
  
  ax4 = nexttile(tiles);
  histT = szdat.HFOhist_timestamp - szdat.OnsetPatternStart__sec;
  binsz = szdat.HistBinsize__sec;
  bar(ax4,histT,szdat.HFOhist.ripple_all/binsz,1.5,'FaceColor',cmap.ripp,'EdgeColor',cmap.ripp,'LineWidth',1);
  hold(ax4,'on');
  bar(ax4,histT,-szdat.HFOhist.frip_all/binsz,1.5,'FaceColor',cmap.frip,'EdgeColor',cmap.frip,'LineWidth',1);
  plot(ax4,[0 szdat.EndTime__sec-szdat.OnsetPatternStart__sec],[0 0],'g','LineWidth',2);
  plot(ax4,szdat.ParoxysmalStart__sec-szdat.OnsetPatternStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
  plot(ax4,szdat.BehaviorStart__sec-szdat.OnsetPatternStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
  plot(ax4,[0 0], [-5 5],'g','LineWidth',2);
  plot(ax4,(szdat.EndTime__sec-szdat.OnsetPatternStart__sec) * [1 1], [-5 5],'g','LineWidth',2);      
  hold(ax4,'off');
  xlim(ax4,tlim);
  set(ax4,'XTickLabel',{},'Box','off');
%   xtickformat(ax4,'%g');
%   xlabel(ax4,'time (s)');
%   ylabel(ax4,'HFO Rate (evts/s)');   
  
end

  function dbP = powerprep(T,P)
    import sunlab.eeg.powerDb;
    
    t0  = T < 0 & T > -10;
    dbP = powerDb(P);
    p0  = mean(dbP(t0));
    dbP = dbP - p0;
    
  end

end