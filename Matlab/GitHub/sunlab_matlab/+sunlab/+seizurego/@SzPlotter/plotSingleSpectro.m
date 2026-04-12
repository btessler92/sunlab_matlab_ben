function H = plotSingleSpectro(me, ax, sbase, cfg)

  if isempty(sbase)
    cla(ax);
    ax.UserData  = [];    
    H.base       = {};  
%     H.rmstim     = {};
    H.markers    = [];
    return;
  end

  if ~isfield(cfg,'maxhz')
    cfg.maxhz = 400;
  end
  
  H.base   = sbase;
%   H.rmstim = srmstim;
  H.spectroplot = imagesc(ax, sbase.spectroT, sbase.spectroF, sbase.spectroP);
  H.markers     = me.plotMarkers(ax, 0, [0 cfg.maxhz]);
  H.plotorder   = 1;
  H.setChannelLabel = @() [];

  colormap(ax, jet)
  axis(ax,'xy');
  ylim(ax,[0 cfg.maxhz]);
  ylabel(ax,'Frequency (Hz)')
  set(ax,'YTickMode','auto','YTickLabelMode','auto');

  ax.UserData = H;
  ax.CLim = quantile(sbase.spectroP(:),[0.01 0.999]); 
end