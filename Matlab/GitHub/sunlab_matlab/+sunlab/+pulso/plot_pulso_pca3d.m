function [f,T] = plot_pulso_pca3d(PCA, cfg)

% Optional cfg fields
%   cfg.figtitle
%   cfg.PCs
%   cfg.epochs
%   cfg.plot_segs
%   cfg.plot_vtx

if ~exist('cfg','var')
  cfg = struct();
end
if ~isfield(cfg,'figtitle')
  cfg.figtitle = '';
end
if ~isfield(cfg,'PCs')
  cfg.PCs = 1:min(3,numel(PCA.PCA.latent));
end
if ~isfield(cfg,'epochs')
  cfg.epochs = 1:PCA.nEpoch;
end
if ~isfield(cfg,'plot_segs')
  cfg.plot_segs = false;
end
if ~isfield(cfg,'plot_vtx')
  cfg.plot_vtx = false;
end

seizure_ep = find(PCA.cfg.burst.seizure);
seizure_ep = seizure_ep(:)';


%%
f = figure;

if cfg.PCs < 2
  return;
end

PC1 = cfg.PCs(1);
PC2 = cfg.PCs(2);
if numel(cfg.PCs) > 2
  PC3 = cfg.PCs(3);
else
  PC3 = cfg.PCs(2);
end

T = tiledlayout('flow');
figtitle  = sprintf('%s: PCA %s', cfg.figtitle, PCA.mode);
figtitle2 = sprintf('(seizure epocs: %s)', mat2str(seizure_ep));
title(T,{figtitle,figtitle2}, 'interpreter', 'none');

axlim = zeros(PCA.nEpoch,6);
for ii = 1:numel(cfg.epochs)
  ep = cfg.epochs(ii);
  nexttile
  hold on
  preb  = PCA.PCA.xx >= PCA.cfg.burst.onset__sec(ep)  - 10 & ...
          PCA.PCA.xx <= PCA.cfg.burst.onset__sec(ep);    
  bmask = PCA.PCA.xx >= PCA.cfg.burst.onset__sec(ep)       & ...
          PCA.PCA.xx <= PCA.cfg.burst.offset__sec(ep);    
  postb = PCA.PCA.xx >= PCA.cfg.burst.offset__sec(ep)      & ...
          PCA.PCA.xx <= PCA.cfg.burst.offset__sec(ep) + 20;    
  plot3(PCA.PCA.score(preb, PC1),PCA.PCA.score(preb, PC2),PCA.PCA.score(preb, PC3),'.-','Color',[0.7 0.7 0.7]);
  plot3(PCA.PCA.score(postb,PC1),PCA.PCA.score(postb,PC2),PCA.PCA.score(postb,PC3),'.-','Color',[0.2 0.2 0.2]);
  if PCA.cfg.burst.seizure(ep)
    plot3(PCA.PCA.score(bmask,PC1),PCA.PCA.score(bmask,PC2),PCA.PCA.score(bmask,PC3),'r.-');
    plotSeizureTime(ep);
  else
    plot3(PCA.PCA.score(bmask,PC1),PCA.PCA.score(bmask,PC2),PCA.PCA.score(bmask,PC3),'b.-');
  end
  
  % Plot additional node points
%   plotSegments(ep, '');
%   plotVertices(ep, '');
  
  boffset = find(bmask,1);
  plot3(PCA.PCA.score(boffset,PC1),PCA.PCA.score(boffset,PC2),PCA.PCA.score(boffset,PC3),'kx','LineWidth',2);
  
  title(['Ep',num2str(ep)]);
  set(gca,'XTickLabel',{},'YTickLabel',{},'ZTickLabel',{})
  
  ax = gca;
  axlim(ii,1:2) = ax.XLim;
  axlim(ii,3:4) = ax.YLim;
  axlim(ii,5:6) = ax.ZLim;  
end

xlabel(T.Children(end),['PC',num2str(PC1)]);
ylabel(T.Children(end),['PC',num2str(PC2)]);
zlabel(T.Children(end),['PC',num2str(PC3)]);


