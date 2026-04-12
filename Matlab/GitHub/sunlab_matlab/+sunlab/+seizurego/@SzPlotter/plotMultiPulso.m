function H = plotMultiPulso(me, ax, pulsogram, cfg)

  if isempty(pulsogram)
    cla(ax);
    ax.UserData  = [];    
    H.markers    = [];
    return;
  end

  if ~isfield(cfg,'sniplen__ms')
    cfg.sniplen__ms = 50;
  end
    
  fspacing  = 0.00;
  fmask     = pulsogram.pulseT__ms <= cfg.sniplen__ms;
  flast     = find(fmask,1,'last');  

  [nCh, nF, nT]  = size(pulsogram.psnip);
  ch_offset = (0:-1:-(nCh-1)) - 0.5;
  
  pulsogram.pulseT__ms = pulsogram.pulseT__ms(1:flast);
  fscale  = pulsogram.pulseT__ms(end) - pulsogram.pulseT__ms(1);
  fscale  = fscale * (1 + fspacing);
  pulsogram.pulseT__ms = (pulsogram.pulseT__ms-pulsogram.pulseT__ms(1)) / fscale;
  pulsogram.psnip = 1e6 * pulsogram.psnip(:,1:flast,:);
  
  rms = sqrt(mean(pulsogram.psnip(:).^2));
  clim = [-7 7]*rms;
  
  % plot order
  [~,chtable] = me.getChannelLabel(1:nCh);
  [~,plotorder] = sortrows(chtable,'plotorder');  
  
  hold(ax,'on');
  warning off
  for cc = 1:size(pulsogram.psnip,1)
    ch = chtable.plotorder(cc);
    H.pulsoplot(cc) = imagesc(ax, pulsogram.pulseOn__sec, pulsogram.pulseT__ms+ch_offset(ch), squeeze(pulsogram.psnip(cc,:,:)), clim);

    % set up datatip template
    if cc == 1
      tmptip = datatip(H.pulsoplot(cc),'visible','off');
    else
      tmptip.Parent = H.pulsoplot(cc);
    end
    tmpl = H.pulsoplot(cc).DataTipTemplate;
    tmpl.DataTipRows(1).Label = 'Time (s)';
    tmpl.DataTipRows(1).Value = @(x,y) x(1);
    tmpl.DataTipRows(2).Label = 'Pulse (ms)';
    tmpl.DataTipRows(2).Value = @(x,y) (x(2)-ch_offset(ch)) * fscale;
    tmpl.DataTipRows(3).Label = 'uV';
    tmpl.DataTipRows(3).Value = 'CData'; 
  end
  warning on
  delete(tmptip);
  yl = [-nCh 0] + 0.5;
  yline(ax,(0:-1:-nCh)+0.5,'k')

  colormap(ax, inferno)
  axis(ax,'xy');
  ylim(ax,yl);
  hold(ax,'off');
  
  chanlabel = flipud(chtable.label(plotorder));
  set(ax, 'YTick', fliplr(ch_offset)+(1-fspacing)/2, 'YTickLabel', chanlabel);
  if isfield(cfg,'marker_visible')
    H.markers = me.plotMarkers(ax,[],[],cfg.marker_visible);
  else
    H.markers = me.plotMarkers(ax);
  end
  H.ch_offset = ch_offset;
  H.ch_scale  = ones(size(ch_offset)) / fscale;
  H.xunits    = 's';
  H.yunits    = 'ms';
  H.setChannelLabel  = @() set(ax,'YTicklabel',me.getChannelLabel(flipud(plotorder)));

  ax.UserData = H;
  
end