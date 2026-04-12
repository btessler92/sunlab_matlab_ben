function H = plotSinglePowerLines(me, ax, sbase, srmstim)

  if isempty(sbase)
    cla(ax);
    ax.UserData  = [];    
    H.basehist   = {};  
    H.rmstimhist = {};
    H.markers    = [];
    return;
  end
  
  H.base{4} = plotBig(sbase.spectroT, sbase.Pfrip,  'axes', ax, 'obj', true, 'Color',me.cmap.frip);
  hold(ax,'on');
  H.base{3} = plotBig(sbase.spectroT, sbase.Pripp,  'axes', ax, 'obj', true, 'Color',me.cmap.ripp);
  H.base{2} = plotBig(sbase.spectroT, sbase.Pbeta,  'axes', ax, 'obj', true, 'Color',me.cmap.beta);
  H.base{1} = plotBig(sbase.spectroT, sbase.Ptheta, 'axes', ax, 'obj', true, 'Color',me.cmap.theta);
%   if ~isempty(srmstim)
%     H.rmstim{4} = plotBig(srmstim.spectroT, srmstim.Pfrip,  'axes', ax, 'obj', true, 'Color',me.cmap.frip, 'Visible','off');
%     H.rmstim{3} = plotBig(srmstim.spectroT, srmstim.Pripp,  'axes', ax, 'obj', true, 'Color',me.cmap.ripp, 'Visible','off');
%     H.rmstim{2} = plotBig(srmstim.spectroT, srmstim.Pbeta,  'axes', ax, 'obj', true, 'Color',me.cmap.beta, 'Visible','off');
%     H.rmstim{1} = plotBig(srmstim.spectroT, srmstim.Ptheta, 'axes', ax, 'obj', true, 'Color',me.cmap.theta,'Visible','off');
%   else
%     H.rmstim = {};
%   end
  set(ax,'YLimMode','auto','YTickMode','auto','YTickLabelMode','auto');
  
%   mheight = max(abs(sbase.Ptheta - mean(sbase.Ptheta)))/5 * [-1 1];
%   H.markers = me.plotMarkers(ax, 0, mheight);
  H.markers = me.plotMarkers(ax, 0, ylim(ax));
  
  hold(ax,'off');
  xtickformat(ax,'%f');
  ylabel(ax,'Power (dB)');
      
%   H.dat.base   = sbase;
%   H.dat.rmstim = srmstim;
  H.base       = cat(1,H.base{:});
%   H.rmstim     = cat(1,H.rmstim{:});
  H.base_offset  = 0;
  H.base_scale   = 1;
  ax.UserData  = H;
  
end
