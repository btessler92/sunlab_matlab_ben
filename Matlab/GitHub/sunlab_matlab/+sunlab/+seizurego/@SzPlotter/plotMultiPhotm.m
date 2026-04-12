function H = plotMultiPhotm(me, ax, photom_)

  if isempty(photom_)
    cla(ax);
    ax.UserData  = [];    
    H.photom     = [];  
    H.markers    = [];
    return;
  end
  
  tt     = me.data.PHOTOM_timestamp;
  label  = lower(photom_.Properties.RowNames);
  photom = log10(photom_.PHOTOM_dF);

  for ii = 1:size(photom,1)
    H.photom(ii) = patchline(tt,photom(ii,:), ...
      'Parent',ax,'LineWidth',2,'EdgeAlpha',2/3,'EdgeColor',me.cmap.(label{ii}));
  end
%   H.photom = plotBig(tt,photom,'axes',ax,'obj',true,'LineWidth',1);
%   corder = cellfun(@(x) me.cmap.(x), label, 'UniformOutput', false);
%   corder = cat(1,corder{:}); 
%   colororder(ax, corder)
  hold(ax,'on');      

  yl = ylim(ax);
  H.markers = me.plotMarkers(ax, yl(1)-0.02);
  H.stim    = me.plotPulses (ax);

  xtickformat(ax,'%f');
  ylabel(ax, 'dF (log10)')

  H.dat.tt      = tt;
  H.dat.label   = label;
  H.dat.offset  = zeros(size(label));
  H.dat.scale   = ones(size(label));
  ax.UserData   = H;
  
end