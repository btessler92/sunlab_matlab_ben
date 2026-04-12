function H = plotMultiPowerLines(me, ax, sbase, id, cfg)

  if isempty(sbase)
% %     cla(ax);
% %     ax.UserData  = [];    
% %     H.base       = {};  
% % %     H.rmstim     = {};
% %     H.markers    = [];
    return;
  end
  
  nchan      = size(sbase.data,1); %me.data.nChan;
  chanlabel  = arrayfun(@(x) ['Ch',num2str(x)], nchan:-1:1, 'UniformOutput', false);
  
  ch_scale   = 12;
  ch_offset  = ch_scale*(0:(nchan-1))';
  
  hold(ax,'on');
  tt = [sbase.time(1) sbase.time sbase.time(end)];
  for ii = 1:size(sbase.data,1)
    H.patch(ii) = patch(ax, tt, [0 sbase.data(ii,:) 0] -ch_offset(ii), me.cmap.power(id,:),  'EdgeColor', me.cmap.power(id,:),  'FaceAlpha', 0.5);
  end

  if isempty(ax.UserData)
    yl = -ch_offset([end 1])' + [-12 30];
    markers = me.plotMarkers(ax);  
    ylim(ax, yl);
    xtickformat(ax,'%f');
  %   ylabel(ax,'Power (dB)');
    set(ax,'YTick',-fliplr(ch_offset'),'YTickLabel',chanlabel,'XTickLabel',[]);   
    ax.UserData = struct();
    ax.UserData.markers = markers;
  end
  hold(ax,'off');
      
  H.offset  = ch_offset;
  H.scale   = ones(size(ch_offset));  
  ax.UserData.plots{id}  = H;
  
end
