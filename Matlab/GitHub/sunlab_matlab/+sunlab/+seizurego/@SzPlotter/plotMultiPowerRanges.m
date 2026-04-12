function H = plotMultiPowerRanges(me, ax, sbase, id, cfg)

  if isempty(sbase)
    return;
  end
  
  nchan      = size(sbase.data,1); %me.data.nChan;
%   chanlabel  = arrayfun(@(x) ['Ch',num2str(x)], nchan:-1:1, 'UniformOutput', false);
  [~,chtable] = me.getChannelLabel(1:nchan);
  [~,plotorder] = sortrows(chtable,'plotorder');
  
  ch_scale = sbase.ch_scale;
  if ~isfield(ax.UserData,'ch_offset')
    % ch_offset  = -((0:(nchan-1))' + 0.5);
    ch_offset  = -((0:(nchan-1))');
  else
    ch_offset  = ax.UserData.ch_offset;
  end
  
  hold(ax,'on');
  tt = [sbase.time(1) sbase.time sbase.time(end)];
  for ii = 1:size(sbase.data,1)
    H.patch(ii) = patch(ax, tt, [0 sbase.data(plotorder(ii),:)/ch_scale 0]+ch_offset(ii), me.cmap.power(id,:),  'EdgeColor', me.cmap.power(id,:),  'FaceAlpha', 0.5);
    if ii == 1
      tmptip = datatip(H.patch(ii));
    else
      tmptip.Parent = H.patch(ii);
    end
    H.patch(ii).DataTipTemplate.DataTipRows(1).Label = 'Time (s)';
    H.patch(ii).DataTipTemplate.DataTipRows(2).Label = 'dB';
    H.patch(ii).DataTipTemplate.DataTipRows(2).Value = @(x,y) (y - ch_offset(ii)) * ch_scale;    
  end
  delete(tmptip);

  if isempty(ax.UserData)
    yl = ch_offset([end 1])' + [-1 3];
    markers = me.plotMarkers(ax);  
    ylim(ax, yl);
    xtickformat(ax,'%f');
  %   ylabel(ax,'Power (dB)');
    chanlabel = flipud(chtable.label(plotorder));
    set(ax,'YTick',fliplr(ch_offset'),'YTickLabel',chanlabel,'XTickLabel',[]);   
    ax.UserData = struct();
    ax.UserData.markers   = markers;
    ax.UserData.ch_offset = ch_offset;
    ax.UserData.ch_scale  = ones(size(ch_offset)) / ch_scale;
    ax.UserData.xunits    = 's';
    ax.UserData.yunits    = 'z';  
    ax.UserData.setChannelLabel = @() set(ax,'YTicklabel',me.getChannelLabel(flipud(plotorder)));
  end
  hold(ax,'off');
      
  H.offset  = ch_offset;
  H.scale   = ones(size(ch_offset)) / ch_scale;
  ax.UserData.plots{id}  = H;
  
end
