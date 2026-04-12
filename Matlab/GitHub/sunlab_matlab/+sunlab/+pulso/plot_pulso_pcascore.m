function f = plot_pulso_pcascore(PCA, cfg)


% Optional cfg fields
%   cfg.figtitle
%   cfg.PCs

if ~exist('cfg','var')
  cfg = struct();
end
if ~isfield(cfg,'figtitle')
  cfg.figtitle = '';
end
if ~isfield(cfg,'PCs')
  cfg.PCs = 1:min(7,numel(PCA.PCA.latent));
end


seizure_ep   = find(PCA.cfg.burst.seizure);
non_seizures = find(~PCA.cfg.burst.seizure);
seizure_ep   = seizure_ep(:)';
non_seizures = non_seizures(:)';


%%

f = figure;
T = tiledlayout(2,numel(cfg.PCs),'TileSpacing','compact');
figtitle  = sprintf('%s: PCA %s', cfg.figtitle, PCA.mode);
figtitle2 = sprintf('(seizure epocs: %s)', mat2str(seizure_ep));
title(T,{figtitle,figtitle2}, 'interpreter', 'none');

nPCs = numel(cfg.PCs);

% No Seizure
corder = gray(round(2.2*nPCs));
corder = corder(nPCs-1 + (1:nPCs), :);
for pp = cfg.PCs(:)'
  nexttile
  hold on
  for ii = non_seizures
    bmask = PCA.PCA.xx >= PCA.cfg.burst.onset__sec(ii)  - 10 & ...
            PCA.PCA.xx <= PCA.cfg.burst.offset__sec(ii) + 20;    
    plot(PCA.PCA.xx(bmask) - PCA.cfg.burst.onset__sec(ii), PCA.PCA.score(bmask,pp))
  end
  title(['Nz-PC',num2str(pp)]);
  if pp ~= 1
    set(gca,'XTickLabel',{},'YTickLabel',{})
  else
    set(gca,'XTickLabel',{})
  end
  colororder(gca,corder);
end

% Has Seizure
corder = hot(round(1.9*nPCs));
corder = corder(round(nPCs/3)-1 + (1:nPCs), :);
for pp = cfg.PCs(:)'
  nexttile
  hold on
  for ii = seizure_ep
    bmask = PCA.PCA.xx >= PCA.cfg.burst.onset__sec(ii)  - 10 & ...
            PCA.PCA.xx <= PCA.cfg.burst.offset__sec(ii) + 20;    
    plot(PCA.PCA.xx(bmask) - PCA.cfg.burst.onset__sec(ii), PCA.PCA.score(bmask,pp))
  end
  title(['Sz-PC',num2str(pp)]);
  if pp ~= 1
    set(gca,'XTickLabel',{},'YTickLabel',{})
  else
    xlabel(gca,'Time (s)');
    ylabel(gca,'PCA score');
  end
  colororder(gca,corder);
  ax = gca;
  ax.Children = flipud(ax.Children);
end
linkaxes(T.Children);


end