classdef RecPlotter < sunlab.seizurego.TDTPlotter
  
  properties (SetAccess = protected)
    has_burst;
    stim_stream;
  end
  
  properties
    markers
  end  
  
  methods
    
    function me = RecPlotter(tdtdat)
      % Find EEG ID
      sfields = sort(fieldnames(tdtdat.streams));
      eegid   = sfields(startsWith(sfields,'EEG'));
      if isempty(eegid)
        % Create fake one
        tdtdat.streams.EEG = struct();
        tdtdat.streams.EEG.data = 1;
        tdtdat.streams.EEG.fs   = nan;
        nchan = 1;
        eegid = 'EEG';
      else
        eegid = eegid{1};
        nchan = size(tdtdat.streams.(eegid).data,1);
      end
            
      me = me@sunlab.seizurego.TDTPlotter(nchan);
      me.data = tdtdat;   
      me.toffset = tdtdat.time_ranges(1);
      
      % Stim
      me.has_burst = isfield(tdtdat.epocs,'Brst');
      me.has_pulse = isfield(tdtdat.epocs,'Pls_');

      % FIXME: Hack - New probing pulse, merge with Pls_ for display
      % replaces Pls_ is there is none
      if isfield(tdtdat.epocs,'Prb_') && ~me.has_pulse
        me.data.epocs.Pls_ = tdtdat.epocs.Prb_;
        me.has_pulse = true;
      end

      % Identify stim stream      
      me.stim_stream = [];      
      if isfield(tdtdat.streams,'Wav1')
        me.stim_stream = 'Wav1';
      else
        luxmask = startsWith(sfields,'Lux');
        if any(luxmask)
          me.stim_stream = sfields(luxmask);
          me.stim_stream = me.stim_stream{1};
        end
      end      
      
      % Photometry
      gcamp = sfields(startsWith(sfields,'GC'))';
      rcamp = sfields(startsWith(sfields,'RC'))'; 
      me.has_gcamp  = cellfun(@(x) ~isempty(tdtdat.streams.(x).data), gcamp);
      me.has_rcamp  = cellfun(@(x) ~isempty(tdtdat.streams.(x).data), rcamp);
      if isempty(me.has_gcamp), me.has_gcamp = false; end
      if isempty(me.has_rcamp), me.has_rcamp = false; end
      me.has_photom = any(me.has_gcamp) || any(me.has_rcamp); 
      
      % Dual-hemisphere photometry hacks
      if numel(me.has_gcamp) == 2 && numel(me.has_rcamp) == 1
        if contains(rcamp{1},'2')
          me.has_rcamp = [false, true];
          rcamp{2} = rcamp{1};
        end
      end
      if numel(me.has_rcamp) == 2 && numel(me.has_gcamp) == 1
        if contains(gcamp{1},'2')
          me.has_gcamp = [false, true];
        end
      end
      
      % Unify stream field names
      rmF = {};
      me.data.streams.EEG = tdtdat.streams.(eegid);
      if ~strcmp(eegid,'EEG')
        rmF = {eegid};
      end

      % Identify Raw EEG
      rawid = sfields(startsWith(sfields,'Raw'));
      me.has_raweeg = ~isempty(rawid);
      if ~isempty(rawid)
        rawid = rawid{1};
        me.data.streams.Raw = tdtdat.streams.(rawid);
        if ~strcmp(rawid,'Raw')
          rmF = [rmF, rawid];
        end        
      end

      if me.has_gcamp(1)
        me.data.streams.GCa = tdtdat.streams.(gcamp{1});
        rmF = [rmF, gcamp{1}];
        me.setChannelLabel("GCa","GCa");
      end
      if numel(me.has_gcamp) > 1 && me.has_gcamp(2)
        if ~strcmp(gcamp{2},'GCa2')
          me.data.streams.GCa2 = tdtdat.streams.(gcamp{2});
          rmF = [rmF, gcamp{2}];
        end
        me.setChannelLabel("GCa2","GCa2");
      end
      if me.has_rcamp(1)
        me.data.streams.RCa = tdtdat.streams.(rcamp{1});
        rmF = [rmF, rcamp{1}];
        me.setChannelLabel("RCa","RCa");
      end
      if numel(me.has_rcamp) > 1 && me.has_rcamp(2)
        if ~strcmp(rcamp{2},'RCa2')
          me.data.streams.RCa2 = tdtdat.streams.(rcamp{2});
          rmF = [rmF, rcamp{2}];
        end
        me.setChannelLabel("RCa2","RCa2");
      end
      me.data.streams = rmfield(me.data.streams,rmF);  

      % Fake the eeg signal to the data length
      if isnan(me.data.streams.EEG.fs)
        recdur = structfun(@(x) size(x.data,2)/x.fs, me.data.streams);
        recdur = max(recdur);
        me.data.streams.EEG.fs   = 10;
        me.data.streams.EEG.data = zeros(1,ceil(me.data.streams.EEG.fs*recdur));
      end
      
    end
    
    function H = plotStim(me, ax, mode, show_datatip)
      if isempty(me.data), H = []; return; end    
      
      if ~exist('mode','var')
        mode = "burst";
      end
      
      if mode == "pulse"
        nrows = 2;
        fs    = 100;
        nrows_label = ["Burst On","Pulse On"];
      elseif mode == "power"
        nrows = 3;
        fs    = 100;
        nrows_label = ["Burst On","Power %","Pulse On"];
      else
        nrows = 1;
        fs    = 10;
        nrows_label = ["Burst On"];
      end
      
      % Plotting commands can mess with our axis appearance
      axcfg = me.saveAxAppearance(ax);
      
      % Create stim vector
      plotdur = size(me.data.streams.EEG.data,2)/me.data.streams.EEG.fs;
      nsamp = ceil(plotdur * fs);
      tt = (0:(nsamp-1)) / fs;
      tt = tt + me.data.time_ranges(1);
      stim = zeros(nrows,numel(tt));
      if me.has_burst
        Brst  = me.data.epocs.Brst;
        Bon   = Brst.onset  - me.data.time_ranges(1);
        Boff  = Brst.offset - me.data.time_ranges(1);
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
        Bon   = me.data.epocs.Pls_.onset(1)    - me.data.time_ranges(1);
        Boff  = me.data.epocs.Pls_.offset(end) - me.data.time_ranges(1);
        Bon   = round(Bon  * fs) + 1;
        Boff  = round(Boff * fs);
        Bmask = Bon >= 1 & Boff <= nsamp;
        Bon   = Bon(Bmask);
        Boff  = Boff(Bmask);
        Bon   = max(Bon, 1);
        Boff  = min(Boff, nsamp);
        stim(1,Bon:Boff) = 100;
      end      
      
      if (mode == "pulse" || mode == "power") && me.has_pulse
        Pon   = me.data.epocs.Pls_.onset  - me.data.time_ranges(1);
        Pon   = round(Pon  * fs) + 1;
        Pmask = Pon >= 1 & Pon <= nsamp;
        Pon   = Pon(Pmask);
        Pon   = [Pon; Boff(end)];
        for ii = 1:numel(Pon)
          stim(end,Pon(ii)) = 100;
        end

        if mode == "power" && ~isempty(me.stim_stream)
          stimfs = me.data.streams.(me.stim_stream).fs;
          PSon   = me.data.epocs.Pls_.onset  - me.data.time_ranges(1);
          PSon   = round(PSon  * stimfs) + 3;
          PSmask = PSon >= 1 & PSon <= numel(me.data.streams.(me.stim_stream).data);
