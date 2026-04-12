function H = plotSinglePhotm(me, ax, photom)

  if isempty(photom)
    cla(ax);
    ax.UserData  = [];    
    H.markers    = [];
    return;
  end

  label = photom.Properties.RowNames;
  tt = me.szdat.PHOTOM_timestamp;
  photom = 100*(photom.PHOTOM_dF - 1);

  H.raweeg  = plotBig(tt,photom,'axes',ax,'obj',true,'LineWidth',4,'Color',me.cmap.(lower(label)));
  hold(ax,'on');      
%   ylim(ax, sunlab.utils.estlims(photom));
  
  ymax  = max(photom);
  ymin  = min(photom);
  yl    = ymax * [-0.15 1];
  yl(1) = min(yl(1), ymin*1.2);
  ylim(ax, yl);
  H.markers = me.plotMarkers(ax, yl(1), yl);
  H.stim    = me.plotPulses (ax);

  xtickformat(ax,'%f');
  ylabel(ax, [label,' (%dF/F)'])
  set(ax,'YTickMode','auto','YTickLabelMode','auto');

  H.dat.photom = photom;
  ax.UserData  = H;

end