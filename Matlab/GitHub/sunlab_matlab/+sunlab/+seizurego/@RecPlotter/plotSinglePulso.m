function H = plotSinglePulso(me, ax, pulsogram, cfg)

  if isempty(pulsogram)
    cla(ax);
    ax.UserData  = [];    
    H.base       = [];
    H.markers    = [];
    return;
  end

  cla(ax);
  hold(ax,'on');
  pulsogram.pulseOn__sec = pulsogram.pulseOn__sec + me.data.time_ranges(1);
  rms = sqrt(mean(pulsogram.psnip(:).^2));
  clim = [-7 7]*rms;
  H.pulsoplot = imagesc(ax, pulsogram.pulseOn__sec, pulsogram.pulseT__ms, pulsogram.psnip, clim);

  colormap(ax, inferno)
  axis(ax,'xy','tight');
  tticks = unique(round(pulsogram.pulseOn__sec/300))*300;  % every 5 minutes
  set(ax,'XTick',tticks,'YTickMode','auto','YTickLabelMode','auto');
  H.markers = me.plotMarkerLines(ax, ylim(ax));
  hold(ax,'off');

  ax.UserData = H;
  
end