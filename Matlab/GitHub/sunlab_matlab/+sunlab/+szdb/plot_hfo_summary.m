function fig = plot_hfo_summary(szlist, szdatafolder, cfg)
%% plot_hfo_summary
% Plot summary Power and HFO histogram across seizures. 
%
% Supplying full seizure data table:
%   fig = plot_hfo_summary(sztable)
%
% Retrieve seizure data files from data folder:
%   fig = plot_hfo_summary(szlist, szdatafolder)

SCORE_TAG    = "_DBTABLE";
SEIZURE_TYPE = "LVF";
RMSTIM       = false;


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


%% Calculate summary

XLIM.onz = [-1.0 2.0];
XLIM.px  = [-0.7 1.2];
XLIM.sz  = [-0.5 1.5];

sz.xx        = 100*(XLIM.sz(1):0.01:XLIM.sz(2));
sz.pw.theta  = zeros(size(sz.xx));
sz.pw.beta   = zeros(size(sz.xx));
sz.pw.ripp   = zeros(size(sz.xx));
sz.pw.frip   = zeros(size(sz.xx));
sz.pw.theta2 = zeros(size(sz.xx));
sz.pw.beta2  = zeros(size(sz.xx));
sz.pw.ripp2  = zeros(size(sz.xx));
sz.pw.frip2  = zeros(size(sz.xx));
sz.hfo.ripp  = zeros(1,numel(sz.xx)-1);
sz.hfo.frip  = zeros(1,numel(sz.xx)-1);
sz.hfo.ripp2 = zeros(1,numel(sz.xx)-1);
sz.hfo.frip2 = zeros(1,numel(sz.xx)-1);

onz.xx        = 100*(XLIM.onz(1):0.05:XLIM.onz(2));
onz.pw.theta  = zeros(size(onz.xx));
onz.pw.beta   = zeros(size(onz.xx));
onz.pw.ripp   = zeros(size(onz.xx));
onz.pw.frip   = zeros(size(onz.xx));
onz.pw.theta2 = zeros(size(onz.xx));
onz.pw.beta2  = zeros(size(onz.xx));
onz.pw.ripp2  = zeros(size(onz.xx));
onz.pw.frip2  = zeros(size(onz.xx));
onz.hfo.ripp  = zeros(1,numel(onz.xx)-1);
onz.hfo.frip  = zeros(1,numel(onz.xx)-1);
onz.hfo.ripp2 = zeros(1,numel(onz.xx)-1);
onz.hfo.frip2 = zeros(1,numel(onz.xx)-1);

px.xx        = 100*(XLIM.px(1):0.01:XLIM.px(2));
px.pw.theta  = zeros(size(px.xx));
px.pw.beta   = zeros(size(px.xx));
px.pw.ripp   = zeros(size(px.xx));
px.pw.frip   = zeros(size(px.xx));
px.pw.theta2 = zeros(size(px.xx));
px.pw.beta2  = zeros(size(px.xx));
px.pw.ripp2  = zeros(size(px.xx));
px.pw.frip2  = zeros(size(px.xx));
px.hfo.ripp  = zeros(1,numel(px.xx)-1);
px.hfo.frip  = zeros(1,numel(px.xx)-1);
px.hfo.ripp2 = zeros(1,numel(px.xx)-1);
px.hfo.frip2 = zeros(1,numel(px.xx)-1);

sztype    = cell(nSeizures,1);
szlabel   = cell(nSeizures,1);

for ss = 1:nSeizures
  
  % load data
  if tablemode
    szdat  = tabel2struct(szlist(ss,:));
  else
    szfile = fullfile(szdatafolder, szlist{ss});
    szdat  = load(szfile);
  end
  
  if SCORE_TAG == "_DBTABLE"
    T = szdat;
    type_ = T.SeizureType;
  else
    T = string(szdat.szviewerapp.ScoreBoard.Tag) == SCORE_TAG;
    T = szdat.szviewerapp.ScoreBoard(T,:);
    type_ = T.SeizureType{1};
  end
  
  if ~isempty(SEIZURE_TYPE) && string(type_) ~= SEIZURE_TYPE
    continue;
  end    
  
  sztype{ss}  = type_;
  szlabel{ss} = sprintf('%s: %s', szdat.SeizureID, type_);
  
  % Seizure period
  dur = T.EndTime__sec  - T.OnsetPatternStart__sec;
  sz = procSeizure(sz, szdat, T.OnsetPatternStart__sec, T.OnsetPatternStart__sec, dur);

  % Onset period
  dur = T.ParoxysmalStart__sec - T.OnsetPatternStart__sec;
  dur = max(0.1, dur);
  onz = procSeizure(onz, szdat, T.OnsetPatternStart__sec, T.OnsetPatternStart__sec, dur);

  % Paroxysmal period
  dur = T.EndTime__sec  - T.ParoxysmalStart__sec;
  px  = procSeizure(px, szdat, T.ParoxysmalStart__sec, T.OnsetPatternStart__sec, dur);
  
