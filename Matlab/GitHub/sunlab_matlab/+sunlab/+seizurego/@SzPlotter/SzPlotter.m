classdef SzPlotter < sunlab.seizurego.TDTPlotter
    
  properties (Constant)
    EEGID = {'EEG','EEG2','EEG3','EEG4','EEG5','EEG6','EEG7','EEG8','EEG9','EEG10','EEG11','EEG12','EEG13','EEG14'};
  end
  
  properties (SetAccess = protected)
  end
  
  properties
%     cmap
    markers
    custom_markers
    mode string = "";
  end  
  
  methods
  
    H = plotCustomMarkers(me, axs, linespecs);
    
    function me = SzPlotter(szdat, varargin)
      if istable(szdat), szdat = table2struct(szdat); end
      
      % Process szdat for special mode plotting: CommonModeRemoval, PCA
      if numel(varargin)
        [szdat, mode] = sunlab.seizurego.SzPlotter.specialMode(szdat, varargin{:});
      else
        mode = "";
      end
      
      if ~isfield(szdat,'nChan')
        szdat.nChan = 1;
      end
      me = me@sunlab.seizurego.TDTPlotter(szdat.nChan);
      me.data = szdat;
      me.toffset = me.data.EEG_timestamp(1);
      me.mode = mode;
      
      if me.mode == "CommonModeRemoval"
        me.chlabel.label(end)  = "~";
        me.chlabel.cmap(end,:) = [0.9 0.9 0.9];
      end
      
      % LEGACY FIX: Older data don't have PHOTOMsetup
      if ~isfield(szdat,'PHOTOMsetup')
        szdat.PHOTOMsetup(5) = isfield(szdat,'PHOTOM_GCa') && ...
                               mean(szdat.PHOTOM_GCa.PHOTOM_raw) > 1;
        szdat.PHOTOMsetup(9) = isfield(szdat,'PHOTOM_RCa') && ...
                               mean(szdat.PHOTOM_RCa.PHOTOM_raw) > 1;        
      end
      
      me.is_multichan = me.data.nChan > 1;
      me.has_raweeg   = isfieldT(szdat,'EEG') && isfieldT(szdat.EEG,'EEG_raw');
      me.has_pulse    = isfield(szdat,'Pulse');
      me.has_hfo      = isfield(szdat,'HFOlist');
      me.has_gcamp(1) = isfield(szdat,'PHOTOM_GCa') && ...
                        mean(szdat.PHOTOM_GCa.PHOTOM_raw) > 1;
      me.has_rcamp(1) = isfield(szdat,'PHOTOM_RCa') && ...
                        mean(szdat.PHOTOM_RCa.PHOTOM_raw) > 1;
      me.has_gcamp(2) = isfield(szdat,'PHOTOM_GCa2') && ...
                        mean(szdat.PHOTOM_GCa2.PHOTOM_raw) > 1;
      me.has_rcamp(2) = isfield(szdat,'PHOTOM_RCa2') && ...
                        mean(szdat.PHOTOM_RCa2.PHOTOM_raw) > 1;
      me.has_photom   = any(me.has_gcamp) || any(me.has_rcamp);
      
      PHOTOM_CHLABEL  = ["GCa","RCa","GCa2","RCa1"];
      chmask = [me.has_gcamp(1), me.has_rcamp(1), me.has_gcamp(2), me.has_rcamp(2)];
      if me.has_photom
        me.setChannelLabel(PHOTOM_CHLABEL(chmask),PHOTOM_CHLABEL(chmask));
      end
      
      me.zscale = ones(1,me.data.nChan);
      cell0 = cell(1,me.data.nChan);
      me.spectro    = struct('base',{cell0});
      me.hfohist    = struct('base',{cell0});
      me.markers    = struct('szdur',[],'paroxmark',[],'behavmark',[],'genmark',[], ...
        'paroxline',[],'behavline',[],'genline',[],'startline',[],'endline',[]);
      me.custom_markers = containers.Map();

