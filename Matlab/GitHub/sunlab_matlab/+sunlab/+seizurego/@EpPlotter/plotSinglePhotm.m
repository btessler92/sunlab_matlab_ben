function H = plotSinglePhotm(me, ax, photom)

  if isempty(photom)
    cla(ax);
    ax.UserData  = [];    
    H.photom     = [];
    H.markers    = [];
    return;
  end

  tt = me.data.PHOTOM_timestamp;
  label  = photom.Properties.RowNames;
  photom = 10*log10(photom.PHOTOM_dF);

%   H.photom  = plotBig(tt,photom,'axes',ax,'obj',true,'LineWidth',2,'Color',me.cmap.(lower(label{1})));
  H.photom = patchline(tt,photom, ...
    'Parent',ax,'LineWidth',2,'EdgeAlpha',2/3,'EdgeColor',me.cmap.(lower(label{1})));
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
  ylabel(ax, [label,' (dF dB)'])
  set(ax,'YTickMode','auto','YTickLabelMode','auto');

%   H.dat.photom = photom;
  H.dat.tt     = tt;
  H.dat.label   = label;  
  H.dat.offset  = zeros(size(label));
  H.dat.scale   = ones(size(label));  
  ax.UserData  = H;

end