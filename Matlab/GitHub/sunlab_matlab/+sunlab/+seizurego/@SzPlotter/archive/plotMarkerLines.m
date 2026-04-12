function H = plotMarkerLines(me, ax, yl, yoff)
  hold(ax,'on');
    H.szdur     = plot(ax,[me.data.DivergentPoint__sec me.data.EndTime__sec],[yoff yoff],'LineWidth',2,'Color',me.cmap.szmark);
    H.paroxmark = drawline(ax, 'Position', [[1 1]*me.data.ParoxysmalStart__sec;   yl]','LineWidth',1,'Color',me.cmap.parox,  'Interaction','none');
    H.behavmark = drawline(ax, 'Position', [[1 1]*me.data.BehaviorStart__sec;     yl]','LineWidth',1,'Color',me.cmap.behav,  'Interaction','none');
    H.starttick = drawline(ax, 'Position', [[1 1]*me.data.DivergentPoint__sec; yl]','LineWidth',1,'Color',me.cmap.szstart,'Interaction','none');
    H.endtick   = drawline(ax, 'Position', [[1 1]*me.data.EndTime__sec;           yl]','LineWidth',2,'Color',me.cmap.szend,  'Interaction','none');
    H.gentick   = drawline(ax, 'Position', [[1 1]*me.data.BehaviorGeneralize__sec;yl]','LineWidth',1,'Color',me.cmap.begen,  'Interaction','none');
  hold(ax,'off');
end
