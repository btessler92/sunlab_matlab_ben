function H = plotMarkers(me, ax, yoff, yl)
  H = [];
%   hold(ax,'on');
%     H.szdur     = plot(ax,[me.data.OnsetPatternStart__sec me.data.EndTime__sec],[yoff yoff],'LineWidth',2,'Color',me.cmap.szmark);
%     H.paroxmark = plot(ax,me.data.ParoxysmalStart__sec, yoff,'d','LineWidth',2,'MarkerFaceColor',me.cmap.parox,'Color',me.cmap.parox);
%     H.behavmark = plot(ax,me.data.BehaviorStart__sec,   yoff,'d','LineWidth',2,'MarkerFaceColor',me.cmap.behav,'Color',me.cmap.behav);
%     H.paroxline = patch(ax, 'XData', [1 1]*me.data.ParoxysmalStart__sec,   'YData', yl,'LineWidth',1,'EdgeColor',me.cmap.parox,  'EdgeAlpha', 0.25);
%     H.behavline = patch(ax, 'XData', [1 1]*me.data.BehaviorStart__sec,     'YData', yl,'LineWidth',1,'EdgeColor',me.cmap.behav,  'EdgeAlpha', 0.25);
%     H.startline = patch(ax, 'XData', [1 1]*me.data.OnsetPatternStart__sec, 'YData', yl,'LineWidth',1,'EdgeColor',me.cmap.szstart,'EdgeAlpha', 0.25);
%     H.endline   = patch(ax, 'XData', [1 1]*me.data.EndTime__sec,           'YData', yl,'LineWidth',2,'EdgeColor',me.cmap.szend,  'EdgeAlpha', 0.25);    
%   hold(ax,'off');
%   
%   me.markers.szdur     = [me.markers.szdur,     H.szdur];
%   me.markers.paroxmark = [me.markers.paroxmark, H.paroxmark];
%   me.markers.behavmark = [me.markers.behavmark, H.behavmark];
%   me.markers.paroxline = [me.markers.paroxline, H.paroxline];
%   me.markers.behavline = [me.markers.behavline, H.behavline];
%   me.markers.startline = [me.markers.startline, H.startline];
%   me.markers.endline   = [me.markers.endline,   H.endline];
  
end