function H = plotMultiPhotm(me, ax, photom_)

  if isempty(photom_)
    cla(ax);
    ax.UserData  = [];    
    H.photom     = [];  
    H.markers    = [];
    return;
  end
  
  tt     = photom_.ts__sec(1,:);
  label  = photom_.label;

  for ii = 1:size(photom_.dF,1)
    H.photom(ii) = patchline(tt,photom_.dF(ii,:), ...
      'Parent',ax,'LineWidth',2,'EdgeAlpha',2/3,'EdgeColor',me.cmap.(lower(label{ii})));
  end  
%   H.photom = plotBig(tt,photom_.dF,'axes',ax,'obj',true,'LineWidth',2);
%   corder = cellfun(@(x) me.cmap.(lower(x)), label, 'UniformOutput', false);
%   corder = cat(1,corder{:}); 
%   colororder(ax, corder)
  hold(ax,'on');      
  
  yl = ylim(ax);
  H.markers = me.plotMarkers(ax, yl(1)-0.02, yl + [-0.02 0]);
  H.stim    = me.plotPulses (ax);

  xtickformat(ax,'%f');
  ylabel(ax, 'dF (dB)')

  H.dat.tt     = tt;
  H.dat.label   = label;  
  H.dat.offset  = zeros(size(label));
  H.dat.scale   = ones(size(label));  
  ax.UserData  = H;
  
end