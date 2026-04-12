function f = plot_pulso_pcacomplexity(PCA, cfg)

% Optional cfg fields
%   cfg.figtitle

if ~exist('cfg','var')
  cfg = struct();
end
if ~isfield(cfg,'figtitle')
  cfg.figtitle = '';
end

seizure_ep = find(PCA.cfg.burst.seizure);
seizure_ep = seizure_ep(:)';


%% Complexity plot

f = figure;
T = tiledlayout(3,2,'TileIndexing','columnmajor');
figtitle  = sprintf('%s: PCA %s', cfg.figtitle, PCA.mode);
figtitle2 = sprintf('(seizure epocs: %s)', mat2str(seizure_ep));
title(T,{figtitle,figtitle2}, 'interpreter', 'none');


% Segmentation
nexttile
bh = bar(cellfun(@numel,PCA.plx.seg.idx_segs)-1);
bh.FaceColor = 'flat';
bh.CData(:)  = 0.7;
bh.CData(PCA.cfg.burst.seizure,:) = repmat([1 0 0], sum(PCA.cfg.burst.seizure), 1);
if PCA.cfg.burst.seizure(1)
  bh.CData(1,:) = [0 0 1];
end
ylabel('# segments');
xlabel('Ep#')
title('Response Segments');
cdata = bh.CData;

% Simplified trajectory
nexttile
bh = bar(PCA.plx.vtx.counts);
bh.FaceColor = 'flat';
bh.CData     = cdata;
ylabel('# vertices');
xlabel('Ep#')
title('Simplified Trajectory');

% Combined Trajectory
nexttile
bh = bar(PCA.plx.vtx.counts + cellfun(@numel,PCA.plx.seg.idx_segs)-1);
bh.FaceColor = 'flat';
bh.CData     = cdata;
ylabel('#');
xlabel('Ep#')
title('Response Segments + Verticies');

% #PCs to 90% power
nexttile
npc = arrayfun(@(x) sum(cumsum(x.latent) / sum(x.latent) < 0.90), PCA.epPCA) + 1;
bh = bar(npc+1);
bh.FaceColor = 'flat';
bh.CData     = cdata;
ylabel('#PCs');
xlabel('Ep#')
title('#PCs for 90% variance');

% PC1 power
nexttile
pc1_power = arrayfun(@(x) x.latent(1) / sum(x.latent), PCA.epPCA);
bh = bar(100*pc1_power);
bh.FaceColor = 'flat';
bh.CData     = cdata;
ylabel('% total variance');
xlabel('Ep#')
title('PC1 Power');




end