function fig = plot_hfo_summary2(szlist, szdatafolder, cfg)
%% plot_hfo_summary
% Plot summary Power and HFO histogram across seizures. 
%
% Supplying full seizure data table:
%   fig = plot_hfo_summary(sztable)
%
% Retrieve seizure data files from data folder:
%   fig = plot_hfo_summary(szlist, szdatafolder)

SCORE_TAG = "SC";
RMSTIM    = true;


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


%% Calculate HFO by sections
%  1. 20s pre-onset (pre-ictal)
%  2. Onset to Paroxysmal
%  3. Paroxysmal to end
%  4. Post-end

ripple  = table();
frip    = table();
type    = cell(nSeizures,1);

Tpre    = 5;
Tpost   = 5;

warning off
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
    type{ss} = T.SeizureType;
  else
    T = string(szdat.szviewerapp.ScoreBoard.Tag) == SCORE_TAG;
    T = szdat.szviewerapp.ScoreBoard(T,:);
    type{ss} = T.SeizureType{1};
  end
    
  Tparox = T.ParoxysmalStart__sec - T.OnsetPatternStart__sec;
  Tend   = T.EndTime__sec         - T.OnsetPatternStart__sec;
  
  if RMSTIM
    hfolist = szdat.HFOlist_rmstim.ripple{1}.start__sec;
  else
    hfolist = szdat.HFOlist.ripple{1}.start__sec;
  end
  ripple.preon(ss) = sum(hfolist <  0      & hfolist >= -Tpre)      / Tpre;
  ripple.onset(ss) = sum(hfolist >= 0      & hfolist <  Tparox)     / Tparox;
  ripple.ictal(ss) = sum(hfolist >  Tparox & hfolist <  Tend)       / (Tend-Tparox);
  ripple.post(ss)  = sum(hfolist >= Tend   & hfolist <  Tend+Tpost) / Tpost;
  
  if RMSTIM
    hfolist = szdat.HFOlist_rmstim.frip{1}.start__sec;
  else
    hfolist = szdat.HFOlist.frip{1}.start__sec;
  end
  frip.preon(ss)   = sum(hfolist <  0      & hfolist >= -Tpre)      / Tpre;
  frip.onset(ss)   = sum(hfolist >= 0      & hfolist <  Tparox)     / Tparox;
  frip.ictal(ss)   = sum(hfolist >  Tparox & hfolist <  Tend)       / (Tend-Tparox);
  frip.post(ss)    = sum(hfolist >= Tend   & hfolist <  Tend+Tpost) / Tpost;
  
end
warning on

hforatio = ripple{:,:} ./ frip{:,:};
hforatio(frip{:,:} == 0) = 0;
hforatio = hforatio + 0.01;
hforatio = array2table(log10(hforatio), 'VariableNames', ripple.Properties.VariableNames);

%%
type = string(type);
% type(type == "HYP-d") = "HYP";
% type(type == "FSO")   = "LVF";
[grps, ~, gid] = unique(type);
n = arrayfun(@(g) sum(gid==g), 1:numel(grps));
glabels = cellfun(@(g,n) sprintf('%s (n=%d)',g,n), grps, num2cell(n(:)), 'UniformOutput', false);

cmap    = lines(7);
gcolors = cmap(gid,:);

boxstyle   = {'BoxWidth', 0.6, 'MarkerStyle', 'none'};
swarmstyle = {'filled', 'XJitterWidth', 0.3};

%% Plots
figure
tiledlayout(4,4,'TileSpacing','compact');

% Scatter plots
nexttile
axis square;
grid on
lh = [];
hold on
for ii = 1:numel(grps)
  lh(ii) = plot(nan,nan,'.','MarkerSize',30);
end
p = scatter(frip.preon, ripple.preon, 30, gcolors, 'filled');
p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist);
p.DataTipTemplate.Interpreter = 'none';
hold off
ylabel('ripples (evts/s)');
xlabel('fast ripples (evts/s)');
title('Pre-onset (20s)')
legend(lh, glabels, 'Location', 'WestOutside')

nexttile
p = scatter(frip.onset, ripple.onset, 30, gcolors, 'filled');
p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist);
p.DataTipTemplate.Interpreter = 'none';
axis square;
grid on
% colormap(lines);
title('Onset Phase')

