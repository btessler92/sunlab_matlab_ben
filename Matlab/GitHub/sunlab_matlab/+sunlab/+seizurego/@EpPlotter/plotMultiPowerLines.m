function H = plotMultiPowerLines(me, ax, sbase)

  if isempty(sbase)
    cla(ax);
    ax.UserData  = [];    
    H.base       = {};  
%     H.rmstim     = {};
    H.markers    = [];
    return;
  end
  
  nchan      = size(sbase.Ptheta,1); %me.data.nChan;
  chanlabel  = arrayfun(@(x) ['Ch',num2str(x)], nchan:-1:1, 'UniformOutput', false);
  
  ch_scale     = 6;
  ch_offset    = ch_scale*(0:(nchan-1))';
  sbase.Pfrip  = sbase.Pfrip  - ch_offset;
  sbase.Pripp  = sbase.Pripp  - ch_offset;
  sbase.Pbeta  = sbase.Pbeta  - ch_offset;
  sbase.Ptheta = sbase.Ptheta - ch_offset;
  
  H.base{4} = plotBig(sbase.spectroT, sbase.Pfrip,  'axes', ax, 'obj', true, 'Color',me.cmap.frip);
  hold(ax,'on');
  H.base{3} = plotBig(sbase.spectroT, sbase.Pripp,  'axes', ax, 'obj', true, 'Color',me.cmap.ripp);
  H.base{2} = plotBig(sbase.spectroT, sbase.Pbeta,  'axes', ax, 'obj', true, 'Color',me.cmap.beta);
  H.base{1} = plotBig(sbase.spectroT, sbase.Ptheta, 'axes', ax, 'obj', true, 'Color',me.cmap.theta);
%   if ~isempty(srmstim)
%     srmstim.Pfrip  = srmstim.Pfrip  - ch_offset;
%     srmstim.Pripp  = srmstim.Pripp  - ch_offset;
%     srmstim.Pbeta  = srmstim.Pbeta  - ch_offset;
%     srmstim.Ptheta = srmstim.Ptheta - ch_offset;
%     H.rmstim{4} = plotBig(srmstim.spectroT, srmstim.Pfrip,  'axes', ax, 'obj', true, 'Color',me.cmap.frip, 'Visible','off');
%     H.rmstim{3} = plotBig(srmstim.spectroT, srmstim.Pripp,  'axes', ax, 'obj', true, 'Color',me.cmap.ripp, 'Visible','off');
%     H.rmstim{2} = plotBig(srmstim.spectroT, srmstim.Pbeta,  'axes', ax, 'obj', true, 'Color',me.cmap.beta, 'Visible','off');
%     H.rmstim{1} = plotBig(srmstim.spectroT, srmstim.Ptheta, 'axes', ax, 'obj', true, 'Color',me.cmap.theta,'Visible','off');
%   else
%     H.rmstim    = {};
%   end

  yl = -ch_offset([end 1])' + [-12 30];
  H.markers = me.plotMarkers(ax, yl(1)+ch_scale/4, yl);
%   H.markers = me.plotMarkers(ax, yl(1)+ch_scale/4, ch_scale/8 * [-1 1]);
  
  hold(ax,'off');
  ylim(ax, yl);
  xtickformat(ax,'%f');
  ylabel(ax,'Power (dB)');
  set(ax,'YTick',-fliplr(ch_offset'),'YTickLabel',chanlabel);   
      
%   H.dat.basePfrip   = sbase.Pfrip;
%   H.dat.rmstim = srmstim;
  H.base       = cat(1,H.base{:});
%   H.rmstim     = cat(1,H.rmstim{:});
  H.base_offset  = ch_offset;
  H.base_scale   = ones(size(ch_offset));
  ax.UserData  = H;
end
