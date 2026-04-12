function f = plot_pulso_pca(PCA, cfg)

% Optional cfg fields
%   cfg.figtitle
%   cfg.PCs
%   cfg.clim

if ~exist('cfg','var')
  cfg = struct();
end
if ~isfield(cfg,'figtitle')
  cfg.figtitle = '';
end
if ~isfield(cfg,'PCs')
  cfg.PCs = 1:min(5,numel(PCA.PCA.latent));
end
if ~isfield(cfg,'clim')
  cfg.clim = [-5 5];
end

switch PCA.mode
  case "pulsogram"
    figtitle2 = '(y-axis: ms, c-axis: uV/rms)';
  case "power_pulsogram"
    figtitle2 = '(y-axis: ms, c-axis: dB/rms)';
  case "spectrogram"
    figtitle2 = '(y-axis: Hz, c-axis: dB/rms)';
  otherwise
    figtitle2 = '';
end


%% Plot Pulsogram
f = figure;
nplots = 3 + min(numel(cfg.PCs),3);
T = tiledlayout(nplots,1,'TileSpacing','compact');
figtitle  = sprintf('%s: PCA %s', cfg.figtitle, PCA.mode);
title(T,{figtitle,figtitle2}, 'interpreter', 'none');

% clim = [-5 5];
% clim = [-1 1] * 0.7;
% clim = [-1 1]*1e-4;

% Smoothed pulsogram
nexttile
imagesc(PCA.base.xx,PCA.base.yy, PCA.base.data, cfg.clim)
axis xy
ylabel('Full');
set(gca,'XTickLabel',{});
colorbar;

% Selected Selected PCs
recon = plotPCs(cfg.PCs);

% Residuals
nexttile
resid = PCA.base.data - recon;
imagesc(PCA.base.xx,PCA.base.yy, resid, cfg.clim)
axis xy
ylabel('Residuals');
set(gca,'XTickLabel',{});

% Selected PC1
if numel(cfg.PCs) > 1
  plotPCs(cfg.PCs(1));
end

if numel(cfg.PCs) > 2
  plotPCs(cfg.PCs(2));
end

if numel(cfg.PCs) > 3
  plotPCs(cfg.PCs(3:end));
end

% Label the last created axes
xlabel(gca, 'Time (s)');
set(gca,'XTickLabelMode','auto');


% Colormap
if contains(PCA.mode,"pulsogram")
  colormap(inferno);
elseif contains(PCA.mode,"spectrogram")
  colormap(hot);
end
  

linkaxes(T.Children);
xlim([PCA.cfg.burst.onset__sec(1)-120, PCA.cfg.burst.offset__sec(end)+120]);

  function recon = plotPCs(pcs)
    nexttile
    recon = PCA.PCA.coeff(:,pcs) * PCA.PCA.score(:,pcs)';
    imagesc(PCA.PCA.xx,PCA.PCA.yy, recon, cfg.clim)
    axis xy
    set(gca,'XTickLabel',{});
    
    if numel(pcs) > 1
      ylabel({'PCs ',mat2str(pcs)});
    else
      ylabel(['PC',num2str(pcs)]);
    end
  end

end