%             PSon   = PSon(PSmask);
          PSon   = PSon(Pmask & PSmask);
          Pstim  = me.data.streams.(me.stim_stream).data(PSon) * 10;            
          for ii = 1:numel(PSon)
            stim(2,Pon(ii):Pon(ii+1)) = Pstim(ii);
          end            
        end
        stim(2:end,stim(1,:)==0) = 0;

      end

      % Dummy plot for datatip
      H.stim = imagesc(ax, 0, 1, nan, [0 100]);

      % Add datatip
      if exist('show_datatip','var') && show_datatip
        d = datatip(H.stim,0,0,'visible','off');
        H.stim.DataTipTemplate.DataTipRows(1).Label = 'Time (s)';
        H.stim.DataTipTemplate.DataTipRows(1).Value = @(x,y) x(1);
        H.stim.DataTipTemplate.DataTipRows(2).Label = 'Row';
        H.stim.DataTipTemplate.DataTipRows(2).Value = @(x,y) nrows_label(x(2));
        H.stim.DataTipTemplate.DataTipRows(3).Label = 'Value';
        H.stim.DataTipTemplate.DataTipRows(3).Value = 'CData';
        delete(d)
      end
      
      % Refresh with actual data
      H.stim.XData = tt;
      H.stim.YData = 1:nrows;
      H.stim.CData = stim;      
      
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
    
    function scalePhotom(me, ax, scaler)
      H = ax.UserData;
      if ~isfield(H,'photom'), return; end
      
      % Separate photometry axis
      if isstruct(H.photom)
        scalePhotom@sunlab.seizurego.TDTPlotter(me, ax, scaler);
                
      % Integrated EEG axis
      elseif istable(H.photom)
        
        for ii = 1:height(H.photom)
          if isempty(H.photom.plot{ii}), continue; end
          pscaler = scaler;
          if pscaler == 0
            pscaler =  1 / H.photom.scale(ii);
          end          
          ax.UserData.photom.scale(ii) = ax.UserData.photom.scale(ii) * pscaler;
          
          % photom data
          if ~isempty(H.photom.plot{ii})
            dat = H.photom.plot{ii}.data.y{1};
            dat = (dat - H.photom.offset(ii)) * pscaler;
            H.photom.plot{ii}.data.y{1} = dat + H.photom.offset(ii);
            H.photom.plot{ii}.h_and_l.h_line{1}.DataTipTemplate.DataTipRows(2).Value = @(x,y) (y-H.photom.offset(ii))/ax.UserData.photom.scale(ii);    
            H.photom.plot{ii}.force_rerender = true;
            H.photom.plot{ii}.renderData();             
          end
          
          % original photom (if demod applied)
          if ~isempty(H.photom.plot_org{ii})
            dat = H.photom.plot_org{ii}.data.y{1};
            dat = (dat + H.photom.offset(ii)) * pscaler;
            H.photom.plot_org{ii}.data.y{1} = dat - H.photom.offset(ii);
            H.photom.plot_org{ii}.h_and_l.h_line{1}.DataTipTemplate.DataTipRows(2).Value = @(x,y) (y-H.photom.offset(ii))/ax.UserData.photom.scale(ii);    
            H.photom.plot_org{ii}.force_rerender = true;
            H.photom.plot_org{ii}.renderData(); 
          end
        end
        
