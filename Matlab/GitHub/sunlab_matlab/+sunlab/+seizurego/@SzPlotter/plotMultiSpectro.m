function H = plotMultiSpectro(me, ax, sbase, cfg)

  if isempty(sbase)
    cla(ax);
    ax.UserData  = [];    
    H.base       = {};  
    H.markers    = [];
    return;
  end

  if ~isfield(cfg,'maxhz')
    cfg.maxhz = 400;
  end
  
  fspacing  = 0.00;
  fmask     = sbase.spectroF <= cfg.maxhz;

  [nF, nT, nCh]  = size(sbase.spectroP);
  ch_offset = (0:-1:-(nCh-1)) - 0.5;
  sbase.spectroF = sbase.spectroF(fmask);
  sbase.spectroP = sbase.spectroP(fmask,:,:);
  
  fscale  = sbase.spectroF(end);
  fscale  = fscale * (1 + fspacing);
  sbase.spectroF = sbase.spectroF / fscale;
  
  % plot order
  [~,chtable] = me.getChannelLabel(1:nCh);
  [~,plotorder] = sortrows(chtable,'plotorder');  
  
  hold(ax,'on');
  warning off
  for cc = 1:size(sbase.spectroP,3)
    ch = cc;  %chtable.plotorder(cc);
    H.spectroplot(cc) = imagesc(ax, sbase.spectroT, sbase.spectroF+ch_offset(ch), sbase.spectroP(fmask,:,cc));

    % Enable data tip    
    if cc == 1
      tmptip = datatip(H.spectroplot(cc),'visible','off');
    else
      tmptip.Parent = H.spectroplot(cc);
    end
    tmpl = H.spectroplot(cc).DataTipTemplate;
    tmpl.DataTipRows(1).Label = 'Time (s)';
    tmpl.DataTipRows(1).Value = @(x,y) x(1);
    tmpl.DataTipRows(2).Label = 'Hz';
    tmpl.DataTipRows(2).Value = @(x,y) (x(2) - ch_offset(ch)) * fscale;
    tmpl.DataTipRows(3).Label = 'dB';
    tmpl.DataTipRows(3).Value = 'CData';
    
  end
  warning on
  delete(tmptip);
  yl = [-nCh 0] + 0.5;  
  yline(ax,(0:-1:-nCh)+0.5,'k')
    
  H.base      = sbase;
  H.plotorder = plotorder;
  H.markers   = me.plotMarkers(ax);
  H.ch_offset = ch_offset;
  H.ch_scale  = ones(size(ch_offset)) / fscale;

  colormap(ax, jet)
  axis(ax,'xy');
  ylim(ax,yl);
  ylabel(ax,'Frequency')
  
  chanlabel = flipud(chtable.label(plotorder));
  set(ax, 'YTick', fliplr(ch_offset)+(1-fspacing)/2, 'YTickLabel', chanlabel);
  H.setChannelLabel  = @() set(ax,'YTicklabel',me.getChannelLabel(flipud(plotorder)));
  H.xunits    = 's';
  H.yunits    = 'Hz';

  ax.UserData = H;
  ax.CLim = quantile(sbase.spectroP(:),[0.1 0.999]);      
  
end

