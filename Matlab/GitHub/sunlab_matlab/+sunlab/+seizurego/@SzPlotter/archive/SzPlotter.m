classdef SzPlotter < handle
    
  properties (SetAccess = protected)
    szdat
    spectro
    hfohist
    zscale
    is_multichan logical = false;
    has_rmstim   logical = false;
    has_pulse    logical = false;
    has_hfo      logical = false;
    has_gcamp    logical = false;
    has_rcamp    logical = false;
    has_photom   logical = false;
  end
  
  properties
    cmap
    markers
  end  
  
  methods
    
    function me = SzPlotter(szdat)
      if istable(szdat), szdat = table2struct(szdat); end
      
      me.szdat = szdat;
      if ~isfield(me.szdat,'nChan')
        me.szdat.nChan = 1;
      end
      
      % LEGACY FIX: Older data don't have PHOTOMsetup
      if ~isfield(szdat,'PHOTOMsetup')
        szdat.PHOTOMsetup(5) = isfield(szdat,'PHOTOM_GCa') && ...
                               mean(szdat.PHOTOM_GCa.PHOTOM_raw) > 1;
        szdat.PHOTOMsetup(9) = isfield(szdat,'PHOTOM_RCa') && ...
                               mean(szdat.PHOTOM_RCa.PHOTOM_raw) > 1;        
      end
      
      me.is_multichan = me.szdat.nChan > 1;
      me.has_rmstim   = isfield(szdat,'EEG_rmstim');
      me.has_pulse    = isfield(szdat,'Pulse');
      me.has_hfo      = isfield(szdat,'HFOlist');
      me.has_gcamp    = isfield(szdat,'PHOTOM_GCa') && ...
                        ~isempty(szdat.PHOTOMsetup) && szdat.PHOTOMsetup(5) > 0    && ...
                        mean(szdat.PHOTOM_GCa.PHOTOM_raw) > 1;
      me.has_rcamp    = isfield(szdat,'PHOTOM_RCa') && ...
                        ~isempty(szdat.PHOTOMsetup) && szdat.PHOTOMsetup(9) > 0    && ...
                        mean(szdat.PHOTOM_RCa.PHOTOM_raw) > 1;
      me.has_photom   = me.has_gcamp || me.has_rcamp;
      
      me.zscale = ones(1,me.szdat.nChan);
      cell0 = cell(1,me.szdat.nChan);
      me.spectro    = struct('base',{cell0},'rmstim',{cell0});
      me.hfohist    = struct('base',{cell0},'rmstim',{cell0});
      me.markers    = struct('szdur',[],'paroxmark',[],'behavmark',[],...
        'paroxline',[],'behavline',[],'startline',[],'endline',[]);

      me.setDefaultCMAP();
    end
    
    function H = plotEEG(me, ax, chan)
      if isempty(me.szdat), H = []; return; end
      if ~exist('chan','var')
        chan = me.szdat.nChan == 1;
      end
      XTickLabelMode = ax.XTickLabelMode;
      XTickLabel     = ax.XTickLabel;
      FontSize       = ax.FontSize;
      if chan == 0
        H = me.plotMultiEEG(ax, me.getBaseEEG(chan), me.getRmStimEEG(chan));      
      else
        H = me.plotSingleEEG(ax, me.getBaseEEG(chan), me.getRmStimEEG(chan), chan);      
      end
      if strcmp(XTickLabelMode,'manual') && isempty(XTickLabel)
        ax.XTickLabel = {};
      else
        ax.XAxis.Exponent = 0;
        xtickformat(ax,'%g');
      end
      ax.FontSize = FontSize;
    end

    function H = plotPhotometry(me, ax, chan)
      if isempty(me.szdat), H = []; return; end
      if ~exist('chan','var')
        chan = "";
      end
      XTickLabelMode = ax.XTickLabelMode;
      XTickLabel     = ax.XTickLabel;
      FontSize       = ax.FontSize;
      if isempty(chan)
        % plot all channels
        H = [];