% %         PHLINES = {'gcamp','gcamp2','rcamp','rcamp2','gcamp_org','gcamp2_org','rcamp_org','rcamp2_org'};        
% %         for ii = 1:numel(PHLINES)
% %           if ~isfield(H,PHLINES{ii}), continue; end
% %           if scaler == 0
% %             scaler =  1 / ax.UserData.([PHLINES{ii},'_scale']);
% %           end          
% %           dat = H.(PHLINES{ii}).data.y{1};
% %           dat = (dat + H.([PHLINES{ii},'_offset'])) * scaler;
% %           ax.UserData.([PHLINES{ii},'_scale']) = ax.UserData.([PHLINES{ii},'_scale']) * scaler;
% %           H.(PHLINES{ii}).data.y{1} = dat - H.([PHLINES{ii},'_offset']);
% %           H.(PHLINES{ii}).force_rerender = true;
% %           H.(PHLINES{ii}).renderData();                              
% %         end        
      end      
    end
    
%     function showOrgdata(me, ax, label)
%       if ~isfield(ax.UserData,label), return; end
%       ax.UserData.(label).h_and_l{1}.Visible = 'on';
%     end
% 
%     function hideOrgdata(me, ax, label)
%       if ~isfield(ax.UserData,label), return; end
%       ax.UserData.(label).h_and_l{1}.Visible = 'off';
%     end
    
    function updateMarkerYLim(me, ax, yl)
    end
  end
  
  methods (Access = protected)

    function eeg = getBaseEEG(me, chan, cfg)
      eegdat = me.data.streams.EEG.data;
      nChan  = size(eegdat,1);
      if any(chan < 0) || any(chan > nChan)
        eeg = []; 
        return; 
      elseif chan == 0
        chan = 1:nChan;
      end
      