end

typemask  = ~cellfun(@isempty, sztype);
sztype    = sztype(typemask);
szlabel   = szlabel(typemask);
nSeizures = sum(typemask);

sz  = meanS(sz,  nSeizures);
onz = meanS(onz, nSeizures);
px  = meanS(px,  nSeizures);


%% Plot

import sunlab.utils.boundedline;

fig   = figure;
tiles = tiledlayout(fig, 3, 3);
title(tiles,sprintf('Average Powerline and HFO (n=%d)',nSeizures), ...
  'FontWeight','bold');

cmap.lines = lines(7);
cmap.beta  = cmap.lines(2,:);
cmap.theta = cmap.lines(4,:);
cmap.ripp  = cmap.lines(3,:);
cmap.frip  = cmap.lines(6,:);

% Theta and Beta power
ax3 = nexttile(tiles);
hl = boundedline(onz.xx, onz.pw.beta,  sqrt(onz.pw.beta2), ...
                 onz.xx, onz.pw.theta, sqrt(onz.pw.theta2), ...
                 'cmap', [cmap.beta; cmap.theta], 'alpha', ax3);
hl(1).LineWidth = 2;
hl(2).LineWidth = 2;
xlim(ax3,100*XLIM.onz);
grid(ax3,'on');
ylabel(ax3,'Normalized dB');
title(ax3,'Theta (HYP) / Beta (LVF) Power [sem]')

ax3 = nexttile;
hl = boundedline(px.xx, px.pw.beta,  sqrt(px.pw.beta2), ...
                 px.xx, px.pw.theta, sqrt(px.pw.theta2), ...
                 'cmap', [cmap.beta; cmap.theta], 'alpha', ax3);
hl(1).LineWidth = 2;
hl(2).LineWidth = 2;
xlim(ax3,100*XLIM.px);
grid(ax3,'on');

ax3 = nexttile;
hl = boundedline(sz.xx, sz.pw.beta,  sqrt(sz.pw.beta2), ...
                 sz.xx, sz.pw.theta, sqrt(sz.pw.theta2), ...
                 'cmap', [cmap.beta; cmap.theta], 'alpha', ax3);
hl(1).LineWidth = 2;
hl(2).LineWidth = 2;
xlim(ax3,100*XLIM.sz);
grid(ax3,'on');
legend(hl([2,1]), 'Theta band (HYP) [3-8Hz]','Beta band (LVF) [10-40Hz]', ...
  'Location', 'NorthEastOutside');

% Ripple and Fast Ripple power
ax3 = nexttile(tiles);
hl = boundedline(onz.xx, onz.pw.frip, sqrt(onz.pw.frip2), ...
                 onz.xx, onz.pw.ripp, sqrt(onz.pw.ripp2), ...
                 'cmap', [cmap.frip; cmap.ripp], 'alpha', ax3);
hl(1).LineWidth = 2;
hl(2).LineWidth = 2;
xlim(ax3,100*XLIM.onz);
grid(ax3,'on');
ylabel(ax3,'Normalized dB');
title(ax3,'Ripple / Fast ripple Power [sem]')

ax3 = nexttile;
hl = boundedline(px.xx, px.pw.frip, sqrt(px.pw.frip2), ...
                 px.xx, px.pw.ripp, sqrt(px.pw.ripp2), ...
                 'cmap', [cmap.frip; cmap.ripp], 'alpha', ax3);
