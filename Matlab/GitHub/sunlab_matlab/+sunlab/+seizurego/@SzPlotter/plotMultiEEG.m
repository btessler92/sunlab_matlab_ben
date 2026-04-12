function H = plotMultiEEG(me, ax, eegbase, plotcfg)

  if isempty(eegbase)
    cla(ax);
    ax.UserData  = [];    
    H.eeglines   = {};
    H.markers    = [];
    H.stim       = [];
    H.ch_offset  = 0;
    H.ch_scale   = 1;
    H.setChannelLabel     = [];
    H.setViewableChannels = [];
    return;
  end
  
  nchan      = height(eegbase); %me.data.nChan;  
  eeg_scale  = 32;
  eeg_offset = -(0:(nchan-1))';
  [~,chtable] = me.getChannelLabel(1:nchan);
  [~,plotorder] = sortrows(chtable,'plotorder');
  eegbase.EEG_filt = eegbase.EEG_filt(plotorder,:)/eeg_scale + eeg_offset;

  tt = me.data.EEG_timestamp;
  yl = eeg_offset([end 1])' + [-1 0.8];
  
  cla(ax);
  hold(ax,'on');
  H.eeglines = plotBig(tt, eegbase.EEG_filt,'axes',ax,'obj',true);
  colorlines(H.eeglines.h_and_l.h_line{1}, chtable.cmap);
  for cc = 1:numel(H.eeglines.h_and_l.h_line{1})
    ll = H.eeglines.h_and_l.h_line{1}(cc);
    ll.DataTipTemplate.DataTipRows(1).Label = 'Time (s)';    
    ll.DataTipTemplate.DataTipRows(2).Label = 'uV';
    ll.DataTipTemplate.DataTipRows(2).Value = @(x,y) (y-eeg_offset(cc))*eeg_scale*(1e6*eegbase.zscale(cc));    
    if chtable.label(cc) == "~"  % common noise
      uistack(ll,'bottom');
    end
  end
  
  H.markers = me.plotMarkers(ax, yl(1)+1/4);
  H.stim    = me.plotPulses (ax);  
  
  xtickformat(ax,'%f');
  ylim(ax, yl);
  % ylabel(ax, 'EEG (zscore)')
    
  chanlabel = flipud(chtable.label(plotorder));
  set(ax,'YTick',fliplr(eeg_offset'),'YTickLabel',chanlabel);   

  if isfieldT(eegbase,'EEG_raw')
    eegbase.EEG_raw  = eegbase.EEG_raw(plotorder,:)/eeg_scale + eeg_offset;
    H.dat.raweeg     = eegbase.EEG_raw;
  end
  H.dat.filteeg      = eegbase.EEG_filt;
  H.ch_offset        = eeg_offset;
  H.xunits           = 's';
  H.yunits           = 'uV';
  H.ch_scale         = ones(size(eeg_offset)) / eeg_scale;
  H.eegfs__Hz        = me.data.EEGfs__hz;
  H.setChannelLabel     = @() set(ax,'YTicklabel',me.getChannelLabel(flipud(plotorder)));
  H.setViewableChannels = @(ch) ylim(ax, eeg_scale*[(ch-2) 0.8]);
  ax.UserData           = H;
end

function colorlines(lines, cmap)
  for ii = 1:numel(lines)
    lines(ii).Color = cmap(ii,:);
  end
end