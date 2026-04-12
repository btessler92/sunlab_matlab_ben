function HH = plotMultiEEG(me, axs, eegbase, cfgs)

  HH = cell(size(axs));
  if isempty(eegbase)
    for aa = 1:numel(axs)
      cla(axs(aa));
      axs(aa).UserData  = [];    
      HH{aa}.eeglines   = {};  
      HH{aa}.gcamp      = [];
      HH{aa}.rcamp      = [];
      HH{aa}.markers    = [];
    end
    return;
  end

  % Set up EEG
  [nchan,nsamp] = size(eegbase.EEG_filt);
  chanid = arrayfun(@(x) "Ch"+num2str(x), nchan:-1:1);
  
  BASE_SCALE = 1 / 24;
  eeg_scale  = BASE_SCALE / eegbase.eeg_scaler;
  eeg_offset = -(0:(nchan-1))';

  [~,chtable] = me.getChannelLabel(1:nchan);
  [~,plotorder] = sortrows(chtable,'plotorder');  
  eegbase.EEG_filt = eegbase.EEG_filt(plotorder,:)' *eeg_scale + eeg_offset';

  fs = me.data.streams.EEG.fs;
  tt = (0:(nsamp-1)) / fs;
  tt = tt + me.data.time_ranges(1);
  tticks = unique(round([tt tt(1)+300]/300))*300;  % every 5 minutes, at list 2 ticks
  
  % Allow multiple plots
  eeg_scale  = eeg_scale / 1e6;
  for aa = 1:numel(axs)
        
    ax = axs(aa);
    cfg = cfgs(aa);
    if ~isfield(cfg,'plot_orgdata')
      cfg.plot_orgdata = false;
    end
      
    % Plot Filt_eeg
    cla(ax);
    H.eeglines = plotBig(tt,eegbase.EEG_filt,'axes',ax,'obj',true);
    hold(ax,'on');
    colorlines(H.eeglines.h_and_l.h_line{1}, chtable.cmap);
  
    for cc = 1:numel(H.eeglines.h_and_l.h_line{1})
      ll = H.eeglines.h_and_l.h_line{1}(cc);
      ll.DataTipTemplate.DataTipRows(1).Label = 'Time (s)';    
      ll.DataTipTemplate.DataTipRows(2).Label = 'uV';
      ll.DataTipTemplate.DataTipRows(2).Value = @(x,y) (y-eeg_offset(cc))/eeg_scale;    
      if contains(chtable.label(cc), "~")  % common noise
        uistack(ll,'bottom');
      end
    end
    
    % Plot photometry
    H.photom              = struct();
    H.photom.chanid       = strings(0);
    H.photom.offset       = [];
    H.photom.scale        = [];
    H.photom.plot         = {};
    H.photom.plot_org     = {};
    
    PHM_IDs = ["PHM_GCa", "PHM_GCa2", "PHM_RCa", "PHM_RCa2"];
    PH_THRESHOLD = 10;
    extrachan = 0;
    for pp = 1:numel(PHM_IDs)
      if ~isfield(eegbase,PHM_IDs(pp)), continue; end
      
      idx  = extrachan + 1;
      phid = extractAfter(PHM_IDs(pp),"PHM_");
      H.photom.chanid(idx) = phid;
      H.photom.offset(idx) = -(nchan+extrachan);
      H.photom.scale(idx) = BASE_SCALE / eegbase.ph_scaler;
  
      if mean(eegbase.(PHM_IDs(pp)).F) < PH_THRESHOLD
        H.photom.scale(idx) = H.photom.scale(idx) / 30;
      end
      
      phdata = eegbase.(PHM_IDs(pp)).log_dF * H.photom.scale (idx) + H.photom.offset(idx);    
      H.photom.plot{idx} = plotBig( ...
        eegbase.(PHM_IDs(pp)).ts__sec + me.data.time_ranges(1), phdata(1,:), ...
        'axes',ax,'obj',true, 'Color', me.cmap.(lower(phid)), 'LineWidth', 2);    
      uistack(H.photom.plot{idx}.h_and_l.h_line{1}, 'bottom')
      
      if cfg.plot_orgdata && size(phdata,1) >= 2
        H.photom.plot_org{idx} = plotBig( ...
          eegbase.(PHM_IDs(pp)).ts__sec + me.data.time_ranges(1), phdata(2,:), ...
          'axes',ax,'obj',true, 'Color', me.cmap.(lower(phid)).^3, 'Visible', 'off');    
        uistack(H.photom.plot_org{idx}.h_and_l.h_line{1}, 'bottom')
      else
        H.photom.plot_org{idx} = {};
      end
      extrachan = extrachan + 1;    
    end
    H.photom = struct2table(structfun(@(x) x', H.photom, 'UniformOutput', false));
    H.photom.Properties.RowNames = H.photom.chanid;
    
    for cc = 1:height(H.photom)
      H.photom.scale(cc) = H.photom.scale(cc) / 1e2;
      ll = H.photom.plot{cc}.h_and_l.h_line{1};
      ll.DataTipTemplate.DataTipRows(1).Label = 'Time (s)';    
      ll.DataTipTemplate.DataTipRows(2).Label = 'dB';
      ll.DataTipTemplate.DataTipRows(2).Value = @(x,y) (y-H.photom.offset(cc))/H.photom.scale(cc);    
  
      if ~isempty(H.photom.plot_org{cc})
        ll = H.photom.plot_org{cc}.h_and_l.h_line{1};
        ll.DataTipTemplate.DataTipRows(1).Label = 'Time (s)';    
        ll.DataTipTemplate.DataTipRows(2).Label = 'dB';
        ll.DataTipTemplate.DataTipRows(2).Value = @(x,y) (y-H.photom.offset(cc))/H.photom.scale(cc);    
      end   
    end  
  

    % Finalize axis set up
    chanid_  = [flipud(H.photom.chanid)', chanid];
    ytick    = [flipud(H.photom.offset)', fliplr(eeg_offset')];
    yl       = eeg_offset([end 1]);
    yl       = yl(:)' + [-1 0.8];
    yl(1)    = max(yl(1) - extrachan, -16);
    
    chanlabel = me.getChannelLabel(chanid_);
    if isfield(cfg,'XLim')
      xl = cfg.XLim;
      xl(2) = min(tt(end),xl(2));
      set(ax,'XTick',tticks,'XLim',xl,'YLim',yl,'YTick',ytick,'YTickLabel',chanlabel);   
    else
      set(ax,'XTick',tticks,'YLim',yl,'YTick',ytick,'YTickLabel',chanlabel);      
    end
  
    H.markers   = me.plotMarkerLines(ax, ylim(ax));
    H.ch_offset = eeg_offset;
    H.ch_scale  = eeg_scale * ones(size(eeg_offset));
    H.chanid    = chanid_;  
    H.setChannelLabel = @() set(ax,'YTicklabel',me.getChannelLabel(chanid_));
    H.eegbase_cfg = cfg.eegbase_cfg;
    H.eegfs__Hz   = me.data.streams.EEG.fs;
    
    ax.UserData = H;  
    HH{aa} = H;

  end
end

function colorlines(lines, cmap)
  for ii = 1:numel(lines)
    lines(ii).Color = cmap(ii,:);
  end
end