hl(1).LineWidth = 2;
hl(2).LineWidth = 2;
xlim(ax3,100*XLIM.px);
grid(ax3,'on');

ax3 = nexttile;
hl = boundedline(sz.xx, sz.pw.frip, sqrt(sz.pw.frip2), ...
                 sz.xx, sz.pw.ripp, sqrt(sz.pw.ripp2), ...
                 'cmap', [cmap.frip; cmap.ripp], 'alpha', ax3);
hl(1).LineWidth = 2;
hl(2).LineWidth = 2;
xlim(ax3,100*XLIM.sz);
grid(ax3,'on');
legend(hl, 'Fast ripple band [250-500Hz]', 'Ripple band [80-200Hz]', ...
  'Location', 'NorthEastOutside');

% Histogram
ax4 = nexttile(tiles);
bar(ax4,onz.xx(2:end)-0.005, onz.hfo.ripp+onz.hfo.ripp2,1.5,'FaceColor',cmap.ripp.^0.5,'LineStyle','none');
hold(ax4,'on');
bar(ax4,onz.xx(2:end)-0.005, onz.hfo.ripp-onz.hfo.ripp2,1.5,'FaceColor','w','FaceAlpha',0.5,'LineStyle','none');
bar(ax4,onz.xx(2:end)-0.005,-onz.hfo.frip-onz.hfo.frip2,1.5,'FaceColor',cmap.frip.^0.5,'LineStyle','none');
bar(ax4,onz.xx(2:end)-0.005,-onz.hfo.frip+onz.hfo.frip2,1.5,'FaceColor','w','FaceAlpha',0.5,'LineStyle','none');
plot(ax4,onz.xx(2:end)-0.005,onz.hfo.ripp,'Color',cmap.ripp,'LineWidth',2);
plot(ax4,onz.xx(2:end)-0.005,-onz.hfo.frip,'Color',cmap.frip,'LineWidth',2');
hold(ax4,'off');
xlim(ax4,100*XLIM.onz);
grid(ax4,'on');
xlabel(ax4,'time (% onset duration)')
ylabel(ax4,'evts/s');
title('HFO histogram [sem]')

ax4 = nexttile;
bar(ax4,px.xx(2:end)-0.005, px.hfo.ripp+px.hfo.ripp2,1.5,'FaceColor',cmap.ripp.^0.5,'LineStyle','none');
hold(ax4,'on');
bar(ax4,px.xx(2:end)-0.005, px.hfo.ripp-px.hfo.ripp2,1.5,'FaceColor','w','FaceAlpha',0.5,'LineStyle','none');
bar(ax4,px.xx(2:end)-0.005,-px.hfo.frip-px.hfo.frip2,1.5,'FaceColor',cmap.frip.^0.5,'LineStyle','none');
bar(ax4,px.xx(2:end)-0.005,-px.hfo.frip+px.hfo.frip2,1.5,'FaceColor','w','FaceAlpha',0.5,'LineStyle','none');
plot(ax4,px.xx(2:end)-0.005,px.hfo.ripp,'Color',cmap.ripp,'LineWidth',2);
plot(ax4,px.xx(2:end)-0.005,-px.hfo.frip,'Color',cmap.frip,'LineWidth',2');
hold(ax4,'off');
xlim(ax4,100*XLIM.px);
grid(ax4,'on');
xlabel(ax4,'time (% paroxysmal duration)')

ax4 = nexttile;
bar(ax4,sz.xx(2:end)-0.005, sz.hfo.ripp+sz.hfo.ripp2,1.5,'FaceColor',cmap.ripp.^0.5,'LineStyle','none');
hold(ax4,'on');
bar(ax4,sz.xx(2:end)-0.005, sz.hfo.ripp-sz.hfo.ripp2,1.5,'FaceColor','w','FaceAlpha',0.5,'LineStyle','none');
bar(ax4,sz.xx(2:end)-0.005,-sz.hfo.frip-sz.hfo.frip2,1.5,'FaceColor',cmap.frip.^0.5,'LineStyle','none');
bar(ax4,sz.xx(2:end)-0.005,-sz.hfo.frip+sz.hfo.frip2,1.5,'FaceColor','w','FaceAlpha',0.5,'LineStyle','none');
plot(ax4,sz.xx(2:end)-0.005,sz.hfo.ripp,'Color',cmap.ripp,'LineWidth',2);
plot(ax4,sz.xx(2:end)-0.005,-sz.hfo.frip,'Color',cmap.frip,'LineWidth',2');

% seizure list
lh = [];
for ss = 1:nSeizures
  lh(ss) = plot(nan,nan,'k.');
end

hold(ax4,'off');
xlim(ax4,100*XLIM.sz);
grid(ax4,'on');
xlabel(ax4,'time (% seizure duration)')
legend(lh, szlabel, 'Location', 'SouthEastOutside', 'interpreter', 'none');

  function dbP = powerprep(T,tpre,P,xx)
    import sunlab.eeg.powerDb;
    
    dbP = powerDb(P);
    p0  = mean(dbP(tpre));
    if isnan(p0), p0 = 0; end
    dbP = dbP - p0;
       
    dbP = interp1(T,dbP,xx);    
  end

  function S = procSeizure(S, szdat, tref, Ton, dur)

    tt = szdat.EEG_timestamp - tref;
    tt = 100 * tt / dur;
    tpre = szdat.EEG_timestamp - Ton;
    tpre = tpre >= -20 & tpre < 0;
    
    if RMSTIM
      EEG     = szdat.EEG_rmstim;
      HFOlist = szdat.HFOlist_rmstim;
    else
      EEG     = szdat.EEG;
      HFOlist = szdat.HFOlist;
    end
    
    % Theta and Beta power
    ptheta = powerprep(tt,tpre,EEG.Power_thetaband, S.xx);
    pbeta  = powerprep(tt,tpre,EEG.Power_betaband,  S.xx);
    pripp  = powerprep(tt,tpre,EEG.Power_rippleband,S.xx);
    pfrip  = powerprep(tt,tpre,EEG.Power_fripband,  S.xx);

    S.pw.theta = S.pw.theta + ptheta;
    S.pw.beta  = S.pw.beta  + pbeta;
    S.pw.ripp  = S.pw.ripp  + pripp;
    S.pw.frip  = S.pw.frip  + pfrip;

    S.pw.theta2 = S.pw.theta2 + ptheta.^2;
    S.pw.beta2  = S.pw.beta2  + pbeta.^2;
    S.pw.ripp2  = S.pw.ripp2  + pripp.^2;
    S.pw.frip2  = S.pw.frip2  + pfrip.^2;

    % Histogram
    hripp = HFOlist.ripple{1}.start__sec + Ton - tref;
    hfrip = HFOlist.frip{1}.start__sec   + Ton - tref;
    hripp = 100 * hripp / dur;
    hfrip = 100 * hfrip / dur;
    hripp = histcounts(hripp,S.xx);
    hfrip = histcounts(hfrip,S.xx);
    hripp = hripp/(dur/100);
    hfrip = hfrip/(dur/100);

    S.hfo.ripp  = S.hfo.ripp  + hripp;
    S.hfo.frip  = S.hfo.frip  + hfrip;
    S.hfo.ripp2 = S.hfo.ripp2 + hripp.^2;
    S.hfo.frip2 = S.hfo.frip  + hfrip.^2;
    
  end

  function S = meanS(S, n)
    S.pw.theta  = S.pw.theta / n;
    S.pw.beta   = S.pw.beta  / n;
    S.pw.ripp   = S.pw.ripp  / n;
    S.pw.frip   = S.pw.frip  / n;

    S.pw.theta2 = (S.pw.theta2 - S.pw.theta.^2) / (n-1) / n;
    S.pw.beta2  = (S.pw.beta2  - S.pw.beta .^2) / (n-1) / n;
    S.pw.ripp2  = (S.pw.ripp2  - S.pw.ripp .^2) / (n-1) / n;
    S.pw.frip2  = (S.pw.frip2  - S.pw.frip .^2) / (n-1) / n;

    S.hfo.ripp  = S.hfo.ripp / n;
    S.hfo.frip  = S.hfo.frip / n;
    S.hfo.ripp2 = (S.hfo.ripp2 - S.hfo.ripp.^2) / (n-1) / n;
    S.hfo.frip2 = (S.hfo.frip2 - S.hfo.frip.^2) / (n-1) / n;
  end


end
