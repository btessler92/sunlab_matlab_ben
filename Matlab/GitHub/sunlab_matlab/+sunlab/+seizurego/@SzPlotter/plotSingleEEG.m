function H = plotSingleEEG(me, ax, eegbase, chan)

  if isempty(eegbase)
    cla(ax);
    ax.UserData  = [];    
    H.dat        = [];
    H.filteeg    = {};
    H.markers    = [];
    H.stim       = [];
    H.filteeg_offset = 0;
    H.filteeg_scale  = 1;
    return;
  end

  tt = me.data.EEG_timestamp;
  hold(ax,'on');      
  H.filteeg = plotBig(tt, 1e6*eegbase.EEG_filt,'axes',ax,'obj',true,'Color',me.cmap.eeg(chan,:));
  ylim(ax, 5*sunlab.utils.estlims(1e6*eegbase.EEG_filt));
  
  H.markers = me.plotMarkers(ax, 0, ylim(ax));
  H.stim    = me.plotPulses (ax);

  xtickformat(ax,'%f');
  ylabel(ax, 'EEG (uV)')
  set(ax,'YTickMode','auto','YTickLabelMode','auto');

  H.dat.filteeg    = 1e6*eegbase.EEG_filt;
  H.dat.tt         = tt;
  H.ch_offset = 0;
  H.ch_scale  = 1;
  H.setChannelLabel = @() [];
  ax.UserData      = H;

end