%       if numel(chan) > 1
        eegdat    = eegdat(chan,:);
        varchan   = true(size(chan));
        if numel(chan) > 1 && isfield(me.data.streams.EEG,'rmcommon') && me.data.streams.EEG.rmcommon
          varchan = chan ~= size(me.data.streams.EEG.data,1);
        end
        vardat    = var(eegdat,[],2,"omitnan");
        eeg.eeg_scaler = sqrt(mean(vardat(varchan)));
        eeg.EEG_filt   = eegdat;

        if me.has_raweeg
          eeg.EEG_raw  = me.data.streams.Raw.data;
          eeg.EEG_raw  = eeg.EEG_raw(chan,:);
          eeg.EEG_raw  = eeg.EEG_raw - median(eeg.EEG_raw,2);
        end

        PH_SCALER     = 15;
        PH_THRESHOLD  = 10;
        eeg.ph_scaler = 1/PH_SCALER;

        % FIXME: artificially scaling down low signals
        if cfg.photom  % add photometry
          if me.has_gcamp(1)
            eeg.PHM_GCa = me.getPhotom('GCaMP');
            % if mean(eeg.PHM_GCa.F) < PH_THRESHOLD
            %   eeg.PHM_GCa.log_dF = eeg.PHM_GCa.log_dF / 100;
            % end
          end
          if numel(me.has_gcamp) > 1 && me.has_gcamp(2)
            eeg.PHM_GCa2 = me.getPhotom('GCaMP2');
            % if mean(eeg.PHM_GCa2.F) < PH_THRESHOLD
            %   eeg.PHM_GCa2.log_dF = eeg.PHM_GCa2.log_dF / 100;
            % end
          end
          if me.has_rcamp(1)
            eeg.PHM_RCa = me.getPhotom('RCaMP');
            % if mean(eeg.PHM_RCa.F) < PH_THRESHOLD
            %   eeg.PHM_RCa.log_dF = eeg.PHM_RCa.log_dF / 100;
            % end
          end            
          if numel(me.has_rcamp) > 1 && me.has_rcamp(2)
            eeg.PHM_RCa2 = me.getPhotom('RCaMP2');
            % if mean(eeg.PHM_RCa2.F) < PH_THRESHOLD
            %   eeg.PHM_RCa2.log_dF = eeg.PHM_RCa2.log_dF / 100;
            % end
          end
        end
%       else
%         eeg.EEG_filt = eegdat(chan,:);
% %         eeg.EEG_raw  = me.data.streams.RAW.data(chan,:);
%       end
    end

    function spectro = getBaseSpectro(me, chan, scfg)
      eegdat = me.data.streams.EEG;
%       eegdat = me.data.streams.RAW;
      nChan  = size(eegdat.data,1);
      if any(chan < 0) || any(chan > nChan)
        spectro = []; 
        return;
      elseif chan == 0
%         chan = 1:nChan;
        if isfield(eegdat,'channels')
          chan = eegdat.channels;
        elseif isfield(eegdat,'channel')
          chan = eegdat.channel;
        else
          chan = 1:nChan;
        end
      end      

      if any(isnan(eegdat.data(:)))
        eegdat.data = fillmissing(eegdat.data,"linear",2);
      end

      backend = "spectrogram";
      if isfield(scfg,'backend')
        backend = string(scfg.backend);
      end

      if scfg.merged && ismember(backend, ...
          ["stft_multichannel_meanpower", "stft_multichannel_meanpower_overview"])
        spectro = sunlab.eeg.getEEGSpectroMulti(eegdat.data(chan,:), eegdat.fs, scfg);
        spectro = postprocessSpectro(me, spectro, scfg);
        return;
      end
      
      % Recalculate every time
%       tic
      sbase = cell(1,numel(chan));
      for cc = 1:numel(chan)
        sbase{chan(cc)} = me.getSpectro(eegdat.data(chan(cc),:), eegdat.fs, scfg);
        sbase{chan(cc)} = postprocessSpectro(me, sbase{chan(cc)}, scfg);
      end
