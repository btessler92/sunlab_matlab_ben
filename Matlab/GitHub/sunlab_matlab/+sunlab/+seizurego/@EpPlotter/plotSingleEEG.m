function H = plotSingleEEG(me, ax, eegbase, chan)

  if isempty(eegbase)
    cla(ax);
    ax.UserData  = [];    
    H.filteeg    = {};
    H.markers    = [];
    return;
  end

  hold(ax,'on');      
  H.filteeg = plotBig(eegbase.tt, 1e6*eegbase.EEG_filt,'axes',ax,'obj',true,'Color',me.cmap.eeg(chan,:));
  ylim(ax, 5*sunlab.utils.estlims(1e6*eegbase.EEG_filt));
  
  H.markers = me.plotMarkers(ax, 0, ylim(ax));
  H.stim    = me.plotPulses (ax);

  xtickformat(ax,'%f');
  ylabel(ax, 'EEG (uV)')
  set(ax,'YTickMode','auto','YTickLabelMode','auto');

  H.filteeg   = 1e6*eegbase.EEG_filt;
  H.filteeg_offset = 0;
  H.filteeg_scale  = 1;
  ax.UserData = H;

end