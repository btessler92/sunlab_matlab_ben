function H = plotSingleSpectro(me, ax, sbase, cfg)

  if isempty(sbase)
    cla(ax);
    ax.UserData  = [];    
    H.base       = [];
%     H.rmstim     = [];
    H.markers    = [];
    return;
  end

  cla(ax);
  hold(ax,'on');
%   sbase.spectroT = sbase.spectroT + me.data.time_ranges(1);
  H.spectroplot = imagesc(ax, sbase.spectroT, sbase.spectroF, sbase.spectroP);

  % Enable data tip
  d = datatip(H.spectroplot,0,0,'visible','off');
  H.spectroplot.DataTipTemplate.DataTipRows(1).Label = 'Time (s)';
  H.spectroplot.DataTipTemplate.DataTipRows(1).Value = @(x,y) x(1);
  H.spectroplot.DataTipTemplate.DataTipRows(2).Label = 'Hz';
  H.spectroplot.DataTipTemplate.DataTipRows(2).Value = @(x,y) x(2);
  H.spectroplot.DataTipTemplate.DataTipRows(3).Label = 'dB';
  H.spectroplot.DataTipTemplate.DataTipRows(3).Value = 'CData';
  delete(d);

  colormap(ax, jet)
  axis(ax,'xy');
  ylim(ax,[0 200]);
  tticks = unique(round(sbase.spectroT/300))*300;  % every 5 minutes
  set(ax,'XTick',tticks,'YTickMode','auto','YTickLabelMode','auto');
  H.markers = me.plotMarkerLines(ax, ylim(ax));
  hold(ax,'off');

  ax.UserData = H;
  clim    = quantile(sbase.spectroP(:),[0.1 0.999]);
  ax.CLim = clim + [-1 1]*eps('single');     
  
end