%% Extra plots for a single epoch review
if numel(cfg.epochs) == 1

  % Turning points
  if cfg.plot_segs
    nexttile
    hold on
    plotSegments(cfg.epochs, '-');
    plotSeizureTime(cfg.epochs);
    set(gca,'XTickLabel',{},'YTickLabel',{},'ZTickLabel',{})
    title(gca,'Segments');
  end
  
  % Simplified trajectory
  if cfg.plot_vtx 
    nexttile
    hold on
    plotVertices(cfg.epochs, '-');
    set(gca,'XTickLabel',{},'YTickLabel',{},'ZTickLabel',{})
    title(gca,'Simplified Trajectory');  
  end
  
end


%% Set limits and link up all axes
axlim(1,1) = min(axlim(:,1));
axlim(1,3) = min(axlim(:,3));
axlim(1,5) = min(axlim(:,5));
axlim(1,2) = max(axlim(:,2));
axlim(1,4) = max(axlim(:,4));
axlim(1,6) = max(axlim(:,6));
set(gca,'XLim',axlim(1,1:2),'YLim',axlim(1,3:4),'ZLim',axlim(1,5:6));
linkprop(T.Children,{'CameraUpVector', 'CameraPosition', ...
    'CameraTarget', 'XLim', 'YLim', 'ZLim'});

  

%%
  function plotSeizureTime(ep)
    sz = PCA.cfg.szlist(PCA.cfg.szlist.Epoch == ep,:);
    [~,idx_onset] = min(abs(PCA.PCA.xx - sz.OnsetPatternStart__sec));
    [~,idx_parox] = min(abs(PCA.PCA.xx - sz.ParoxysmalStart__sec));
    [~,idx_behav] = min(abs(PCA.PCA.xx - sz.BehaviorStart__sec));
    [~,idx_end]   = min(abs(PCA.PCA.xx - sz.EndTime__sec));
    plot3(PCA.PCA.score(idx_onset,PC1),PCA.PCA.score(idx_onset,PC2),PCA.PCA.score(idx_onset,PC3),'kd','MarkerFaceColor','k','LineWidth',2);
    plot3(PCA.PCA.score(idx_parox,PC1),PCA.PCA.score(idx_parox,PC2),PCA.PCA.score(idx_parox,PC3),'gd','MarkerFaceColor','g','LineWidth',2);
    plot3(PCA.PCA.score(idx_behav,PC1),PCA.PCA.score(idx_behav,PC2),PCA.PCA.score(idx_behav,PC3),'md','MarkerFaceColor','m','LineWidth',2);
    plot3(PCA.PCA.score(idx_end,  PC1),PCA.PCA.score(idx_end,  PC2),PCA.PCA.score(idx_end,  PC3), 'd','MarkerFaceColor',[0.5 0.5 0.5],'Color', [0.5 0.5 0.5], 'LineWidth',2);
  end
  
  function plotSegments(ep, mode)
    if cfg.plot_segs && isfield(PCA,'plx')
      segidx = PCA.plx.seg.idx_segs{ep};
      if strcmp(mode,'-')
        for jj = 1:numel(segidx)-1
          idx = segidx(jj):segidx(jj+1);
          plot3(PCA.PCA.score(idx,PC1),PCA.PCA.score(idx,PC2),PCA.PCA.score(idx,PC3),'-','LineWidth',2);
        end
      end
      plot3(PCA.PCA.score(segidx,PC1),PCA.PCA.score(segidx,PC2),PCA.PCA.score(segidx,PC3),'ko', 'LineWidth',2);
    end
  end
    
  function plotVertices(ep, mode)
    if cfg.plot_vtx && isfield(PCA,'plx')
      idx = PCA.plx.vtx.idx{ep};
      if strcmp(mode,'-')
        plot3(PCA.PCA.score(idx,PC1),PCA.PCA.score(idx,PC2),PCA.PCA.score(idx,PC3),'r-','LineWidth',1);
        plot3(PCA.PCA.score(idx,PC1),PCA.PCA.score(idx,PC2),PCA.PCA.score(idx,PC3),'c.','MarkerSize',15);
        plot3(PCA.PCA.score(idx(1),PC1),PCA.PCA.score(idx(1),PC2),PCA.PCA.score(idx(1),PC3),'kx','MarkerSize',10,'LineWidth',2);        
        plot3(PCA.PCA.score(idx(end),PC1),PCA.PCA.score(idx(end),PC2),PCA.PCA.score(idx(end),PC3),'co','MarkerSize',10,'LineWidth',2);        
      else
        plot3(PCA.PCA.score(idx,PC1),PCA.PCA.score(idx,PC2),PCA.PCA.score(idx,PC3),'co');
      end
    end    
  end


  
end