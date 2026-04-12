classdef EpPlotter < sunlab.seizurego.RecPlotter
  
  properties (Constant)
    PLOTWIN__sec = [-60 240];
  end
  
  properties
    epoch
    epochStart__sec
  end
  
  
  methods
    
    function me = EpPlotter(tdtdat, epoch, mode)
      me = me@sunlab.seizurego.RecPlotter(tdtdat);         
%       me.toffset = tdtdat.time_ranges(1);
      
      if ~exist('mode','var')
        mode = "epidx";
      end
      
      % configure epoch
      switch mode
        case "epidx"
          me.epoch = epoch;
          if ~me.has_burst || epoch < 1 || epoch >= numel(tdtdat.epocs.Brst.onset)
            me.epochStart__sec = nan;
          else
            me.epochStart__sec = tdtdat.epocs.Brst.onset(epoch);
          end
        otherwise  % interprey epoch as time stamp
          me.epoch = -1;
          me.epochStart__sec = epoch;
      end
    end
    

    function updateMarkerYLim(me, ax, yl)
%       if ~isfield(ax.UserData,'markers'), return; end
%       if ~exist('yl','var') || isempty(yl)
%         yl = ylim(ax); 
%       end
%       if isfield(ax.UserData.markers, 'paroxline')
%         ax.UserData.markers.paroxline.YData = yl;
%       end
%       if isfield(ax.UserData.markers, 'behavline')
%         ax.UserData.markers.behavline.YData = yl;
%       end
%       if isfield(ax.UserData.markers, 'startline')
%         ax.UserData.markers.startline.YData = yl;
%       end
%       if isfield(ax.UserData.markers, 'endline')
%         ax.UserData.markers.endline.YData = yl;
%       end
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

      nsamp = size(me.data.streams.EEG.data,2);
      tt  = (0:(nsamp-1)) / me.data.streams.EEG.fs;
      tt  = tt + me.data.time_ranges(1);
      win = me.epochStart__sec + me.PLOTWIN__sec;
      tmask = tt >= win(1) & tt <= win(2);
