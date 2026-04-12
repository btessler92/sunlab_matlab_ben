function H = plotMarkers(me, ax, yoff, yl, visible)

  if ~exist('visible','var')
    visible = true;
  end

  hold(ax,'on');
    if exist('yoff','var') && ~isempty(yoff)
      H.szdur     = plot(ax,[me.data.ParoxysmalStart__sec me.data.EndTime__sec],[yoff yoff],'LineWidth',2,'Color',me.cmap.szmark);
      H.paroxmark = plot(ax,me.data.ParoxysmalStart__sec,    yoff,'d','LineWidth',2,'MarkerFaceColor',me.cmap.parox,'Color',me.cmap.parox);
      H.behavmark = plot(ax,me.data.BehaviorStart__sec,      yoff,'d','LineWidth',2,'MarkerFaceColor',me.cmap.behav,'Color',me.cmap.behav);
      H.genmark   = plot(ax,me.data.BehaviorGeneralize__sec, yoff,'d','LineWidth',2,'MarkerFaceColor','none',       'Color',me.cmap.begen);
    else
      H.szdur     = [];
      H.paroxmark = [];
      H.behavmark = [];
      H.genmark   = [];
    end
    
    paroxT = me.data.ParoxysmalStart__sec;
    behavT = me.data.BehaviorStart__sec;
    begenT = me.data.BehaviorGeneralize__sec;
    if isnan(paroxT), paroxT = -300; end
    if isnan(behavT), behavT = -300; end
    if isnan(begenT), begenT = -300; end
    H.paroxline = xline(ax, paroxT,                         'LineWidth',1,'Color',me.cmap.parox,  'Alpha', 0.4, 'Visible', visible & paroxT > 0);
    H.behavline = xline(ax, behavT,                         'LineWidth',1,'Color',me.cmap.behav,  'Alpha', 0.4, 'Visible', visible & behavT > 0);
    H.genline   = xline(ax, begenT,                         'LineWidth',1,'Color',me.cmap.begen,  'Alpha', 0.4, 'Visible', visible & begenT > 0);
    H.startline = xline(ax, me.data.DivergentPoint__sec,    'LineWidth',1,'Color',me.cmap.szstart,'Alpha', 0.4, 'Visible', visible);
    H.endline   = xline(ax, me.data.EndTime__sec,           'LineWidth',2,'Color',me.cmap.szend,  'Alpha', 0.4, 'Visible', visible);    
    
  hold(ax,'off');
  
  me.markers.szdur     = [me.markers.szdur,     H.szdur];
  me.markers.paroxmark = [me.markers.paroxmark, H.paroxmark];
  me.markers.behavmark = [me.markers.behavmark, H.behavmark];
  me.markers.genmark   = [me.markers.genmark,   H.genmark];
  me.markers.paroxline = [me.markers.paroxline, H.paroxline];
  me.markers.behavline = [me.markers.behavline, H.behavline];
  me.markers.genline   = [me.markers.genline,   H.genline];
  me.markers.startline = [me.markers.startline, H.startline];
  me.markers.endline   = [me.markers.endline,   H.endline];
  
end