%       me.setDefaultCMAP();
    end
       
    function updateMarker(me, markerid, value)
      switch markerid
        case 'paroxysmal'
          me.updateMarker_('paroxmark', value);
          me.updateXLine_ ('paroxline', value);
        case 'behavior'
          me.updateMarker_('behavmark', value);
          me.updateXLine_ ('behavline', value);
        case 'begen'
          me.updateMarker_('genmark', value);
          me.updateXLine_ ('genline', value);
        case 'starttime'
          me.updateXLine_ ('startline', value);
          me.updateDurationLine(value,[]);
        case 'endtime'
          me.updateXLine_ ('endline',   value);
          me.updateDurationLine([],value);
      end
    end

    function showMarker(me, markerid, show)
      if isempty(markerid)
        % All markers
        marker_names = {'paroxmark','behavmark','genmark'};
        line_names   = {'paroxline','behavline','genline','startline','endline'};
        me.showMarker_(marker_names, show);
        me.showXLine_ (line_names, show);
        me.showDurationLine(show);
      else
        switch markerid
          case 'paroxysmal'
            me.showMarker_('paroxmark', show);
            me.showXLine_ ('paroxline', show);
          case 'behavior'
            me.showMarker_('behavmark', show);
            me.showXLine_ ('behavline', show);
          case 'begen'
            me.showMarker_('begenmark', show);
            me.showXLine_ ('begenline', show);
          case 'starttime'
            me.showXLine_ ('startline', show);
            me.showDurationLine(show);
          case 'endtime'
            me.showXLine_ ('endline',   show);
            me.showDurationLine(show);          
        end
      end
    end
    

    function H = plotStim(me, axs)
      if isempty(me.data), H = []; return; end    
      
      % Create stim vector
      fs = me.data.EEGfs__hz;
      plotdur = size(me.data.EEG.EEG_filt,2)/fs;
      nsamp = ceil(plotdur * fs);
      tt = (0:(nsamp-1)) / fs;
      tt = tt + me.data.EEG_timestamp(1);
      stim = zeros(3,numel(tt));
      if isfield(me.data,'Burst')
        Brst  = me.data.Burst;
        Bon   = Brst.onset  - me.data.EEG_timestamp(1);
        Boff  = Brst.offset - me.data.EEG_timestamp(1);
        Bon   = round(Bon  * fs) + 1;
        Boff  = round(Boff * fs);
        Bmask = Bon >= 1 & Boff <= nsamp;
        Bon   = Bon(Bmask);
        Boff  = Boff(Bmask);
        Bon   = max(Bon, 1);
        Boff  = min(Boff, nsamp);
        for ii = 1:numel(Bon)
          stim(1,Bon(ii):Boff(ii)) = 100;
        end
      elseif me.has_pulse
        Bon   = me.data.Pulse.onset(1)    - me.data.EEG_timestamp(1);
        Boff  = me.data.Pulse.offset(end) - me.data.EEG_timestamp(1);
        Bon   = round(Bon  * fs) + 1;
        Boff  = round(Boff * fs);
        Bmask = Bon >= 1 & Boff <= nsamp;
        Bon   = Bon(Bmask);
        Boff  = Boff(Bmask);
        Bon   = max(Bon, 1);
        Boff  = min(Boff, nsamp);
        stim(1,Bon:Boff) = 100;
      end      
      
      if me.has_pulse
        Pon   = me.data.Pulse.onset  - me.data.EEG_timestamp(1);
        Poff  = me.data.Pulse.offset  - me.data.EEG_timestamp(1);
        Pon   = round(Pon  * fs) + 1;
        Poff  = round(Poff * fs);
        Pmask = Pon >= 1 & Poff <= nsamp;
        Pon   = Pon(Pmask);
        Poff  = Poff(Pmask);
        Pon   = max(Pon, 1);
        Poff  = min(Poff, nsamp);
        for ii = 1:numel(Pon)
          stim(3,Pon(ii):Poff(ii)) = 100;
        end

        if isfield(me.data.Pulse,'voltage')
          Pstim  = me.data.Pulse.voltage(Pmask) * 10;            
          for ii = 1:numel(Pon)-1
            stim(2,Pon(ii):Pon(ii+1)) = Pstim(ii);
          end            
        end
        stim(2:end,stim(1,:)==0) = 0;

      end
      
      for ax = axs(:)'
        
        % Plotting commands can mess with our axis appearance
        axcfg = me.saveAxAppearance(ax);      

        H.stim = imagesc(ax, tt, 1:3, stim, [0 100]);

        % Finalize axis
        tticks = unique(round(tt/300))*300;  % every 5 minutes
        set(ax, 'XTick', tticks, 'YTick', [], 'Box', 'off');
        colormap(ax, flipud(gray))      
        H.trange = tt([1 end]);

        me.restoreAxAppearance(ax, axcfg);      
        if strcmp(axcfg.XTickLabelMode,'manual') && isempty(axcfg.XTickLabel)
          ax.XTickLabel = {};
        else
          ax.XAxis.Exponent = 0;
          xtickformat(ax,'%g');
        end
  %       ax.FontSize = FontSize;

        ax.UserData = H;
      end
    end
    
    function showCustomMarkers(me, labels, label_orientation)
      
      if ~exist('label_orientation','var')
        label_orientation = "aligned";
      end
      switch label_orientation
        case "horizontal"
          label_orientation = 'horizontal';
          label_text = 'key';
        case "vertical"
          label_orientation = 'aligned';
          label_text = 'key';
        otherwise
          label_orientation = 'aligned';
          label_text = '';
      end
      
      if ~exist('labels','var')
        %show all
        ll = values(me.custom_markers);
        ll = cat(2, ll{:});
        [ll.Visible] = deal('on');
        [ll.LabelOrientation] = deal(label_orientation);
        if isempty(label_text)
          [ll.Label] = deal('');
        else
          labels = arrayfun(@(x) x.UserData.Label, ll, 'UniformOutput', false);
          [ll.Label] = deal(labels{:});
        end
      else
        %show specified labels
        if ~iscell(labels), labels = {labels}; end
        allkeys = me.custom_markers.keys();
        for ii = 1:numel(labels)
          if endsWith(labels{ii},'*')
            keys_ = startsWith(allkeys, labels{ii}(1:end-1));
            ll    = me.custom_markers.values();
            ll    = ll(keys_);
            ll    = cat(2, ll{:});
            [ll.Visible] = deal('on');
            [ll.LabelOrientation] = deal(label_orientation);
            if isempty(label_text)
              [ll.Label] = deal('');
            else
              labels = arrayfun(@(x) x.UserData.Label, ll, 'UniformOutput', false);
              [ll.Label] = deal(labels{:});
            end
          elseif ismember(labels{ii},allkeys)
            ll = me.custom_markers(labels{ii});
            [ll.Visible] = deal('on');            
            [ll.LabelOrientation] = deal(label_orientation);
            if isempty(label_text)
              [ll.Label] = deal('');
            else
              [ll.Label] = deal(labels{ii});
            end            
          end
        end
      end
    end

    function hideCustomMarkers(me, labels)
      if ~exist('labels','var') || isempty(labels)
        %hide all
        ll = values(me.custom_markers);
        ll = cat(2, ll{:});
        [ll.Visible] = deal('off');
      else
        %hide specified labels
        if ~iscell(labels), labels = {labels}; end
        allkeys = me.custom_markers.keys();
        for ii = 1:numel(labels)
          if endsWith(labels{ii},'*')
            keys_ = startsWith(allkeys, labels{ii}(1:end-1));
            ll    = me.custom_markers.values();
            ll    = ll(keys_);
            ll    = cat(2, ll{:});
            [ll.Visible] = deal('off');
          elseif ismember(labels{ii},allkeys)
            ll    = me.custom_markers(labels{ii});
            [ll.Visible] = deal('off');            
          end
        end
      end
    end
    
    function highlightCustomMarkers(me, labels)
      
      % HIGHLIGHT
      %   - double line thickness
      %   - Alpha = 1
      %   - Bold labels

      % Reset all lines to original settings
      ll = values(me.custom_markers);
      ll = cat(2, ll{:});
      if ~isempty(ll)
        lwidth = arrayfun(@(x) x.UserData.LineWidth, ll, 'UniformOutput', false);
        lalpha = arrayfun(@(x) x.UserData.Alpha,     ll, 'UniformOutput', false);
        [ll.LineWidth]  = deal(lwidth{:});
        [ll.Alpha]      = deal(lalpha{:});
        [ll.FontWeight] = deal('normal');
      end
      
      % Highlight selected lines
      if exist('labels','var') && ~isempty(labels)
        %hide specified labels
        if ~iscell(labels), labels = {labels}; end
        allkeys = me.custom_markers.keys();
        for ii = 1:numel(labels)
          if endsWith(labels{ii},'*')
            keys_ = startsWith(allkeys, labels{ii}(1:end-1));
            ll    = me.custom_markers.values();
            ll    = ll(keys_);
            ll    = cat(2, ll{:});
            lwidth = arrayfun(@(x) 2*x.UserData.LineWidth, ll, 'UniformOutput', false);
            [ll.LineWidth]  = deal(lwidth{:});
            [ll.Alpha]      = deal(1);
            [ll.FontWeight] = deal('bold');
          elseif ismember(labels{ii},allkeys)
            ll    = me.custom_markers(labels{ii});
            lwidth = arrayfun(@(x) 2*x.UserData.LineWidth, ll, 'UniformOutput', false);
            [ll.LineWidth]  = deal(lwidth{:});
            [ll.Alpha]      = deal(1);
            [ll.FontWeight] = deal('bold');
          end
        end
      end
    end
    
    function updateCustomMarkerX(me, markerid, value)
      if me.custom_markers.isKey(markerid)
        ll = me.custom_markers(markerid);
        [ll.Value] = deal(value);
      end
    end

    function updateCustomMarkerProp(me, markerid, prop, value)
      if me.custom_markers.isKey(markerid)
        ll = me.custom_markers(markerid);
        [ll.(prop)] = deal(value);
      end
    end
    
    function updateCustomMarkerID(me, oldid, newid)
      if me.custom_markers.isKey(oldid)        
        ll = me.custom_markers(oldid);
        me.custom_markers.remove(oldid);
        [ll.Label] = deal(newid);
        me.custom_markers(newid) = ll;
      end
    end

    function addCustomMarker(me, axs, linespecs)
            
      for xx = 1:numel(axs)
      
        % Find Tag
        tagidx = find(strcmp(linespecs,'Label'));
        if isempty(tagidx)
          tagname = 'unnamed_';
        else
          tagname = linespecs{tagidx+1};
        end

        % Plot
        val = linespecs{1};
        if isnan(val) || isinf(val), val = -300; end
        hh(xx) = xline(axs(xx), val, linespecs{2:end});
        hh(xx).UserData = struct(linespecs{2:end});
        hh(xx).UserData.Value     = val;
        hh(xx).UserData.Visible   = val > 0;
        hh(xx).UserData.LineWidth = hh(xx).LineWidth;
        hh(xx).UserData.Alpha     = hh(xx).Alpha;
        hh(xx).UserData.Label     = hh(xx).Label;

      end

      % Add to existing list
      if isKey(me.custom_markers,tagname)
        me.custom_markers(tagname) = [me.custom_markers(tagname), hh];
      else
        me.custom_markers(tagname) = hh;
      end      
      
    end
    
    function deleteCustomMarker(me, markerids)
      if me.custom_markers.isKey(markerids)        
        ll = me.custom_markers(markerids);
        me.custom_markers.remove(markerids);
        delete(ll);
      end                  
    end
    
  end
  
  methods (Access = protected)
    
    function eeg = getBaseEEG(me, chan, cfg)
      if any(chan < 0) || any(chan > me.data.nChan)
        eeg = []; 
        return; 
      elseif chan == 0
        chan = 1:me.data.nChan;
      end

      eeg = cellfun(@(x) me.data.(x), me.EEGID(chan), 'UniformOutput', false);
      eeg = cat(1, eeg{:});

      % Show PCs with the correct sign
      if me.mode == "PCA"
        pcsign = arrayfun(@(x,y) sign(me.data.PCAcoeff(y,x)), chan(:), me.chlabel.plotorder(chan));
        eeg{:,:} = eeg{:,:} .* pcsign;
      end

      eeg.zscale(:) = 1;
      if numel(chan) > 1
        me.zscale     = std(eeg.EEG_filt(:));
        eeg.zscale(:) = me.zscale;
        eeg.EEG_filt  = normalize(eeg.EEG_filt','center','mean','scale',me.zscale)';
        if me.has_raweeg
          eeg.EEG_raw = normalize(eeg.EEG_raw','center','median','scale',me.zscale)';
        end
      end      
    end
    

    function photom = getPhotom(me, source)
      photom = cell(size(source));
      for ss = 1:numel(source)
        switch source(ss)
          case "GCaMP"
            photom{ss} = me.data.PHOTOM_GCa;
          case "RCaMP"
            photom{ss} = me.data.PHOTOM_RCa;          
          case "GCaMP2"
            photom{ss} = me.data.PHOTOM_GCa2;
          case "RCaMP2"
            photom{ss} = me.data.PHOTOM_RCa2;
          otherwise
            photom{ss} = [];
        end      
      end
      
      photom = cat(1, photom{:});
      photom.Properties.RowNames = source;      
    end

    function spectro = getBaseSpectro(me, chan, scfg)
      if any(chan < 0) || any(chan > me.data.nChan)
        spectro = []; 
        return;
      elseif chan == 0
        chan = 1:me.data.nChan;
      end
         
%       tic
      for cc = 1:numel(chan)
        if isempty(me.spectro.base{chan(cc)}) || scfg.getnew
          me.spectro.base{chan(cc)} = me.getSpectro(me.data.(me.EEGID{cc}).EEG_filt, me.data.EEGfs__hz, scfg);
          spectroT = me.spectro.base{chan(cc)}.spectroT;  % keep as double
          me.spectro.base{chan(cc)} = structfun(@single, me.spectro.base{chan(cc)}, 'UniformOutput', false);
          me.spectro.base{chan(cc)}.spectroT = spectroT;
        end
      end
%       toc
      
      if numel(chan) > 1
        spectro = me.spectro.base{1};
        spectro.spectroP = cellfun(@(x) x.spectroP, me.spectro.base(chan), 'UniformOutput', false);
%         spectro.Pfrip    = cellfun(@(x) x.Pfrip,    me.spectro.base(chan), 'UniformOutput', false);
%         spectro.Pripp    = cellfun(@(x) x.Pripp,    me.spectro.base(chan), 'UniformOutput', false);
%         spectro.Pbeta    = cellfun(@(x) x.Pbeta,    me.spectro.base(chan), 'UniformOutput', false);
%         spectro.Ptheta   = cellfun(@(x) x.Ptheta,   me.spectro.base(chan), 'UniformOutput', false);
        spectro.spectroP = cat(3, spectro.spectroP{:});
%         spectro.Pfrip    = cat(1, spectro.Pfrip{:});
%         spectro.Pripp    = cat(1, spectro.Pripp{:});
%         spectro.Pbeta    = cat(1, spectro.Pbeta{:});
%         spectro.Ptheta   = cat(1, spectro.Ptheta{:});
      else        
        spectro = me.spectro.base{chan};
      end
      
%       % Regularize
%       spectro.rms   = mean(10.^(spectro.spectroP/10),1);
%       spectro.rms0  = mean(spectro.rms,2);
%       spectro.spectroP = spectro.spectroP - 10*log10((spectro.rms + spectro.rms0)/2);
    end
    

    function pulsogram = getPulso(me, chan, scfg)
      % scfg.pulso_mode = "stim" or "findpeaks"      
      % scfg.smooth__sec
      % scfg.findpeaks_bandpass__hz
      % scfg.findpeaks_ch
      % scfg.snip_offset
      
      if ~isfield(scfg,'pulso_mode'), scfg.pulso_mode = "stim"; end
      
      if any(chan < 0) || any(chan > me.data.nChan)
        pulsogram = {}; 
        return;
      elseif chan == 0
        chan = 1:me.data.nChan;
      end
        
      % Recalculate every time
      eegdat = struct();
      eegdat.fs = me.data.EEGfs__hz;
      eegdat.data = cell(numel(chan),1);
      for cc = 1:numel(chan)
        eegdat.data{cc} = me.data.(me.EEGID{cc}).EEG_filt;
      end
      eegdat.data = cat(1, eegdat.data{:});
      
      % Show PCs with the correct sign
      if me.mode == "PCA"
        pcsign = arrayfun(@(x,y) sign(me.data.PCAcoeff(y,x)), chan(:), me.chlabel.plotorder(chan));
        eegdat.data = eegdat.data .* pcsign;
      end
      
      smooth_span = 0;
      if scfg.pulso_mode == "stim"
        if ~isfield(me.data,'Pulse'), pulsogram = {}; return; end
        pulseon = me.data.Pulse.onset - me.data.EEG_timestamp(1);
        pulsogram = sunlab.pulso.pulsogram(eegdat,pulseon,110);

        % smooth data
        if isfield(scfg,'smooth__sec') && scfg.smooth__sec > 0        
          smooth_span = round(scfg.smooth__sec / median(diff(pulseon)));
          smooth_span = 2*floor(smooth_span/2) + 1;  % make odd
        end
        
      elseif scfg.pulso_mode == "findpeaks"
        pulsogram = sunlab.pulso.pulsogram_findpeaks(eegdat,scfg.findpeaks_ch,scfg.findpeaks_bandpass__hz,110,scfg.snip_offset__ms);
        % pulsogram = sunlab.pulso.pulsogram_findpeaks2(eegdat);

        % smooth data
        if isfield(scfg,'smooth__sec') && scfg.smooth__sec > 0        
          smooth_span = 5;
        end
        
      else
        return;
      end

      if iscell(pulsogram)
        for ii = 1:numel(pulsogram)
          if smooth_span > 0
            pulsogram{ii}.psnip = smoothdata(pulsogram{ii}.psnip, 2, 'sgolay', smooth_span);
          end
          pulsogram{ii}.pulseOn__sec = pulsogram{ii}.pulseOn__sec + me.data.EEG_timestamp(1);
        end             
      else
        if smooth_span > 0
          if ndims(pulsogram.psnip) == 3
            pulsogram.psnip = smoothdata(pulsogram.psnip, 3, 'sgolay', smooth_span);
          else
            pulsogram.psnip = smoothdata(pulsogram.psnip, 2, 'sgolay', smooth_span);
          end
        end     
        pulsogram.pulseOn__sec = pulsogram.pulseOn__sec + me.data.EEG_timestamp(1);
      end
     
      
%       % Regularize
%       pulsogram.rms       = mean(pulsogram.psnip.^2,2);
%       pulsogram.rms_stim  = mean(pulsogram.rms(:,:,pulsogram.stim),3);
%       pulsogram.psnip     = pulsogram.psnip ./ sqrt((pulsogram.rms + pulsogram.rms_stim)/2);
    end
    
    function hfohist = getBaseHFOHist(me, chan, hcfg)
      if ~me.has_hfo, hfohist = []; return; end
      if isempty(me.hfohist.base) || isempty(me.hfohist.base{chan})
        me.hfohist.base{chan} = me.getHFOHist(me.data.HFOlist, hcfg);
      end
      hfohist = me.hfohist.base{chan};      
    end

    
  end
  
  % In separate files
  methods (Access = protected)
    
    H = plotSingleEEG(me, ax, eegbase, eegrmstim, chan);

    H = plotSingleSpectro(me, ax, eegbase, eegrmstim, cfg);

    H = plotSinglePulso(me, ax, pulsogram, cfg);
    
    H = plotSinglePowerRanges(me, ax, sbase, id, cfg);
    
    H = plotSingleHFOHist(me, ax, hfobase, hformstim)

    H = plotSinglePhotm(me, ax, photom)
    
    H = plotMultiEEG(me, ax, eegbase, eegrmstim, chan);

    H = plotMultiSpectro(me, ax, eegbase, eegrmstim, cfg);

    H = plotMultiPulso(me, ax, pulsogram, cfg);
    
    H = plotMultiPowerRanges(me, ax, sbase, id, cfg);
    
    H = plotMultiHFOHist(me, ax, hfobase, hformstim)

    H = plotMultiPhotm(me, ax, photom)

    
    H = plotMarkers(me, ax, yoff, yl, visible);

% %     H = plotMarkerLines(me, ax, yl, yoff)

    H = plotPulses(me, ax);

  end
  
  methods (Static)
    
    function [szdat, mode] = specialMode(szdat, mode, varargin)
      
      mode = string(mode);
      switch mode
        case "CommonModeRemoval"
          szdat = sunlab.seizurego.SzPlotter.process_CommonModeRemoval(szdat);
          
        case "PCA"
          szdat = sunlab.seizurego.SzPlotter.process_PCA(szdat);
      end
      
      
    end
    
    function szdat = process_CommonModeRemoval(szdat)

      % common-mode signal removal
      EEG_FIELDS = {'EEG','EEG2','EEG3','EEG4','EEG5','EEG6','EEG7','EEG8','EEG9','EEG10','EEG11','EEG12'};
      eegfields = intersect(EEG_FIELDS, fieldnames(szdat), 'stable');

      EEG_SRC = {'EEG_filt','EEG_raw'};
      
      cleanCh = ['EEG',num2str(szdat.nChan+1)];

      % Consider only the first 4 channels for a 6ch implant
      rmcfg = struct();
      if szdat.nChan == 6
        rmcfg.SignalChans = 1:4;
      end

      % Consider only the stim period if stim exists
      ts   = szdat.EEG_timestamp;
      stim = zeros(size(ts));
      if isfield(szdat,'Burst')
        for ss = 1:numel(szdat.Burst.onset)
          stim(ts >= szdat.Burst.onset(ss) & ts <= szdat.Burst.offset(ss)) = 1;
        end    
        rmcfg.SampleWeights = stim + eps;
      end      

      for rr = 1:numel(EEG_SRC)
        if ~isfieldT(szdat,'EEG') || ~isfieldT(szdat.EEG,EEG_SRC{rr}), continue; end
        
        eegdat = cellfun(@(x) szdat.(x).(EEG_SRC{rr}), eegfields, 'UniformOutput', false);
        eegdat = cat(1, eegdat{:});
  
        % Remove common signal
        [cleandat, rmstruct] = sunlab.eeg.remove_common_signal(eegdat, rmcfg);
  
        % Update szdat
        for ff = 1:numel(eegfields)
          szdat.(eegfields{ff}).([EEG_SRC{rr},'0']) = szdat.(eegfields{ff}).(EEG_SRC{rr});
          szdat.(eegfields{ff}).(EEG_SRC{rr}) = cleandat(ff,:);
        end

        if ~isfieldT(szdat,cleanCh)
          szdat.(cleanCh) = szdat.EEG;
        end
        szdat.(cleanCh).([EEG_SRC{rr},'0']) = nan*szdat.(cleanCh).(EEG_SRC{rr});
        szdat.(cleanCh).(EEG_SRC{rr}) = rmstruct.CommonSig;
        
      end

      if isfield(szdat,cleanCh)
        szdat.nChan = szdat.nChan + 1;
      end
        
    end
    
    function szdat = process_PCA(szdat)
      % common-mode signal removal
      EEG_FIELDS = {'EEG','EEG2','EEG3','EEG4','EEG5','EEG6','EEG7','EEG8','EEG9','EEG10','EEG11','EEG12'};
      eegfields = intersect(EEG_FIELDS, fieldnames(szdat), 'stable');

      EEG_SRC = {'EEG_filt','EEG_raw'};
      
      for rr = 1:numel(EEG_SRC)
        if ~isfieldT(szdat,'EEG') || ~isfieldT(szdat.EEG,EEG_SRC{rr}), continue; end

        eegdat = cellfun(@(x) szdat.(x).(EEG_SRC{rr}), eegfields, 'UniformOutput', false);
        eegdat = cat(1, eegdat{:});
  
        % Remove common signal
        [~, rmstruct] = sunlab.eeg.remove_common_signal(eegdat);
        
        % % Varimax rotation: need more redundant channels, otherwise just reversing the PCA
        % [rCoeff, rT] = rotatefactors(rmstruct.COEFF);
        % rmstruct.COEFF = rCoeff;
        % rmstruct.SCORE = rmstruct.SCORE * rT;

        if strcmp(EEG_SRC{rr},'EEG_filt')
          szdat.PCAcoeff = rmstruct.COEFF;
        end
  
        % Update szdat
        for ff = 1:numel(eegfields)
          szdat.(eegfields{ff}).(EEG_SRC{rr}) = rmstruct.SCORE(:,ff)';
        end        
      end
    end    
    
  end
  
end