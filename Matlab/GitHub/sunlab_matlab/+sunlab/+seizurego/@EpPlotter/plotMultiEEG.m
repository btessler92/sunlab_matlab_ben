function H = plotMultiEEG(me, ax, eegbase)

  if isempty(eegbase)
    cla(ax);
    ax.UserData  = [];    
    H.raweeg     = {};  
    H.filteeg    = {};
    H.markers    = [];
    return;
  end
  
  nchan      = height(eegbase.EEG_filt);
  chanlabel  = arrayfun(@(x) ['Ch',num2str(x)], nchan:-1:1, 'UniformOutput', false);
  
  eeg_scale  = 1e6;
  eeg_offset = 3000*(0:(nchan-1))';
  eegbase.EEG_filt = eeg_scale*eegbase.EEG_filt - eeg_offset;

  yl = -eeg_offset([end 1])' + eeg_offset(2)*[-1 0.8];
  
  cla(ax);
  hold(ax,'on');
  H.filteeg = plotBig(eegbase.tt, eegbase.EEG_filt,'axes',ax,'obj',true);
  colorlines(H.filteeg.h_and_l.h_line{1}, me.cmap.eeg);
  
  H.markers = me.plotMarkers(ax, yl(1)+eeg_offset(2)/5, yl);
  H.stim    = me.plotPulses (ax);  
  
  xtickformat(ax,'%f');
  ylim(ax, yl);
  ylabel(ax, 'EEG (zscore)')
  set(ax,'YTick',-fliplr(eeg_offset'),'YTickLabel',chanlabel);   
  
  H.dat.filteeg = eegbase.EEG_filt;
  H.filteeg_offset = eeg_offset;
  H.filteeg_scale  = ones(size(eeg_offset));
  ax.UserData   = H;
end

function colorlines(lines, cmap)
  for ii = 1:numel(lines)
    lines(ii).Color = cmap(ii,:);
  end
end