%       if numel(chan) > 1
%         eegdat    = eegdat(chan,tmask);
%         me.zscale = std(eegdat(:));
%         eeg.EEG_filt = normalize(eegdat','center','mean','scale',me.zscale)';
%       else
        eeg.EEG_filt = eegdat(chan,tmask);
%       end
      eeg.tt = tt(tmask);
    end
    
    function spectro = getBaseSpectro(me, chan, scfg)
      eegdat = me.data.streams.EEG;
      nChan  = size(eegdat.data,1);
      if any(chan < 0) || any(chan > nChan)
        spectro = []; 
        return;
      elseif chan == 0
        chan = 1:nChan;
      end

      % Get time window
      nsamp = size(me.data.streams.EEG.data,2);
      tt  = (0:(nsamp-1)) / me.data.streams.EEG.fs;
      tt  = tt + me.data.time_ranges(1);
      win = me.epochStart__sec + me.PLOTWIN__sec;
      tmask = tt >= win(1) & tt <= win(2);
      
      for cc = 1:numel(chan)
        me.spectro.base{chan(cc)} = me.getSpectro(eegdat.data(chan(cc),tmask), eegdat.fs, scfg);
        if isfield(scfg,'maxfreq')
          fmask = me.spectro.base{chan(cc)}.spectroF <= scfg.maxfreq;
          me.spectro.base{chan(cc)}.spectroF = me.spectro.base{chan(cc)}.spectroF(fmask);
          me.spectro.base{chan(cc)}.spectroP = me.spectro.base{chan(cc)}.spectroP(fmask,:);
        end
        spectroT = me.spectro.base{chan(cc)}.spectroT;  % keep as double
        me.spectro.base{chan(cc)} = structfun(@single, me.spectro.base{chan(cc)}, 'UniformOutput', false);
        me.spectro.base{chan(cc)}.spectroT = spectroT;
      end
      
      % Tidy up
      if numel(chan) > 1
        spectro = me.spectro.base{1};
        spectro.spectroP = cellfun(@(x) x.spectroP, me.spectro.base(chan), 'UniformOutput', false);
        spectro.Pfrip    = cellfun(@(x) x.Pfrip,    me.spectro.base(chan), 'UniformOutput', false);
        spectro.Pripp    = cellfun(@(x) x.Pripp,    me.spectro.base(chan), 'UniformOutput', false);
        spectro.Pbeta    = cellfun(@(x) x.Pbeta,    me.spectro.base(chan), 'UniformOutput', false);
        spectro.Ptheta   = cellfun(@(x) x.Ptheta,   me.spectro.base(chan), 'UniformOutput', false);
        spectro.spectroP = cat(3, spectro.spectroP{:});
        spectro.Pfrip    = cat(1, spectro.Pfrip{:});
        spectro.Pripp    = cat(1, spectro.Pripp{:});
        spectro.Pbeta    = cat(1, spectro.Pbeta{:});
        spectro.Ptheta   = cat(1, spectro.Ptheta{:});
      else        
        spectro = me.spectro.base{chan};
      end
      spectro.spectroT = spectro.spectroT + win(1) - me.toffset;
       
      % normalize
      spectro.spectroP = spectro.spectroP - mean(spectro.spectroP,2);
      
    end

    function photom = getPhotom(me, source)
      photom = cell(numel(source),1);
      for ss = 1:numel(source)
        photom{ss} = me.getPhotom1(source(ss));
      end
      photom = struct2table(cell2mat(photom));
    end
    
    function photom = getPhotom1(me, source)
      cfg = struct('Fmovemedian__s', 300);
      win = me.epochStart__sec + me.PLOTWIN__sec;
      switch source
        case "GCaMP"
          photom = getPh_('GCa');
        case "RCaMP"
          photom = getPh_('RCa');
        case "GCaMP2"
          photom = getPh_('GCa2');
        case "RCaMP2"
          photom = getPh_('RCa2');
        otherwise
          photom = [];
          return;
      end
      
      photom.dF = 10*log10(photom.dF);
      photom.dF = smooth(photom.dF, 2*round(0.1*photom.fs__hz)+1);
      photom.dF = photom.dF(:)';
      photom.label = string(source);
      
      function ph_ = getPh_(pfield)
        phdata = me.data.streams.(pfield);
        nsamp = size(phdata.data,2);
        tt  = (0:(nsamp-1)) / phdata.fs;
        tt  = tt + me.data.time_ranges(1);
        tmask = tt >= win(1) & tt <= win(2);
        phdata.data = phdata.data(:,tmask);
        ph_ = sunlab.photom.getDFF(phdata, cfg);
        ph_.ts__sec = ph_.ts__sec + win(1);
        ph_.src     = string(pfield);
      end
      
    end
    
    function pulsogram = getPulso(me, chan, scfg)
      eegdat = me.data.streams.EEG;
      [nchan, nsamp] = size(eegdat.data);
      if any(chan < 0) || any(chan > nchan)
        pulsogram = []; return; 
      end
      if ~isfield(me.data.epocs,'Pls_'), pulsogram = []; return; end
      
      % Calculate spectrogram for specified channels
      if any(chan == 0)
        chan = 1:nchan;
      end

      % Get time window
      tt  = (0:(nsamp-1)) / me.data.streams.EEG.fs;
      tt  = tt + me.data.time_ranges(1);
      win = me.epochStart__sec + me.PLOTWIN__sec;
      tmask = tt >= win(1) & tt <= win(2);
      
      % Recalculate every time
      eegdat.data = eegdat.data(chan,tmask);
      pon = me.data.epocs.Pls_.onset;      
      pmask = pon >= win(1) & pon <= win(2);
      pulsogram = sunlab.eeg.pulsogram(eegdat, pon(pmask) - win(1));
      pulsogram.pulseOn__sec = pulsogram.pulseOn__sec + win(1);
    end
    
% %     hfohist = getBaseHFOHist(me, chan, hcfg);
% %     hfohist = getRmStimHFOHist(me, chan, hcfg);
    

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