%         H = me.plotMultiPhotm(ax, me.getBaseEEG(chan), me.getRmStimEEG(chan));      
      elseif lower(chan) == "gcamp" && me.has_gcamp
        H = me.plotSinglePhotm(ax, me.szdat.PHOTOM_GCa, 'GCaMP');      
      elseif lower(chan) == "rcamp" && me.has_rcamp
        H = me.plotSinglePhotm(ax, me.szdat.PHOTOM_RCa, 'RCaMP');      
      end
      if strcmp(XTickLabelMode,'manual') && isempty(XTickLabel)
        ax.XTickLabel = {};
      else
        ax.XAxis.Exponent = 0;
        xtickformat(ax,'%g');
      end
      ax.FontSize = FontSize;
    end
    
    function H = plotSpectro(me, ax, scfg, chan)   
      if isempty(me.szdat), H = []; return; end
      if ~exist('chan','var')
        chan = me.szdat.nChan == 1;
      end
      scfg.toffset__s = me.szdat.EEG_timestamp(1);
      XTickLabelMode = ax.XTickLabelMode;
      XTickLabel     = ax.XTickLabel;
      FontSize       = ax.FontSize;
      if chan == 0
        H = me.plotMultiSpectro(ax, me.getBaseSpectro(chan, scfg), me.getRmStimSpectro(chan, scfg));      
      else
        H = me.plotSingleSpectro(ax, me.getBaseSpectro(chan, scfg), me.getRmStimSpectro(chan, scfg));
      end
      if strcmp(XTickLabelMode,'manual') && isempty(XTickLabel)
        ax.XTickLabel = {};
      else
        ax.XAxis.Exponent = 0;
        xtickformat(ax,'%g');
      end
      ax.FontSize = FontSize;
    end

    function H = plotPowerLines(me, ax, scfg, chan) 
      if isempty(me.szdat), H = []; return; end
      if ~exist('chan','var')
        chan = me.szdat.nChan == 1;
      end
      scfg.toffset__s = me.szdat.EEG_timestamp(1);
      XTickLabelMode = ax.XTickLabelMode;
      XTickLabel     = ax.XTickLabel;
      FontSize       = ax.FontSize;
      if chan == 0
        H = me.plotMultiPowerLines(ax, me.getBaseSpectro(chan, scfg), me.getRmStimSpectro(chan, scfg));      
      else
        H = me.plotSinglePowerLines(ax, me.getBaseSpectro(chan, scfg), me.getRmStimSpectro(chan, scfg));    
      end
      if strcmp(XTickLabelMode,'manual') && isempty(XTickLabel)
        ax.XTickLabel = {};
      else
        ax.XAxis.Exponent = 0;
        xtickformat(ax,'%g');
      end
      ax.FontSize = FontSize;
    end


    function H = plotPulso(me, ax, chan)   
      if isempty(me.szdat), H = []; return; end
      if ~exist('chan','var')
        chan = ~me.is_multichan;
      end
      
      is_multi = me.is_multichan && chan == 0;
      if ~is_multi
        % single channel mode
        chan = max(chan,1);
      end
      pulsogram = me.getPulso(chan);
      
      % Plotting commands can mess with our axis appearance
      scfg.toffset__s = me.szdat.EEG_timestamp(1);
      XTickLabelMode = ax.XTickLabelMode;
      XTickLabel     = ax.XTickLabel;
      FontSize       = ax.FontSize;

      if is_multi
        H = me.plotMultiPulso(ax, pulsogram, scfg);      
      else
        H = me.plotSinglePulso(ax, pulsogram, scfg);
      end

      if strcmp(XTickLabelMode,'manual') && isempty(XTickLabel)
        ax.XTickLabel = {};
      else
        ax.XAxis.Exponent = 0;
        xtickformat(ax,'%g');
      end
      ax.FontSize = FontSize;
    end
    
    
    function H = plotHFOHist(me, ax, hcfg, chan)   
      if isempty(me.szdat), H = []; return; end      
      if ~exist('chan','var')
        chan = me.szdat.nChan == 1;
      end
      chan = 1;
      XTickLabelMode = ax.XTickLabelMode;
      XTickLabel     = ax.XTickLabel;
      FontSize       = ax.FontSize;
      H = me.plotSingleHFOHist(ax, me.getBaseHFOHist(chan, hcfg), me.getRmStimHFOHist(chan, hcfg));
      if strcmp(XTickLabelMode,'manual') && isempty(XTickLabel)
        ax.XTickLabel = {};
      else
        ax.XAxis.Exponent = 0;
        xtickformat(ax,'%g');
      end
      ax.FontSize = FontSize;
    end
    
    function showEEG(me, ax, eegid, hp, lp)
      if ~isfield(ax.UserData.dat,eegid) || isempty(ax.UserData.dat.(eegid)), return; end
      ax.UserData.(eegid).data.y{1} = me.filterEEG(ax.UserData.dat.(eegid), ax.UserData.ch_offset, hp, lp);
      ax.UserData.(eegid).force_rerender = true;
      ax.UserData.(eegid).renderData();          
      [ax.UserData.(eegid).h_and_l.h_line{1}.Visible] = deal('on');
    end
    
    function hideEEG(me, ax, eegid)
      if ~isfield(ax.UserData.dat,eegid) || isempty(ax.UserData.dat.(eegid)), return; end
      [ax.UserData.(eegid).h_and_l.h_line{1}.Visible] = deal('off');
    end

    function showSpectro(me, ax, spectid, normspec)
      if ~isfield(ax.UserData,spectid) || isempty(ax.UserData.(spectid)), return; end
      cdata = ax.UserData.(spectid).spectroP;
      if normspec
        cdata = cdata - mean(cdata,2);
      end
      ax.UserData.spectroplot.CData = cdata;
      ax.CLim = quantile(cdata(:),[0.02 0.999]);      
    end
    
    function showPowerLines(me, ax, grpid)
      if ~isfield(ax.UserData,grpid), return; end
      for ii = 1:numel(ax.UserData.(grpid))
        [ax.UserData.(grpid)(ii).h_and_l.h_line{1}.Visible] = deal('on');
      end
    end
    
    function hidePowerLines(me, ax, grpid)
      if ~isfield(ax.UserData,grpid), return; end
      for ii = 1:numel(ax.UserData.(grpid))
        [ax.UserData.(grpid)(ii).h_and_l.h_line{1}.Visible] = deal('off');
      end
    end    
    
    function showHFOHist(me, ax, grpid)
      if ~isfield(ax.UserData,grpid) || isempty(ax.UserData.(grpid)), return; end
      [ax.UserData.(grpid).Visible] = deal('on');
    end

    function hideHFOHist(me, ax, grpid)
      if ~isfield(ax.UserData,grpid) || isempty(ax.UserData.(grpid)), return; end
      [ax.UserData.(grpid).Visible] = deal('off');
    end
    
    function scaleEEG(me, ax, scaler)   
      if scaler == 0
        ax.YLimMode = 'auto';
      elseif numel(ax.UserData.ch_offset) == 1
        me.updateMarkerYLim(ax, [0 0]);
        me.scaleSingleAx(ax, scaler);        
        me.updateMarkerYLim(ax);
      else
        eegid = {'raweeg','filteeg','rmstimeeg'};
        me.scaleMultiChAx(ax, scaler, eegid);
      end      
    end

    function scaleSpectro(me, ax, scaler)
      if scaler == 0, return; end
      clim   = ax.CLim;
      if clim(1) < 0 
        clim2  = clim / scaler;
      else
        cmean  = mean(clim);
        clim2  = (clim - cmean) / scaler + cmean;
      end
      ax.CLim = clim2;
    end
    
    function scalePowerLines(me, ax, scaler)      
      if scaler == 0
        ax.YLimMode = 'auto';      
      elseif numel(ax.UserData.ch_offset) == 1
        me.updateMarkerYLim(ax, [0 0]);
        me.scaleSingleAx(ax, scaler);        
        me.updateMarkerYLim(ax);
      else
        grpid = {'base','rmstim'};
        me.scaleMultiChAx(ax, scaler, grpid);
      end      
    end
    
    function anchorPowerLines(me, ax, starttime)   
      if ~isfield(ax.UserData,'base') || ~isfield(ax.UserData,'rmstim'), return; end
      me.updateMarkerYLim(ax, [0 0]);
      me.anchorPowerLines_(ax.UserData.base,   starttime, ax.UserData.ch_offset);
      me.anchorPowerLines_(ax.UserData.rmstim, starttime, ax.UserData.ch_offset);
      me.updateMarkerYLim(ax);
    end
    
    function setPowerLineWidth(me, ax, linewidth, id, highlight)
      if ~isfield(ax.UserData,'base'), return; end
      LINEID = {'theta','beta','ripple','fast_ripple'};
      idx = find(strcmp(id,LINEID));
      me.setLineWidth(ax.UserData.base(idx).h_and_l.h_line{1}, linewidth, highlight)
      
      if ~isfield(ax.UserData,'rmstim') || isempty(ax.UserData.rmstim), return; end
      me.setLineWidth(ax.UserData.rmstim(idx).h_and_l.h_line{1}, linewidth, highlight)
    end
    
    function updateMarker(me, markerid, value)
      switch markerid
        case 'paroxysmal'
          me.updateMarker_('paroxmark', value);
          me.updateMarker_('paroxline', [1 1]*value);
        case 'behavior'
          me.updateMarker_('behavmark', value);
          me.updateMarker_('behavline', [1 1]*value);
        case 'starttime'
          me.updateMarker_('startline', [1 1]*value);
          me.updateDurationLine(value,[]);
        case 'endtime'
          me.updateMarker_('endline',   [1 1]*value);
          me.updateDurationLine([],value);
      end
    end
    
    function updateMarkerYLim(me, ax, yl)
      if ~isfield(ax.UserData,'markers'), return; end
      if ~exist('yl','var') || isempty(yl)
        yl = ylim(ax); 
      end
      if isfield(ax.UserData.markers, 'paroxline')
        ax.UserData.markers.paroxline.YData = yl;
      end
      if isfield(ax.UserData.markers, 'behavline')
        ax.UserData.markers.behavline.YData = yl;
      end
      if isfield(ax.UserData.markers, 'startline')
        ax.UserData.markers.startline.YData = yl;
      end
      if isfield(ax.UserData.markers, 'endline')
        ax.UserData.markers.endline.YData = yl;
      end
    end
    
  end
  
  methods (Access = protected)
    
    function eeg = getBaseEEG(me, chan)
      if chan < 0 || chan > me.szdat.nChan, eeg = []; return; end
      switch chan
        case 0
          eeg = arrayfun(@(x) me.szdat.(['EEG',num2str(x)]), 2:me.szdat.nChan, 'UniformOutput', false);
          eeg = cat(1, me.szdat.EEG, eeg{:});
          me.zscale = std(eeg.EEG_filt(:));
          eeg.EEG_filt = normalize(eeg.EEG_filt','center','mean','scale',me.zscale)';
          eeg.EEG_raw  = normalize(eeg.EEG_raw', 'center','mean','scale',me.zscale)';
        case 2:6
          eeg = me.szdat.(['EEG',num2str(chan)]);
        otherwise
          eeg = me.szdat.EEG;
      end
    end
    
    function eeg = getRmStimEEG(me, chan)
      eeg = [];
      if ~me.has_rmstim, return; end
      if chan < 0 || chan > me.szdat.nChan, return; end
      switch chan
        case 0
          eeg = arrayfun(@(x) me.szdat.(['EEG',num2str(x)]), 2:me.szdat.nChan, 'UniformOutput', false);
          eeg = cat(1, me.szdat.EEG_rmstim, eeg{:});
          eeg.EEG_rmstim = normalize(eeg.EEG_rmstim','scale',me.zscale)';
        case 2:6
          eeg = me.szdat.(['EEG',num2str(chan),'_rmstim']);
        otherwise
          eeg = me.szdat.EEG_rmstim;
      end     
    end

    function spectro = getBaseSpectro(me, chan, scfg)
      if chan < 0 || chan > me.szdat.nChan, spectro = []; return; end
      if chan == 0
        chan = 1:me.szdat.nChan;
      end
      
      eegid = {'EEG','EEG2','EEG3','EEG4','EEG5','EEG6'};
      for cc = 1:numel(chan)
        if isempty(me.spectro.base{chan(cc)}) || scfg.getnew
          me.spectro.base{chan(cc)} = me.getSpectro(me.szdat.(eegid{cc}).EEG_filt, scfg);
        end
      end
      
      if numel(chan) > 1
        spectro = me.spectro.base{1};
        spectro.spectroP = cellfun(@(x) x.spectroP, me.spectro.base, 'UniformOutput', false);
        spectro.Pfrip    = cellfun(@(x) x.Pfrip,    me.spectro.base, 'UniformOutput', false);
        spectro.Pripp    = cellfun(@(x) x.Pripp,    me.spectro.base, 'UniformOutput', false);
        spectro.Pbeta    = cellfun(@(x) x.Pbeta,    me.spectro.base, 'UniformOutput', false);
        spectro.Ptheta   = cellfun(@(x) x.Ptheta,   me.spectro.base, 'UniformOutput', false);
        spectro.spectroP = cat(3, spectro.spectroP{:});
        spectro.Pfrip    = cat(1, spectro.Pfrip{:});
        spectro.Pripp    = cat(1, spectro.Pripp{:});
        spectro.Pbeta    = cat(1, spectro.Pbeta{:});
        spectro.Ptheta   = cat(1, spectro.Ptheta{:});
      else        
        spectro = me.spectro.base{chan};
      end
    end
    
    function spectro = getRmStimSpectro(me, chan, scfg)
      if ~me.has_rmstim, spectro = []; return; end
      if chan < 0 || chan > me.szdat.nChan, spectro = []; return; end
      if chan == 0
        chan = 1:me.szdat.nChan;
      end
      
      eegid = {'EEG_rmstim','EEG2_rmstim','EEG3_rmstim','EEG4_rmstim','EEG5_rmstim','EEG6_rmstim'};
      for cc = 1:numel(chan)
        if isempty(me.spectro.rmstim{chan}) || scfg.getnew
          me.spectro.rmstim{chan} = me.getSpectro(me.szdat.(eegid{cc}).EEG_rmstim, scfg);
        end
      end
      
      if numel(chan) > 1
        spectro = me.spectro.rmstim{1};
        spectro.spectroF = cellfun(@(x) x.spectroF, me.spectro.rmstim, 'UniformOutput', false);
        spectro.Pfrip    = cellfun(@(x) x.Pfrip,    me.spectro.rmstim, 'UniformOutput', false);
        spectro.Pripp    = cellfun(@(x) x.Pripp,    me.spectro.rmstim, 'UniformOutput', false);
        spectro.Pbeta    = cellfun(@(x) x.Pbeta,    me.spectro.rmstim, 'UniformOutput', false);
        spectro.Ptheta   = cellfun(@(x) x.Ptheta,   me.spectro.rmstim, 'UniformOutput', false);
        spectro.spectroF = cat(3, spectro.spectroF{:});
        spectro.Pfrip    = cat(1, spectro.Pfrip{:});
        spectro.Pripp    = cat(1, spectro.Pripp{:});
        spectro.Pbeta    = cat(1, spectro.Pbeta{:});
        spectro.Ptheta   = cat(1, spectro.Ptheta{:});
      else        
        spectro = me.spectro.rmstim{chan};
      end      
    end
        
    function [spectro,scfg] = getSpectro(me, eeg, scfg)
      spectro = sunlab.eeg.getEEGSpectro(eeg, me.szdat.EEGfs__hz, scfg);
    end
    
    function pulsogram = getPulso(me, chan, scfg)
      if chan < 0 || chan > me.szdat.nChan, pulsogram = []; return; end
      if ~isfield(me.szdat,'Pulse'),        pulsogram = []; return; end
      
      % Calculate spectrogram for specified channels
      if chan == 0
        chan = 1:me.szdat.nChan;
      end

      % Recalculate every time
      eegid = {'EEG','EEG2','EEG3','EEG4','EEG5','EEG6'};
      eegdat = struct();
      eegdat.fs = me.szdat.EEGfs__hz;
      eegdat.data = cell(numel(chan),1);
      for cc = 1:numel(chan)
        eegdat.data{cc} = me.szdat.(eegid{cc}).EEG_filt;
      end
      eegdat.data = cat(1, eegdat.data{:});
      
      pulseon   = me.szdat.Pulse.onset - me.szdat.EEG_timestamp(1);
      pulsogram = sunlab.eeg.pulsogram(eegdat,pulseon);
      pulsogram.pulseOn__sec = pulsogram.pulseOn__sec + me.szdat.EEG_timestamp(1);
    end
    
    function hfohist = getBaseHFOHist(me, chan, hcfg)
      if ~me.has_hfo, hfohist = []; return; end
      if isempty(me.hfohist.base) || isempty(me.hfohist.base{chan})
        me.hfohist.base{chan} = me.getHFOHist(me.szdat.HFOlist, hcfg);
      end
      hfohist = me.hfohist.base{chan};      
    end

    function hfohist = getRmStimHFOHist(me, chan, hcfg)
      if ~me.has_hfo, hfohist = []; return; end
      if isempty(me.hfohist.rmstim) || isempty(me.hfohist.rmstim{chan}) ...
          && isfield(me.szdat,'HFOlist_rmstim')
        me.hfohist.rmstim{chan} = me.getHFOHist(me.szdat.HFOlist_rmstim, hcfg);
      end
      hfohist = me.hfohist.rmstim{chan};      
    end
    
    function [hfohist,hcfg] = getHFOHist(me, hfolist, hcfg)
      binsz = hcfg.binsz__s;
      hfohist.histT = fliplr(0:-binsz:hcfg.seizurerange__s(1));
      hfohist.histT = [hfohist.histT, binsz:binsz:hcfg.seizurerange__s(2)];
      hfohist.ripp  = histcounts(hfolist.ripple{1}.start__sec, hfohist.histT);
      hfohist.frip  = histcounts(hfolist.frip{1}.start__sec,   hfohist.histT);

      % express in Hz
      hfohist.ripp  = hfohist.ripp / binsz;
      hfohist.frip  = hfohist.frip / binsz;
      
      % adjustment for plotting
      hfohist.histT = hfohist.histT(1:end-1) + binsz/2 + me.szdat.OnsetPatternStart__sec;      
    end

    function eegdat = filterEEG(me, eegdat, offset, hp, lp)
      eegdat = eegdat + offset(:);
      eegdat = eegdat';
      if hp
        eegdat = highpass(eegdat, hp, me.szdat.EEGfs__hz);
      end
      if lp
        eegdat = lowpass(eegdat, lp, me.szdat.EEGfs__hz);
      end
      eegdat = eegdat - offset';
    end
    
    function anchorPowerLines_(me, plines, starttime, offset)
      for ii = 1:numel(plines)
        tpre0 = plines(ii).data.x{1}.getTimeArray() - starttime;
        tpre0 = tpre0 < 1 & tpre0 >= -21;
        mpre0 = mean(plines(ii).data.y{1}(tpre0,:));
        plines(ii).data.y{1} = plines(ii).data.y{1} - mpre0 - offset(:)';
        plines(ii).force_rerender = true;
        plines(ii).renderData();
      end
    end
    
    function setLineWidth(me, lhandles, linewidth, highlight)
      ax = lhandles(1).Parent;
      [lhandles.LineWidth] = deal(linewidth);      
      if highlight
        lmask = ismember(ax.Children, lhandles);
        ax.Children = [ax.Children(lmask); ax.Children(~lmask)];
      end
    end
    
    function scaleSingleAx(me, ax, scaler)
      if scaler == 0, ax.YLimMode = 'auto'; return; end
      ylim = ax.YLim;
      midy = mean(ylim);
      ylim = (ylim - midy) / scaler;
      ax.YLim = ylim + midy;      
    end
    
    function scaleMultiChAx(me, ax, scaler, lineID)
      offset = ax.UserData.ch_offset(:);
      for ii = 1:numel(lineID)
        if ~isfield(ax.UserData, lineID{ii}) || isempty(ax.UserData.(lineID{ii}))
          continue;
        end        
        for jj = 1:numel(ax.UserData.(lineID{ii}))
          dat = ax.UserData.(lineID{ii})(jj).data.y{1};
          dat = (dat + offset(:)') * scaler;
          ax.UserData.(lineID{ii})(jj).data.y{1} = dat - offset(:)';
          ax.UserData.(lineID{ii})(jj).force_rerender = true;
          ax.UserData.(lineID{ii})(jj).renderData();          

          % update raw data
          if isfield(ax.UserData,'dat')
            dat = ax.UserData.dat.(lineID{ii});
            dat = (dat + offset) * scaler;
            ax.UserData.dat.(lineID{ii}) = dat - offset;        
          end
        end
      end
    end
    
    function updateMarker_(me, markerid, value)
      valid = ishandle(me.markers.(markerid));
      me.markers.(markerid) = me.markers.(markerid)(valid);
      if ~isempty(me.markers.(markerid))
        [me.markers.(markerid).XData] = deal(value);
      end
    end

    function updateDurationLine(me, startT, endT)
      valid = ishandle(me.markers.szdur);
      me.markers.szdur = me.markers.szdur(valid);
      if ~isempty(me.markers.szdur)
        oldx = me.markers.szdur(1).XData;
        if isempty(startT), startT = oldx(1); end
        if isempty(endT),   endT   = oldx(2); end
        [me.markers.szdur.XData] = deal([startT endT]);
      end
    end
    
    function setDefaultCMAP(me)
      clines  = lines(7);
      me.cmap.raw     = [0.9 0.9 0.9];
      me.cmap.eeg     = clines;
      me.cmap.rmstim  = clines .^ 1/2;
      me.cmap.burst   = [1 0.5 0];
      me.cmap.pulse   = [1 0.5 0.5];
      me.cmap.beta    = clines(2,:);
      me.cmap.theta   = clines(4,:);
      me.cmap.ripp    = clines(3,:);
      me.cmap.frip    = clines(6,:);
      me.cmap.szmark  = [0 1 0];
      me.cmap.szstart = [0 0 0];
      me.cmap.szend   = [0.7 0.7 0.7];
      me.cmap.parox   = [0 1 0];
      me.cmap.behav   = [1 0 1];
      me.cmap.gcamp   = clines(5,:);
      me.cmap.rcamp   = clines(2,:);
      me.cmap.isb     = clines(4,:);
    end
  end
  
  % In separate files
  methods (Access = protected)
    
    H = plotSingleEEG(me, ax, eegbase, eegrmstim, chan);

    H = plotSingleSpectro(me, ax, eegbase, eegrmstim);

    H = plotSinglePulso(me, ax, pulsogram, scfg);
    
    H = plotSinglePowerLines(me, ax, sbase, srmstim);
    
    H = plotSingleHFOHist(me, ax, hfobase, hformstim)

    
    H = plotMultiEEG(me, ax, eegbase, eegrmstim, chan);

    H = plotMultiSpectro(me, ax, eegbase, eegrmstim);

    H = plotMultiPulso(me, ax, pulsogram, scfg);
    
    H = plotMultiPowerLines(me, ax, sbase, srmstim);
    
    H = plotMultiHFOHist(me, ax, hfobase, hformstim)

    
    H = plotMarkers(me, ax, yoff, ticksz);
    
    H = plotMarkerLines(me, ax, yl, yoff)

    H = plotPulses(me, ax);

  end
  
end