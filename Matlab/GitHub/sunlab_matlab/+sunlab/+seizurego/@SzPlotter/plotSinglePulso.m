function H = plotSinglePulso(me, ax, pulsogram, cfg)

  if isempty(pulsogram)
    cla(ax);
    ax.UserData  = [];    
    H.base       = [];
    H.markers    = [];
    return;
  end

  if ~isfield(cfg,'sniplen__ms')
    cfg.sniplen__ms = 50;
  end
  
  cla(ax);
  hold(ax,'on');
%   pulsogram.pulseOn__sec = pulsogram.pulseOn__sec + scfg.toffset__s;
  rms = sqrt(mean(pulsogram.psnip(:).^2));
  clim = [-7 7]*rms;
  H.pulsoplot = imagesc(ax, pulsogram.pulseOn__sec, pulsogram.pulseT__ms, pulsogram.psnip, clim);
  H.markers   = me.plotMarkers(ax, 0, ax.YLim);

  colormap(ax, inferno)
  axis(ax,'xy','tight');
  set(ax,'YTickMode','auto','YTickLabelMode','auto');
  hold(ax,'off');
  ylabel(ax,'Pulse time (ms)');
  ylim(ax,[0 cfg.sniplen__ms]);

  H.pulseOn = pulsogram.pulseOn__sec;
  H.setChannelLabel = @() [];
  ax.UserData = H;
  
end