nexttile
p = scatter(frip.ictal, ripple.ictal, 30, gcolors, 'filled');
p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist);
p.DataTipTemplate.Interpreter = 'none';
axis square;
grid on
% colormap(lines);
title('Ictal Phase')

nexttile
p = scatter(frip.post, ripple.post, 30, gcolors, 'filled');
p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist);
p.DataTipTemplate.Interpreter = 'none';
axis square;
grid on
% colormap(lines);
title('Post-seizure (20s)')


% Box/Swarm plots: Ripple count
nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), ripple.preon(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), ripple.preon(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',[],'XTickLabelRotation', 45, 'YGrid', 'on');
ylabel('Ripples (evts/s)');
kwp = kruskalwallis(ripple.preon, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), ripple.onset(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), ripple.onset(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',[],'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(ripple.onset, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), ripple.ictal(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), ripple.ictal(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',[],'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(ripple.ictal, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), ripple.post(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), ripple.post(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',[],'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(ripple.post, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));


% Box/Swarm plots: Fast ripple count
nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), frip.preon(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), frip.preon(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',[],'XTickLabelRotation', 45, 'YGrid', 'on');
ylabel('Fast ripples (evts/s)');
kwp = kruskalwallis(frip.preon, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), frip.onset(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), frip.onset(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',[],'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(frip.onset, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), frip.ictal(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), frip.ictal(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',[],'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(frip.ictal, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), frip.post(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), frip.post(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',[],'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(frip.post, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));


% Box/Swarm plots: Ripple/FastRipples
nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), hforatio.preon(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), hforatio.preon(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',grps,'XTickLabelRotation', 45, 'YGrid', 'on');
ylabel('log HFO ratio (ripple / fast ripple)');
kwp = kruskalwallis(hforatio.preon, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), hforatio.onset(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), hforatio.onset(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',grps,'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(hforatio.onset, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), hforatio.ictal(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), hforatio.ictal(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',grps,'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(hforatio.ictal, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));

nexttile
hold on
for gg = 1:numel(grps)
  idx = gid == gg;
  boxchart(gid(idx), hforatio.post(idx), boxstyle{:});
end
for gg = 1:numel(grps)
  idx = gid == gg;
  p = swarmchart(gid(idx), hforatio.post(idx), 20, cmap(gg,:), swarmstyle{:});
  p.DataTipTemplate.DataTipRows(3) = dataTipTextRow('ID',szlist(idx));
  p.DataTipTemplate.Interpreter = 'none';
end
hold off
xlim([0 numel(grps)+1]);
set(gca,'XTick',1:numel(grps),'XTickLabel',grps,'XTickLabelRotation', 45, 'YGrid', 'on');
kwp = kruskalwallis(hforatio.post, gid, 'off');
title(sprintf('p_{kw} = %.4f', kwp));


%% Bar plot summary

figure
tiles = tiledlayout(numel(grps),3);

% Ripples
G = ripple;
G.type = type;
Gsum   = groupsummary(G,'type',{'mean','std'});
ax = [];
for gg = 1:numel(grps)
  ax(gg) = nexttile(1+3*(gg-1));
  bar(1:4,Gsum{gg,3:2:end},'FaceColor',cmap(gg,:));
  hold on
  errorbar(1:4,Gsum{gg,3:2:end},Gsum{gg,4:2:end}./sqrt(Gsum{gg,2}),'k.');
  set(gca,'YGrid','on','YMinorGrid','on','XTickLabel',[]);
  ylabel('Ripples (evt/s)');
  title(glabels{gg});
end
linkaxes(ax);
set(ax(gg),'XTick', 1:4, 'XTickLabel', {'PreOn','Onset','Ictal','PostSz'}, 'XTickLabelRotation', 45);

% Fast ripples
G = frip;
G.type = type;
Gsum   = groupsummary(G,'type',{'mean','std'});
ax = [];
for gg = 1:numel(grps)
  ax(gg) = nexttile(2+3*(gg-1));
  bar(1:4,Gsum{gg,3:2:end},'FaceColor',cmap(gg,:));
  hold on
  errorbar(1:4,Gsum{gg,3:2:end},Gsum{gg,4:2:end}./sqrt(Gsum{gg,2}),'k.');
  set(gca,'YGrid','on','YMinorGrid','on','XTickLabel',[]);
  ylabel('Fast Ripples (evt/s)');
end
linkaxes(ax);
set(ax(gg),'XTick', 1:4, 'XTickLabel', {'PreOn','Onset','Ictal','PostSz'}, 'XTickLabelRotation', 45);

% HFO ratio
G = hforatio;
G.type = type;
Gsum   = groupsummary(G,'type',{'mean','std'});
ax = [];
for gg = 1:numel(grps)
  ax(gg) = nexttile(3+3*(gg-1));
  bar(1:4,Gsum{gg,3:2:end},'FaceColor',cmap(gg,:));
  hold on
  errorbar(1:4,Gsum{gg,3:2:end},Gsum{gg,4:2:end}./sqrt(Gsum{gg,2}),'k.');
  set(gca,'YGrid','on','YMinorGrid','on','XTickLabel',[]);
  ylabel('log (Ripples/Fast Ripple)');
end
linkaxes(ax);
set(ax(gg),'XTick', 1:4, 'XTickLabel', {'PreOn','Onset','Ictal','PostSz'}, 'XTickLabelRotation', 45);


%% Clustering analysis
XLABELS = {'Ripple.PreOn','Ripple.Onset','Ripple.Ictal','Ripple.PostSz',...
           'Frip.PreOn',  'Frip.Onset',  'Frip.Ictal',  'Frip.PostSz',...
           'hfoR.PreOn',  'hfoR.Onset',  'hfoR.Ictal',  'hfoR.PostSz'};

clust.dat = [ripple{:,:}, frip{:,:}, hforatio{:,:}];
clust.dat = clust.dat ./ nanstd(clust.dat,[],1);
[clust.COEFF, clust.SCORE, clust.LATENT] = pca(clust.dat);
clust.power = 100*clust.LATENT / sum(clust.LATENT);

cl.ripp = cmap(3,:);
cl.frip = cmap(6,:);
cl.hfor = cmap(5,:);

figure
tiles = tiledlayout(3,5);

% Coefficients
for pp = 1:3
  nexttile(1+(pp-1)*5,[1 2]);
  hold on
  bar(1:4, clust.COEFF(1:4,pp),  'FaceColor', cl.ripp);
  bar(5:8, clust.COEFF(5:8,pp),  'FaceColor', cl.frip);
  bar(9:12,clust.COEFF(9:12,pp), 'FaceColor', cl.hfor);
  hold off
  set(gca,'XTick',1:12,'XTickLabel',XLABELS,'XTickLabelRotation',45);
  title(sprintf('PC%d (%.1f%% power)', pp, clust.power(pp)));  
end

% Scatter
nexttile(3);
scatter(clust.SCORE(:,1),clust.SCORE(:,2),30,gcolors,'filled');
axis square
xlabel('PC1');
ylabel('PC2');
nexttile(4);
scatter(clust.SCORE(:,1),clust.SCORE(:,3),30,gcolors,'filled');
axis square
xlabel('PC1');
ylabel('PC3');
nexttile(5);
scatter(clust.SCORE(:,2),clust.SCORE(:,3),30,gcolors,'filled');
axis square
xlabel('PC2');
ylabel('PC3');

% 3D Scatter
nexttile(8,[2 3]);
p = scatter3(clust.SCORE(:,1),clust.SCORE(:,2),clust.SCORE(:,3),30,gcolors,'filled');
p.DataTipTemplate.DataTipRows(4) = dataTipTextRow('ID',szlist);
p.DataTipTemplate.Interpreter = 'none';
hold on
for ii = 1:numel(grps)
  lh(ii) = plot(nan,nan,'.','MarkerSize',30,'Color',cmap(ii,:));
end
hold off
xlabel('PC1');
ylabel('PC2');
zlabel('PC3');
legend(lh, glabels, 'Location', 'NorthOutside', 'Orientation', 'Horizontal');


%%
figure
tiles = tiledlayout(8,8,'TileSpacing','compact');
for ii = 1:8
  for jj = 1:8
    nexttile
    if ii ~= jj
      scatter(clust.SCORE(:,ii),clust.SCORE(:,jj),10,gcolors,'filled');
    end
    set(gca,'XTickLabel',[],'YTickLabel',[]);
  end
end