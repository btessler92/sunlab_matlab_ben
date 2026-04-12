function H = plotSingleEEG(me, ax, eegbase, chan)

  if isempty(eegbase)
    cla(ax);
    ax.UserData  = [];    
    H.filteeg    = {};  
%     H.rmstim     = {};
    H.markers    = [];
    return;
  end

  nsamp = numel(eegbase.EEG_filt);
  fs = me.data.streams.EEG.fs;
  tt = (0:(nsamp-1)) / fs;
  tt = tt + me.data.time_ranges(1);

  H.filteeg = plotBig(tt, 1e6*eegbase.EEG_filt,'axes',ax,'obj',true,'Color',me.cmap.eeg(chan,:));
  hold(ax,'on');      
%   if ~isempty(eegrmstim)
%     eegrmstim.EEG_rmstim([1 end]) = 0;
%     H.rmstimeeg = plotBig(tt, 1e6*eegrmstim.EEG_rmstim,'axes',ax,'obj',true,'Color',me.cmap.rmstim(chan,:),'Visible','off');
%     H.dat.rmstimeeg = 1e6*eegrmstim.EEG_rmstim;
%   else
%     H.rmstimeeg = [];
%   end
  ylim(ax, 5*sunlab.utils.estlims(1e6*eegbase.EEG_filt));
  
  H.markers = me.plotMarkerLines(ax, ylim(ax));
  
%   xtickformat(ax,'%f');
  tticks = unique(round(tt/300))*300;  % every 5 minutes
  set(ax,'XTick',tticks,'YTickMode','auto','YTickLabelMode','auto','Box','off');

%   H.dat.filteeg   = 1e6*eegbase.EEG_filt;
  H.filteeg_offset   = 0;
  H.filteeg_scale    = 1;
  ax.UserData = H;

end