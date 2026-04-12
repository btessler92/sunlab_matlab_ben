function H = plotSingleHFOHist(me, ax, hfobase)

  % no HFOs
  if isempty(hfobase)
    cla(ax);
    ax.Visible = 'off';
    ax.UserData  = [];    
    H.basehist   = {};  
    H.rmstimhist = {};
    H.markers    = [];
    return;
  end

  H.basehist{1} = bar(ax,hfobase.histT, hfobase.ripp,1,'FaceColor',me.cmap.ripp,'EdgeColor',me.cmap.ripp,'LineWidth',1);
  hold(ax,'on');
  H.basehist{2} = bar(ax,hfobase.histT,-hfobase.frip,1,'FaceColor',me.cmap.frip,'EdgeColor',me.cmap.frip,'LineWidth',1);
%   if ~isempty(hformstim)
%     H.rmstimhist{1} = bar(ax,hformstim.histT, hformstim.ripp,1,'FaceColor','none','EdgeColor','k','LineWidth',1,'Visible','off');
%     H.rmstimhist{2} = bar(ax,hformstim.histT,-hformstim.frip,1,'FaceColor','none','EdgeColor','k','LineWidth',1,'Visible','off');
%   else
%     H.rmstimhist = {};
%   end
  
  H.markers = me.plotMarkers(ax, 0, ylim(ax));

  xtickformat(ax,'%g');
  xlabel(ax,'time (s)');
  ylabel(ax,'HFO Rate (evts/s)'); 
  ax.Visible = 'on';
  
  H.basehist   = cat(1, H.basehist{:});  
%   H.rmstimhist = cat(1, H.rmstimhist{:});
  H.histT      = hfobase.histT;
  ax.UserData  = H;

end