%       toc
      
      % Tidy up
      if scfg.merged    
        spectro = sbase{chan(1)};
        FF = fieldnames(spectro);
        for ff = 1:numel(FF)
          for cc = 2:numel(chan)
            spectro.(FF{ff}) = spectro.(FF{ff}) + sbase{chan(cc)}.(FF{ff});            
          end
          spectro.(FF{ff}) = spectro.(FF{ff}) / numel(chan);
        end
        
      elseif numel(chan) > 1
        spectro = sbase{1};
        spectro.spectroP = cellfun(@(x) x.spectroP, sbase, 'UniformOutput', false);
        spectro.Pfrip    = cellfun(@(x) x.Pfrip,    sbase, 'UniformOutput', false);
        spectro.Pripp    = cellfun(@(x) x.Pripp,    sbase, 'UniformOutput', false);
        spectro.Pbeta    = cellfun(@(x) x.Pbeta,    sbase, 'UniformOutput', false);
        spectro.Ptheta   = cellfun(@(x) x.Ptheta,   sbase, 'UniformOutput', false);
        spectro.spectroP = cat(3, spectro.spectroP{:});
        spectro.Pfrip    = cat(1, spectro.Pfrip{:});
        spectro.Pripp    = cat(1, spectro.Pripp{:});
        spectro.Pbeta    = cat(1, spectro.Pbeta{:});
        spectro.Ptheta   = cat(1, spectro.Ptheta{:});
      else
        spectro = sbase{chan};
      end
         
      % normalize
      spectro.spectroP = spectro.spectroP - mean(spectro.spectroP,2);
      if isfield(scfg,'wfilt2') && ~isempty(scfg.wfilt2) 
        spectro.spectroP = wiener2(spectro.spectroP, scfg.wfilt2);
      end

      % filter
%       h = fspecial('disk',1);
%       spectro.spectroP = imfilter(spectro.spectroP,h,'symmetric','same');
      
    end

    function spectro = postprocessSpectro(~, spectro, scfg)
      if isfield(scfg,'maxfreq')
        fmask = spectro.spectroF <= scfg.maxfreq;
        spectro.spectroF = spectro.spectroF(fmask);
        spectro.spectroP = spectro.spectroP(fmask,:);
      end
      spectroT = spectro.spectroT;  % keep as double
      spectro = structfun(@single, spectro, 'UniformOutput', false);
      spectro.spectroT = spectroT;
    end
    
        
    function photom = getPhotom(me, source)
      cfg = struct('Fmovemedian__s', 300);
      switch source
        case {'GCaMP'}
          photom = sunlab.photom.getDFF(me.data.streams.GCa, cfg);
        case {'RCaMP'}
          photom = sunlab.photom.getDFF(me.data.streams.RCa, cfg);          
        case {'GCaMP2'}
          photom = sunlab.photom.getDFF(me.data.streams.GCa2, cfg);
        case {'RCaMP2'}
          photom = sunlab.photom.getDFF(me.data.streams.RCa2, cfg);          
        otherwise
          photom = [];
          return;
      end
      
      photom.log_dF = 20*log10(photom.dF);
      photom.log_dF = smoothdata(photom.log_dF, 2, 'movmean', 2*round(0.1*photom.fs__hz)+1);

      photom.log_scaler = std(photom.log_dF);

    end
    
    function pulsogram = getPulso(me, chan, scfg)
      eegdat = me.data.streams.EEG;
      if chan < 0 || chan > size(eegdat.data,1), pulsogram = []; return; end
      if ~isfield(me.data.epocs,'Pls_'),         pulsogram = []; return; end
      
      % Calculate spectrogram for specified channels
      if chan == 0
        chan = 1:size(eegdat.data,1);
      end

      % Recalculate every time
      eegdat.data = eegdat.data(chan,:);
      tt  = me.data.time_ranges;
      pon = me.data.epocs.Pls_.onset;      
      pmask = pon >= tt(1) & pon <= tt(2);
      pulsogram = sunlab.pulso.pulsogram(eegdat, pon(pmask) - tt(1));
      pulsogram.pulseOn__sec = pulsogram.pulseOn__sec + tt(1);
    end

% %     hfohist = getBaseHFOHist(me, chan, hcfg);

  end
  

  % In separate files
  methods (Access = protected)
    
    H = plotSingleEEG(me, ax, eegbase, eegrmstim, chan);
    H = plotSinglePulso(me, ax, pulsogram, cfg);    
    H = plotSingleSpectro(me, ax, eegbase, eegrmstim, cfg);    
    H = plotSinglePowerLines(me, ax, sbase, srmstim);  
    H = plotSingleHFOHist(me, ax, hfobase, hformstim)
    H = plotSinglePhotm(me, ax, photom);    

    H = plotMultiEEG(me, ax, eegbase, eegrmstim, chan);
    H = plotMultiPulso(me, ax, pulsogram, cfg);    
    H = plotMultiSpectro(me, ax, eegbase, eegrmstim, cfg);    
    H = plotMultiPowerLines(me, ax, sbase, srmstim);  
    H = plotMultiHFOHist(me, ax, hfobase, hformstim)
    H = plotMultiPhotm(me, ax, photom);    
    
  end  
end
