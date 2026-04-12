classdef TDTPlotter < handle
    
  properties (Constant)
    VERSION = 'v2.0.1, 2024.8.18';
    AX_APPEARANCE_FIELDS = { ...
      'ActivePositionProperty';
      'Box';
      'ButtonDownFcn';
      'FontSize';
      'Tag';
      'Visible';
      'XAxisLocation';
      'XGrid';
      'XTickMode';
      'YGrid';      
    };
  end
  
  properties (SetAccess = protected)
    data
    spectro
    hfohist
    zscale
    toffset = 0;

    chlabel
    
    is_multichan logical = false;
    has_raweeg   logical = false;
    has_pulse    logical = false;
    has_hfo      logical = false;
    has_gcamp    logical = false;
    has_rcamp    logical = false;
    has_photom   logical = false;
  end
  
  properties
    cmap
  end  

  % Children must implement
  methods (Access = protected)
    
    H = plotSingleEEG(me, ax, eegbase, eegrmstim, chan);
    H = plotSinglePulso(me, ax, pulsogram, cfg);
    H = plotSingleSpectro(me, ax, eegbase, eegrmstim, cfg);
    H = plotSinglePowerRanges(me, ax, sbase, id, cfg);
    H = plotSingleHFOHist(me, ax, hfobase, hformstim)
    H = plotSinglePhotm(me, ax, photom);

    H = plotMultiEEG(me, ax, eegbase, eegrmstim, chan);
    H = plotMultiPulso(me, ax, pulsogram, cfg);
    H = plotMultiSpectro(me, ax, eegbase, eegrmstim, cfg);
    H = plotMultiPowerRanges(me, ax, sbase, id, cfg);
    H = plotMultiHFOHist(me, ax, hfobase, hformstim)    
    H = plotMultiPhotm(me, ax, photom);
    
    eeg       = getBaseEEG(me, chan);    
    spectro   = getBaseSpectro(me, chan, scfg);        
    hfohist   = getBaseHFOHist(me, chan, hcfg);    
    photom    = getPhotom(me, source);     
    pulsogram = getPulso(me, chan);     
  end
  
  methods
    
    function me = TDTPlotter(nchan)
      me.setDefaultCMAP();
      if exist('nchan','var')
        me.is_multichan = nchan > 1;      
        me.zscale = ones(1,nchan);
        cell0 = cell(1,nchan);
        me.spectro    = struct('base',{cell0});
        me.hfohist    = struct('base',{cell0});
        
        chlabel = arrayfun(@(x) "Ch"+num2str(x), 1:nchan);        
        me.chlabel = table(chlabel(:), chlabel(:), (1:nchan)', me.cmap.eeg(1:nchan,:), 'VariableNames', {'ChannelID','label','plotorder','cmap'});
      end
    end
    
    function [label, chtable] = getChannelLabel(me, ch)
      label = strings(numel(ch), 1);
%       chtable = table();
      if isnumeric(ch)
        chmask = ch >= 0 & ch <= height(me.chlabel);
        label(chmask) = me.chlabel.label(ch(chmask));
        chtable = me.chlabel(ch(chmask),:);
      else
        if ischar(ch) || iscell(ch)
          ch = string(ch);
        end
        [chmask, chidx] = ismember(ch, me.chlabel.ChannelID);
        label(chmask) = me.chlabel.label(chidx(chmask));
        chtable = me.chlabel(chidx(chmask),:);
      end
    end
    
    function setChannelColor(me, ch, color, ax)
      if ~exist('ax','var'), ax = []; end
        
      if isnumeric(ch)
        chmask = ch >= 0 & ch <= height(me.chlabel);
        me.chlabel.cmap(ch(chmask),:) = color;
        if ~isempty(ax) && isfield(ax.UserData,'eeglines')
          color   = num2cell(me.chlabel.cmap(ch(chmask),:),2);
          plotidx = me.chlabel.plotorder(ch(chmask));
          ax.UserData.eeglines.h_and_l.h_line{1}(plotidx).Color = deal(color{:});
        end

      else
        if ischar(ch) || iscell(ch)
          ch = string(ch);
        end
        [chmask, chidx] = ismember(ch, me.chlabel.ChannelID);
        me.chlabel.cmap(chidx(chmask),:) = color;

        if ~isempty(ax)
          chtable = me.chlabel(chidx(chmask),:);
          for ii = 1:height(chtable)
            % eeg channels
            if isfield(ax.UserData,'eeglines') && startsWith(chtable.ChannelID(ii),'Ch')
              ax.UserData.eeglines.h_and_l.h_line{1}(chtable.plotorder(ii)).Color = color(ii,:);

            % photometry channels
            elseif isfield(ax.UserData,'photom')
              ax.UserData.photom.plot{chtable.ChannelID(ii)}.h_and_l.h_line{1}.Color = color(ii,:);
            end
          end
        end
      end

      
      % if startsWith(eegid,'Ch')
      %   if isfield(ax.UserData,'eeglines')
      %     ch = str2double(eegid(3:end));
      %     if ~isnan(ch) && ch <= numel(ax.UserData.eeglines.h_and_l.h_line{1})
      %       ax.UserData.eeglines.h_and_l.h_line{1}(ch).Visible = 'on';
      %     end
      %   end
      %   ax.UserData.eeglines.force_rerender = true;
      %   ax.UserData.eeglines.renderData();          
      % elseif strcmp(eegid,'filteeg')
      %   eegdat = [];
      %   if isfield(ax.UserData,'dat') && isfield(ax.UserData.dat,'filteeg')
      %     eegdat = ax.UserData.dat.filteeg;
      %   elseif isfield(ax.UserData,'eegbase_cfg')
      %     eegbase = me.getBaseEEG(ax.UserData.eegbase_cfg.chan, ax.UserData.eegbase_cfg);
      %     eegdat  = 1e6*eegbase.EEG_filt .* ax.UserData.ch_scale + ax.UserData.ch_offset;
      %   end
      %   if ~isempty(eegdat)
      %     ax.UserData.eeglines.data.y{1} = me.filterEEG(eegdat, ...
      %       ax.UserData.ch_offset, hp, lp, ax.UserData.eegfs__Hz);          
      %     [ax.UserData.eeglines.h_and_l.h_line{1}.Visible] = deal('on');
      %     ax.UserData.eeglines.force_rerender = true;
      %     ax.UserData.eeglines.renderData();          
      %   end
      % elseif strcmp(eegid,'raweeg')
      %   eegdat = [];
      %   if ~me.has_raweeg, return; end
      %   if isfield(ax.UserData,'dat') && isfield(ax.UserData.dat,'raweeg')
      %     eegdat = ax.UserData.dat.raweeg;
      %   elseif isfield(ax.UserData,'eegbase_cfg')
      %     eegbase = me.getBaseEEG(ax.UserData.eegbase_cfg.chan, ax.UserData.eegbase_cfg);
      %     eegdat  = 1e6*eegbase.EEG_raw .* ax.UserData.ch_scale + ax.UserData.ch_offset;
      %   end
      %   if ~isempty(eegdat)
      %     ax.UserData.eeglines.data.y{1} = me.filterEEG(eegdat, ...
      %       ax.UserData.ch_offset, hp, lp, ax.UserData.eegfs__Hz);          
      %     [ax.UserData.eeglines.h_and_l.h_line{1}.Visible] = deal('on');
      %     ax.UserData.eeglines.force_rerender = true;
      %     ax.UserData.eeglines.renderData();          
      %   end
      % elseif ismember(eegid,ax.UserData.photom.chanid)          
      %   % if isfield(ax.UserData,'dat') && isfield(ax.UserData.dat,eegid) && ~isempty(ax.UserData.dat.(eegid)) && (~isempty(hp) || ~isempty(lp))
      %   %   ax.UserData.photom.plot{eegid}.data.y{1} = me.filterEEG( ...
      %   %     ax.UserData.dat.(eegid), ax.UserData.photom.offset(eegid), ...
      %   %     hp, lp, me.data.PHOTOMfs__hz);
      %   % end
      %   ax.UserData.photom.plot{eegid}.force_rerender = true;
      %   ax.UserData.photom.plot{eegid}.renderData();          
      %   [ax.UserData.photom.plot{eegid}.h_and_l.h_line{1}.Visible] = deal('on');
      % else
      %   if endsWith(eegid,'_org')
      %     eegid = extractBefore(eegid,'_org');
      %     if ismember(eegid,ax.UserData.photom.chanid)
      %       ax.UserData.photom.plot_org{eegid}.force_rerender = true;
      %       ax.UserData.photom.plot_org{eegid}.renderData();          
      %       [ax.UserData.photom.plot_org{eegid}.h_and_l.h_line{1}.Visible] = deal('on');
      %     end
      %   end
      % end

    end

    function setChannelLabel(me, ch, label, plotorder)
      if ~exist('plotorder','var')
        plotorder = [];
      end
      label = string(label);
      if isnumeric(ch)
        chmask = ch > height(me.chlabel);
        newid  = arrayfun(@(x) "Ch"+num2str(x), ch(chmask));
        warning off
        me.chlabel.ChannelID(chmask) = newid;
        warning on
        chmask = ch >= 0 & ch <= height(me.chlabel);
        me.chlabel.label(ch(chmask)) = label(chmask);
        if ~isempty(plotorder)
          me.chlabel.plotorder(ch(chmask)) = plotorder(chmask);
        end
      else
        if ischar(ch) || iscell(ch)
          ch = string(ch);
        end
        [chmask, chidx] = ismember(ch, me.chlabel.ChannelID);
        me.chlabel.label(chidx(chmask)) = label(chmask);
        if ~isempty(plotorder)
          me.chlabel.plotorder(chidx(chmask)) = plotorder(chmask);
        end
        newidx = height(me.chlabel) + (1:sum(~chmask));
        warning off
        me.chlabel.ChannelID(newidx) = ch(~chmask);
        me.chlabel.label(newidx)     = label(~chmask);
        if ~isempty(plotorder)
          me.chlabel.plotorder(newidx) = plotorder(~chmask);
        end
        warning on
      end
      pmask = me.chlabel.plotorder == 0;
      me.chlabel.plotorder(pmask) = max(me.chlabel.plotorder) + (1:sum(pmask))';
    end
    
    function out = plotEEG(me, ax, cfg)
      % % arguments
      % %   me
      % %   ax
      % %   cfg.chan    {mustBeNumeric} = ~me.is_multichan;
      % %   cfg.hotkeys   = '';
      % %   cfg.photom    = false;
      % %   cfg.parfeval  = false;
      % %   cfg.plotcfg   = struct();
      % % end
      if isempty(me.data), out = []; return; end
      if ~exist('cfg','var')
        cfg = struct();
      end      
      if ~isfield(cfg,'chan')
        cfg.chan = ~me.is_multichan;
      end
      if ~isfield(cfg,'hotkeys')
        cfg.hotkeys = '';
      end
      if ~isfield(cfg,'photom')
        cfg.photom = false;
      end
      if ~isfield(cfg,'parfeval') || isempty(which('backgroundPool'))
        cfg.parfeval = false;
      end
      
      cfg.plot_multichan = numel(cfg.chan) > 1 || ...
                       (me.is_multichan && cfg.chan == 0) || ...
                       (cfg.photom && me.has_photom);
      if ~cfg.plot_multichan  % single chan
        cfg.chan = max(cfg.chan,1);
      end

      if cfg.parfeval
        F_bgGet = parfeval(backgroundPool, @me.getBaseEEG, 1, cfg.chan, cfg); 
        out     = afterAll(F_bgGet, @(x) me.plotEEGFuture(x, ax, cfg), 1);
      else
        baseEEG = me.getBaseEEG(cfg.chan, cfg);
        out     = me.plotEEGFuture(baseEEG, ax, cfg);
      end
      
      % % % Allow multiple axes input: avoid recalculating EEG
      % % H = cell(size(ax));
      % % for aa = 1:numel(ax)
      % %   ax_ = ax(aa);
      % % 
      % %   % Plotting commands can mess with our axis appearance
      % %   axcfg = me.saveAxAppearance(ax_);
      % % 
      % %   if cfg.plot_multichan
      % %     if ~isfield(cfg, 'plotcfg')
      % %       plotcfg = struct();
      % %     elseif numel(cfg.plotcfg) == 1
      % %       plotcfg = cfg.plotcfg;
      % %     else
      % %       plotcfg = cfg.plotcfg(aa);
      % %     end
      % %     plotcfg.eegbase_cfg = cfg;
      % %     H{aa} = me.plotMultiEEG(ax_, baseEEG, plotcfg);     
      % %   else
      % %     H{aa} = me.plotSingleEEG(ax_, baseEEG, cfg.chan);      
      % %   end
      % % 
      % %   me.restoreAxAppearance(ax_, axcfg);
      % %   me.setEEGContextMenu(ax_, cfg.hotkeys);
      % % end
      % % 
      % % % singleton return
      % % if numel(ax) == 1
      % %   H = H{1};
      % % end
    end

    function H = plotPhotometry(me, ax, chan, cfg)
      GCAMP = ["GCaMP","GCaMP2"];
      RCAMP = ["RCaMP","RCaMP2"];
      
      if isempty(me.data), H = []; return; end
      if ~exist('chan','var') || chan == "all"
        chan = [GCAMP(me.has_gcamp), RCAMP(me.has_rcamp)];
      end
      if ~exist('cfg','var')
        cfg = struct();
      end      
      if ~isfield(cfg,'hotkeys')
        cfg.hotkeys = '';
      end
     
      % Plotting commands can mess with our axis appearance
      axcfg = me.saveAxAppearance(ax);
      
      if numel(chan) == 1
        H = me.plotSinglePhotm(ax, me.getPhotom(chan));      
      else
        H = me.plotMultiPhotm(ax, me.getPhotom(chan));      
      end
            
      me.restoreAxAppearance(ax, axcfg);
      me.setPhotomContextMenu(ax, cfg.hotkeys);
    end
    
    function out = plotSpectro(me, ax, cfg)   
      if isempty(me.data), out = []; return; end
      if ~exist('cfg','var')
        cfg = struct();
      end      
      if ~isfield(cfg,'chan')
        cfg.chan = ~me.is_multichan;
      end
      if ~isfield(cfg,'merged')
        cfg.merged = false;
      end
      if ~isfield(cfg,'hotkeys')
        cfg.hotkeys = '';
      end
      if ~isfield(cfg,'parfeval') || isempty(which('backgroundPool'))
        cfg.parfeval = false;
      end
      if ~isfield(cfg,'maxfreq')
        cfg.maxfreq = inf;
      end
      if ~isfield(cfg,'wfilt2')
        cfg.wfilt2 = [];
      end
      if ~isfield(cfg,'qlim')
        cfg.qlim = [1e-4 0.999];
      end
      if ~isfield(cfg,'cmap')
        cfg.cmap = sunlab.utils.fake_cmap_gamma(@jet,256,0.55);
      end
      cfg.toffset__s = me.toffset;      
      
      cfg.is_multispectro = ~cfg.merged && me.is_multichan && ...
                        (numel(cfg.chan) > 1 || cfg.chan == 0);
      if ~cfg.is_multispectro && ~cfg.merged
        % single channel mode
        cfg.chan = max(cfg.chan,1);
      end
                      
      if cfg.parfeval
        F_bgGet = parfeval(backgroundPool, @me.getBaseSpectro, 1, cfg.chan, cfg); 
        out = afterAll(F_bgGet, @(x) me.plotSpectroFuture(x, ax, cfg), 1);
      else
        baseSpectro = me.getBaseSpectro(cfg.chan, cfg);
        out = me.plotSpectroFuture(baseSpectro, ax, cfg);
      end
     
      % % % Plot on multiple ax: save time and memory regenerating data
      % % H = cell(size(ax));
      % % for aa = 1:numel(ax)
      % %   ax_ = ax(aa);
      % %   % Plotting commands can mess with our axis appearance
      % %   axcfg = me.saveAxAppearance(ax_);
      % % 
      % %   if is_multispectro
      % %     H{aa} = me.plotMultiSpectro(ax_, baseSpectro, cfg);      
      % %   else
      % %     H{aa} = me.plotSingleSpectro(ax_, baseSpectro, cfg);
      % %   end
      % % 
      % %   me.restoreAxAppearance(ax_, axcfg);
      % %   me.setSpectroContextMenu(ax_, cfg.hotkeys);
      % %   me.scaleSpectro(ax_, cfg.qlim, cfg.cmap);
      % %   me.showSpectro(ax_, 'base', true, cfg.wfilt2);
      % % end
      % % 
      % % % singleton return
      % % if numel(ax) == 1
      % %   H = H{1};
      % % end      
    end

    function varargout = plotPulso(me, ax, cfg)   
      if isempty(me.data), varargout{1} = []; return; end
      if ~exist('cfg','var')
        cfg = struct();
      end      
      if ~isfield(cfg,'chan')
        cfg.chan = ~me.is_multichan;
      end
      if ~isfield(cfg,'hotkeys')
        cfg.hotkeys = '';
      end      
      if ~isfield(cfg,'parfeval') || isempty(which('backgroundPool'))
        cfg.parfeval = false;
      end      
      
      cfg.is_multi = numel(cfg.chan) > 1 || ...
                       (me.is_multichan && cfg.chan == 0);
      if ~cfg.is_multi
        % single channel mode
        cfg.chan = max(cfg.chan,1);
      end

      if cfg.parfeval
        F_bgGet  = parfeval(backgroundPool, @me.getPulso, 1, cfg.chan, cfg); 
        varargout{1} = afterAll(F_bgGet, @(x) me.plotPulsoFuture(x, ax, cfg), 2);
        varargout{2} = [];
      else
        pulsogram = me.getPulso(cfg.chan, cfg);
        [varargout{1}, varargout{2}] = me.plotPulsoFuture(pulsogram, ax, cfg);
      end
            
      % % % Plotting commands can mess with our axis appearance
      % % axcfg = me.saveAxAppearance(ax);
      % % 
      % % if is_multi
      % %   H = me.plotMultiPulso(ax, pulsogram, cfg);      
      % % else
      % %   H = me.plotSinglePulso(ax, pulsogram, cfg);
      % % end
      % % 
      % % me.restoreAxAppearance(ax, axcfg);
      % % me.setPulsoContextMenu(ax, cfg.hotkeys);
    end
    
    function replotRowerRanges(me, ax, cfg, replot_ids)
      if ~isfield(ax.UserData,'plots'), return; end
      sbase = [];
      cbase = [];
      for ii = replot_ids(:)'
        if ii < 1 || ii > numel(ax.UserData.plots), continue; end
        [datS, sbase, cbase] = me.getPowerRange1(sbase, cbase, cfg, cfg.settings{ii});
        if ~isempty(datS)
          [~,chtable] = me.getChannelLabel(1:size(datS.data,1));
          [~,plotorder] = sortrows(chtable,'plotorder');          
          for ch = 1:size(datS.data,1)
            xdata  = ax.UserData.plots{ii}.patch(ch).XData;
            ydata  = ax.UserData.plots{ii}.patch(ch).YData;          
            newy   = datS.data(plotorder(ch),:)/ax.UserData.ch_scale(ch) + ax.UserData.ch_offset(ch);
            ax.UserData.plots{ii}.patch(ch).XData = [xdata(1) datS.time xdata(end)];
            ax.UserData.plots{ii}.patch(ch).YData = [ydata(1) newy      ydata(end)];
          end
        end
      end      
    end
    
    function [H, cfg] = plotPowerRanges(me, ax, cfg) 
      if isempty(me.data), H = []; return; end
      if ~exist('cfg','var')
        cfg = struct();
      end      
      if ~isfield(cfg,'chan')
        cfg.chan = ~me.is_multichan;
      end
      if ~isfield(cfg,'hotkeys')
        cfg.hotkeys = '';
      end      
      cfg.toffset__s = me.toffset;
      
      % Plotting commands can mess with our axis appearance
      axcfg = me.saveAxAppearance(ax);
            
      if cfg.chan == 0
        plotfun = @plotMultiPowerRanges;
      else
        % FIXME
        ax.UserData.setChannelLabel = @() [];
        plotfun = @(~,~,~,~,~) []; %@plotSinglePowerRanges;
      end
      
      % Pre-processing: Spectral, Coastline
      sbase = [];
      cbase = [];            
      for ii = numel(cfg.settings):-1:1
        [datS, sbase, cbase] = me.getPowerRange1(sbase, cbase, cfg, cfg.settings{ii});
        if ~isempty(datS)
          H = plotfun(me, ax, datS, ii, cfg);   
        end
      end
      
      me.restoreAxAppearance(ax, axcfg);
      me.setPowerRangesContextMenu(ax, cfg.hotkeys);
    end

    function H = plotHFOHist(me, ax, hcfg, chan)   
      if isempty(me.data), H = []; return; end      
      if ~exist('chan','var')
        chan = ~me.is_multichan;
      end
      chan = 1;
      
      % Plotting commands can mess with our axis appearance
      axcfg = me.saveAxAppearance(ax);
            
      H = me.plotSingleHFOHist(ax, me.getBaseHFOHist(chan, hcfg));
      
      me.restoreAxAppearance(ax, axcfg);
    end
    
    function showEEG(me, ax, eegid, hp, lp)
      
      if ~exist('hp','var'), hp = []; end
      if ~exist('lp','var'), lp = []; end
      
      if startsWith(eegid,'Ch')
        if isfield(ax.UserData,'eeglines')
          ch = str2double(eegid(3:end));
          if ~isnan(ch) && ch <= numel(ax.UserData.eeglines.h_and_l.h_line{1})
            ax.UserData.eeglines.h_and_l.h_line{1}(ch).Visible = 'on';
          end
        end
        ax.UserData.eeglines.force_rerender = true;
        ax.UserData.eeglines.renderData();          
      elseif strcmp(eegid,'filteeg')
        eegdat = [];
        if isfield(ax.UserData,'dat') && isfield(ax.UserData.dat,'filteeg')
          eegdat = ax.UserData.dat.filteeg;
        elseif isfield(ax.UserData,'eegbase_cfg')
          eegbase = me.getBaseEEG(ax.UserData.eegbase_cfg.chan, ax.UserData.eegbase_cfg);
          eegdat  = 1e6*eegbase.EEG_filt .* ax.UserData.ch_scale + ax.UserData.ch_offset;
        end
        if ~isempty(eegdat)
          ax.UserData.eeglines.data.y{1} = me.filterEEG(eegdat, ...
            ax.UserData.ch_offset, hp, lp, ax.UserData.eegfs__Hz);          
          [ax.UserData.eeglines.h_and_l.h_line{1}.Visible] = deal('on');
          ax.UserData.eeglines.force_rerender = true;
          ax.UserData.eeglines.renderData();          
        end
      elseif strcmp(eegid,'raweeg')
        eegdat = [];
        if ~me.has_raweeg, return; end
        if isfield(ax.UserData,'dat') && isfield(ax.UserData.dat,'raweeg')
          eegdat = ax.UserData.dat.raweeg;
        elseif isfield(ax.UserData,'eegbase_cfg')
          eegbase = me.getBaseEEG(ax.UserData.eegbase_cfg.chan, ax.UserData.eegbase_cfg);
          eegdat  = 1e6*eegbase.EEG_raw .* ax.UserData.ch_scale + ax.UserData.ch_offset;
        end
        if ~isempty(eegdat)
          ax.UserData.eeglines.data.y{1} = me.filterEEG(eegdat, ...
            ax.UserData.ch_offset, hp, lp, ax.UserData.eegfs__Hz);          
          [ax.UserData.eeglines.h_and_l.h_line{1}.Visible] = deal('on');
          ax.UserData.eeglines.force_rerender = true;
          ax.UserData.eeglines.renderData();          
        end
      elseif ismember(eegid,ax.UserData.photom.chanid)          
        % if isfield(ax.UserData,'dat') && isfield(ax.UserData.dat,eegid) && ~isempty(ax.UserData.dat.(eegid)) && (~isempty(hp) || ~isempty(lp))
        %   ax.UserData.photom.plot{eegid}.data.y{1} = me.filterEEG( ...
        %     ax.UserData.dat.(eegid), ax.UserData.photom.offset(eegid), ...
        %     hp, lp, me.data.PHOTOMfs__hz);
        % end
        ax.UserData.photom.plot{eegid}.force_rerender = true;
        ax.UserData.photom.plot{eegid}.renderData();          
        [ax.UserData.photom.plot{eegid}.h_and_l.h_line{1}.Visible] = deal('on');
      else
        if endsWith(eegid,'_org')
          eegid = extractBefore(eegid,'_org');
          if ismember(eegid,ax.UserData.photom.chanid)
            ax.UserData.photom.plot_org{eegid}.force_rerender = true;
            ax.UserData.photom.plot_org{eegid}.renderData();          
            [ax.UserData.photom.plot_org{eegid}.h_and_l.h_line{1}.Visible] = deal('on');
          end
        end
      end
      
    end
    
    function hideEEG(me, ax, eegid)
      
      if startsWith(eegid,'Ch')
        if isfield(ax.UserData,'eeglines')
          ch = str2double(eegid(3:end));
          if ~isnan(ch) && ch <= numel(ax.UserData.eeglines.h_and_l.h_line{1})
            ax.UserData.eeglines.h_and_l.h_line{1}(ch).Visible = 'off';
          end
        end
      elseif strcmp(eegid,'filteeg')
        if isfield(ax.UserData,'eeglines')
          [ax.UserData.eeglines.h_and_l.h_line{1}.Visible] = deal('off');
        end
      elseif strcmp(eegid,'raweeg')
        % FIXME: this is incorrect
        if isfield(ax.UserData,'eeglines')
          [ax.UserData.eeglines.h_and_l.h_line{1}.Visible] = deal('off');
        end
      elseif isfield(ax.UserData,'photom') && ismember(eegid,ax.UserData.photom.chanid)      
        [ax.UserData.photom.plot{eegid}.h_and_l.h_line{1}.Visible] = deal('off');
      else
        if endsWith(eegid,'_org')
          eegid = extractBefore(eegid,'_org');
          if isfield(ax.UserData,'photom') && ismember(eegid,ax.UserData.photom.chanid)
            [ax.UserData.photom.plot_org{eegid}.h_and_l.h_line{1}.Visible] = deal('off');
          end
        end
      end
      
    end

    function showPhotometry(me, ax, id)
      if ~isfield(ax.UserData,'photom') || ~isfield(ax.UserData,'dat'), return; end
      idx = find(strcmp(id,ax.UserData.dat.label));
      if ~isempty(idx)
%         ax.UserData.photom.h_and_l.h_line{1}(idx).Visible = 'on';   
        ax.UserData.photom(idx).Visible = 'on';
      end
    end
    
    function hidePhotometry(me, ax, id)
      if ~isfield(ax.UserData,'photom') || ~isfield(ax.UserData,'dat'), return; end
      idx = find(strcmp(id,ax.UserData.dat.label));
      if ~isempty(idx)
%         ax.UserData.photom.h_and_l.h_line{1}(idx).Visible = 'off';      
        ax.UserData.photom(idx).Visible = 'off';
      end
    end
        
    function showSpectro(me, ax, spectid, normspec, wfilt2)
      if ~isfield(ax.UserData,spectid) || isempty(ax.UserData.(spectid)), return; end
      cdata = ax.UserData.(spectid).spectroP;
      for cc = 1:size(cdata,3)
        ch = ax.UserData.plotorder(cc);
        cdata_ = cdata(:,:,ch);
        if normspec
          cdata_ = cdata_ - mean(cdata_,2);
        end
        if exist('wfilt2','var') && ~isempty(wfilt2) && any(wfilt2>1)
          cdata_ = wiener2(cdata_,wfilt2);
        end
        ax.UserData.spectroplot(cc).CData = cdata_;
      end
      me.scaleSpectro(ax, 1);
%       ax.CLim = quantile(cdata(:),[0.001 0.999]);      
    end

    function setPowerRangeAlpha(me, ax, val, id)
      if ~isfield(ax.UserData,'plots') || ...
          id <= 0 || id > numel(ax.UserData.plots) || ...
          isempty(ax.UserData.plots{id})
        return;
      end
      [ax.UserData.plots{id}.patch.FaceAlpha] = deal(val);
    end
    
    function showPowerRanges(me, ax, id)
      if ~isfield(ax.UserData,'plots') || ...
          id <= 0 || id > numel(ax.UserData.plots) || ...
          isempty(ax.UserData.plots{id})
        return;
      end
      [ax.UserData.plots{id}.patch.Visible] = deal('on');
    end
    
    function hidePowerRanges(me, ax, id)
      if ~isfield(ax.UserData,'plots') || ...
          id <= 0 || id > numel(ax.UserData.plots) || ...
          isempty(ax.UserData.plots{id})
        return;
      end
      [ax.UserData.plots{id}.patch.Visible] = deal('off');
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

      elseif ~isfield(ax.UserData, 'ch_offset') || numel(ax.UserData.ch_offset) == 1
        me.scaleSingleAx(ax, scaler);        
      else
        % eegid = {'raweeg','filteeg'};
        me.scaleMultiChAx(ax, scaler, 'eeglines');
      end      
    end
    
    function scaleSingleEEG(me, ax, scaler, id)   
      H = ax.UserData;
      if startsWith(id,'Ch')
        ch = str2double(id(3:end));
        if ~isfield(H,'filteeg'), return; end
        if isnan(ch) || ch > numel(H.filteeg.h_and_l.h_line{1}), return; end
        if scaler == 0
          scaler = 1 / H.ch_scale(ch);
        end
        dat = H.filteeg.data.y{1}(:,ch);
        dat = (dat - H.ch_offset(ch)) * scaler;
        ax.UserData.ch_scale(ch) = ax.UserData.ch_scale(ch) * scaler;

        % Update plot
        H.filteeg.data.y{1}(:,ch) = dat + H.ch_offset(ch);
        H.filteeg.force_rerender = true;
        H.filteeg.renderData();    
        
      elseif ismember(id, H.photom.chanid)        
        if scaler == 0
          scaler = 1 / H.photom.scale(id);
        end
        dat = H.photom.plot{id}.data.y{1};
        dat = (dat - H.photom.offset(id)) * scaler;
        ax.UserData.photom.scale(id) = ax.UserData.photom.scale(id) * scaler;

        % Update plot
        H.photom.plot{id}.data.y{1} = dat + H.photom.offset(id);
        H.photom.plot{id}.force_rerender = true;
        H.photom.plot{id}.renderData();    
      end                        
    end

    function scalePhotom(me, ax, scaler)
      if scaler == 0
        ax.YLimMode = 'auto';
      else
        me.scaleSingleAx(ax, scaler);        
      end      
    end

    function scaleSinglePhotom(me, ax, scaler, id)
      H = ax.UserData;
      idx = find(strcmp(id,H.dat.label));
      if isempty(idx), return; end

      % Update data values
      if scaler == 0    % reset
        scaler = 1 / H.dat.scale(idx);
      end
%       dat = H.photom.data.y{1}(:,idx);
      dat = H.photom(idx).YData;
      dat = (dat + H.dat.offset(idx)) * scaler;
      ax.UserData.dat.scale(idx) = ax.UserData.dat.scale(idx) * scaler;
      
      % Update plot
      H.photom(idx).YData = dat;
%       H.photom.data.y{1}(:,idx) = dat - H.dat.offset(idx);
%       H.photom.force_rerender = true;
%       H.photom.renderData();                    
    end
    
    
    function scaleSpectro(me, ax, scaler, cmap)
      if isempty(scaler) ||  numel(scaler) > 2 || all(scaler == 0), return; end
      
      % Change scaler
%         clim   = ax.CLim;
%         if clim(1) < 0 && clim(2) > 0
%           clim2  = clim / scaler;
%         else
%           cmean  = mean(clim);
%           clim2  = (clim - cmean) / scaler + cmean;
%         end
      if numel(scaler) == 2
        qlim = scaler;
      elseif scaler <= 0      % scale only the lower end
        qlim = ax.UserData.qlim;
        qlim(1) = qlim(1) * abs(scaler);
     else
        qlim = ax.UserData.qlim;
        qlim(1) = qlim(1) * scaler;
        qlim(2) = 1 - ((1-qlim(2)) * scaler);
      end
      qlim = sort(qlim);
      qlim = max(min(qlim,1-eps),eps);
      cdata = {ax.UserData.spectroplot.CData};      
      cdata = cat(3,cdata{:});
      clim2 = quantile(cdata(:), qlim);    
      clim2(1) = min(clim2(1),clim2(2)-100*eps('single'));
      ax.UserData.qlim = qlim;
      ax.CLim = clim2;
      
      % Change colormap
      if exist('cmap','var') && ~isempty(cmap)
        colormap(ax,cmap);
      end
    end
    
    function scalePulso(me, ax, scaler)
      if scaler == 0, return; end
      clim   = ax.CLim;
      if clim(1) < 0 && clim(2) > 0
        clim2  = clim / scaler;
      else
        cmean  = mean(clim);
        clim2  = (clim - cmean) / scaler + cmean;
      end
      ax.CLim = clim2;
    end

    function scalePowerRanges(me, ax, scaler)      
      if scaler == 0
        ax.YLimMode = 'auto';      
      else
        plines = ax.UserData.plots;
        for ii = 1:numel(plines)
          offset = plines{ii}.offset;
          plots  = plines{ii}.patch;
          for jj = 1:numel(plots)
            plots(jj).YData(2:end-1) = (plots(jj).YData(2:end-1) - offset(jj)) * scaler + offset(jj);
          end
          ax.UserData.plots{ii}.scale = ax.UserData.plots{ii}.scale * scaler;
        end        
      end      
    end
    
    function anchorPowerRanges(me, ax, starttime)   
      if ~isfield(ax.UserData,'plots'), return; end
      me.anchorPowerRanges_(ax.UserData.plots, starttime);
    end
    
    function setPowerRangeWidth(me, ax, linewidth, id, highlight)
      if ~isfield(ax.UserData,'plots') || ...
          id <= 0 || id > numel(ax.UserData.plots) || ...
          isempty(ax.UserData.plots{id})
        return;
      end
      me.setLineWidth(ax.UserData.plots{id}.patch, linewidth, highlight)
    end
    
    function setPhotometryWidth(me, ax, linewidth, id, highlight)
      if ~isfield(ax.UserData,'photom') || ~isfield(ax.UserData,'dat'), return; end
      idx = find(strcmp(id,ax.UserData.dat.label));
      if ~isempty(idx)
        me.setLineWidth(ax.UserData.photom(idx), linewidth, highlight)      
      end
    end
    
    function setPhotometryColor(me, ax, color, id)
      if ~isfield(ax.UserData,'photom') || ~isfield(ax.UserData,'dat'), return; end
      idx = find(strcmp(id,ax.UserData.dat.label));
      if ~isempty(idx)
        ax.UserData.photom(idx).EdgeColor = color;
      end        
    end
    
    function setEEGColor(me, ax, color, id, highlight)
      if startsWith(id,'Ch')
        if isfield(ax.UserData,'eeglines')
          ch = str2double(id(3:end));
          if ~isnan(ch) && ch <= numel(ax.UserData.eeglines.h_and_l.h_line{1})
            me.setLineColor(ax.UserData.eeglines.h_and_l.h_line{1}(ch), color, highlight)
          end
        end
      elseif ismember(id,ax.UserData.photom.chanid)
        me.setLineColor(ax.UserData.photom.plot{id}.h_and_l.h_line{1}, color, highlight);
      end        
    end
    

    function cm = setEEGContextMenu(me, ax, mode)
      MENU       = 'hgvcfd.';
      MENU_ITEMS = {
        {'Text', '(h) H expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'h')};
        {'Text', '(g) H shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'g')};
        {'Text', '(v) V expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'v')};
        {'Text', '(c) V shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'c')};
        {'Text', '(f) V expand Photometry', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'f')};
        {'Text', '(d) V shrink Photometry', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'d')};
        {'Separator', 'on'};
      };
      me.setEEGHotKeys(ax, mode);
      cm = me.setContextMenu(ax, MENU, MENU_ITEMS, mode);
    end

    function cm = setPhotomContextMenu(me, ax, mode)
      MENU       = 'hgvc.';
      MENU_ITEMS = {
        {'Text', '(h) H expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'h')};
        {'Text', '(g) H shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'g')};
        {'Text', '(v) V expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'v')};
        {'Text', '(c) V shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'c')};
        {'Separator', 'on'};
      };
      me.setPhotomHotKeys(ax, mode);
      cm = me.setContextMenu(ax, MENU, MENU_ITEMS, mode);   
    end

    function cm = setPulsoContextMenu(me, ax, mode)
      MENU       = 'hgvc.';
      MENU_ITEMS = {
        {'Text', '(h) H expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'h')};
        {'Text', '(g) H shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'g')};
        {'Text', '(v) V expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'v')};
        {'Text', '(c) V shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'c')};
        {'Separator', 'on'};
      };
      me.setPulsoHotKeys(ax, mode);
      cm = me.setContextMenu(ax, MENU, MENU_ITEMS, mode);
      if ~isempty(ax.UserData) && isfield(ax.UserData,'pulsoplot')
        [ax.UserData.pulsoplot.ContextMenu] = deal(ax.ContextMenu);
      end
    end
    
    function cm = setSpectroContextMenu(me, ax, mode)
      MENU       = 'hgvc.';
      MENU_ITEMS = {
        {'Text', '(h) H expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'h')};
        {'Text', '(g) H shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'g')};
        {'Text', '(v) V expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'v')};
        {'Text', '(c) V shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'c')};
        {'Separator', 'on'};
      };
      me.setSpectroHotKeys(ax, mode);
      cm = me.setContextMenu(ax, MENU, MENU_ITEMS, mode);
      if ~isempty(ax.UserData) && isfield(ax.UserData,'spectroplot')
        [ax.UserData.spectroplot.ContextMenu] = deal(ax.ContextMenu);
      end
    end
    
    function cm = setPowerRangesContextMenu(me, ax, mode)
      MENU       = 'hgvc.';
      MENU_ITEMS = {
        {'Text', '(h) H expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'h')};
        {'Text', '(g) H shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'g')};
        {'Text', '(v) V expand', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'v')};
        {'Text', '(c) V shrink', 'MenuSelectedFcn', @(~,~) me.processHotKey(ax,'c')};
        {'Separator', 'on'};
      };      
      me.setPowerRangesHotKeys(ax, mode);
      cm = me.setContextMenu(ax, MENU, MENU_ITEMS, mode);
    end
    
    function haskey = processHotKey(me, ax, event)
      haskey = false;
      if isempty(ax.UserData) || ~isfield(ax.UserData,'hotkey')
        return;
      end      
      
      if ischar(event)
        key = event;
      else        
        key = event.Key;
        if ~isempty(event.Modifier)
          key = [event.Modifier{1},'-',key];
        end
      end
      haskey = ax.UserData.hotkey.isKey(key);
      if haskey
        action = ax.UserData.hotkey(key);
        action();
%       else
%         key
      end
    end
    
    function keymap = setEEGHotKeys(me, ax, keys)
      HOTKEYS = 'hgvcfd[]';
      ACTIONS = {
        {'h', @() me.hexpandAx(ax,2)};
        {'g', @() me.hexpandAx(ax,0.5)};
        {'v', @() me.scaleEEG(ax,2)};
        {'c', @() me.scaleEEG(ax,0.5)};
        {'f', @() me.scalePhotom(ax,2)};
        {'d', @() me.scalePhotom(ax,0.5)};
        {{'leftbracket',        @() me.hshiftAx(ax,-0.1)};
         {'leftarrow',          @() me.hshiftAx(ax,-0.1)};
         {'shift-leftbracket',  @() me.hshiftAx(ax,-1/3)};
         {'shift-leftarrow',    @() me.hshiftAx(ax,-1/3)}};
        {{'rightbracket',       @() me.hshiftAx(ax,0.1)};
         {'rightarrow',         @() me.hshiftAx(ax,0.1)};
         {'shift-rightbracket', @() me.hshiftAx(ax,1/3)};
         {'shift-rightarrow',   @() me.hshiftAx(ax,1/3)}};
%         {{'1', @() me.hshiftAx(ax,0.1)};
%          {'2', @() me.hshiftAx(ax,0.1)};
%          {'3', @() me.hshiftAx(ax,1/3)};
%          {'4', @() me.hshiftAx(ax,0.1)};
%          {'5', @() me.hshiftAx(ax,1/3)};
%          {'6', @() me.hshiftAx(ax,0.1)};
%          {'7', @() me.hshiftAx(ax,1/3)};
%          {'8', @() me.hshiftAx(ax,0.1)};
%          {'9', @() me.hshiftAx(ax,1/3)};
%          {'0', @() me.hshiftAx(ax,1/3)}};
      };
      keymap = me.setHotKeys(ax, HOTKEYS, ACTIONS, keys);
    end

    function keymap = setPhotomHotKeys(me, ax, keys)
      HOTKEYS = 'hgvc[]';
      ACTIONS = {
        {'h', @() me.hexpandAx(ax,2)};
        {'g', @() me.hexpandAx(ax,0.5)};
        {'v', @() me.scalePhotom(ax,sqrt(2))};
        {'c', @() me.scalePhotom(ax,sqrt(0.5))};
        {{'leftbracket',        @() me.hshiftAx(ax,-0.1)};
         {'leftarrow',          @() me.hshiftAx(ax,-0.1)};
         {'shift-leftbracket',  @() me.hshiftAx(ax,-1/3)};
         {'shift-leftarrow',    @() me.hshiftAx(ax,-1/3)}};
        {{'rightbracket',       @() me.hshiftAx(ax,0.1)};
         {'rightarrow',         @() me.hshiftAx(ax,0.1)};
         {'shift-rightbracket', @() me.hshiftAx(ax,1/3)};
         {'shift-rightarrow',   @() me.hshiftAx(ax,1/3)}};
      };
      keymap = me.setHotKeys(ax, HOTKEYS, ACTIONS, keys);
    end

    function keymap = setPulsoHotKeys(me, ax, keys)
      HOTKEYS = 'hgvc[]';
      ACTIONS = {
        {'h', @() me.hexpandAx(ax,2)};
        {'g', @() me.hexpandAx(ax,0.5)};
        {'v', @() me.scalePulso(ax,sqrt(2))};
        {'c', @() me.scalePulso(ax,sqrt(0.5))};
        {{'leftbracket',        @() me.hshiftAx(ax,-0.1)};
         {'leftarrow',          @() me.hshiftAx(ax,-0.1)};
         {'shift-leftbracket',  @() me.hshiftAx(ax,-1/3)};
         {'shift-leftarrow',    @() me.hshiftAx(ax,-1/3)}};
        {{'rightbracket',       @() me.hshiftAx(ax,0.1)};
         {'rightarrow',         @() me.hshiftAx(ax,0.1)};
         {'shift-rightbracket', @() me.hshiftAx(ax,1/3)};
         {'shift-rightarrow',   @() me.hshiftAx(ax,1/3)}};
      };
      keymap = me.setHotKeys(ax, HOTKEYS, ACTIONS, keys);
    end

    function keymap = setSpectroHotKeys(me, ax, keys)
      HOTKEYS = 'hgvc[]';
      ACTIONS = {
        {'h', @() me.hexpandAx(ax,2)};
        {'g', @() me.hexpandAx(ax,0.5)};
        {{'v',       @() me.scaleSpectro(ax,4)};
         {'shift-v', @() me.scaleSpectro(ax,-2)}};
        {{'c',       @() me.scaleSpectro(ax,1/4)};
         {'shift-c', @() me.scaleSpectro(ax,-1/2)}};
        {{'leftbracket',        @() me.hshiftAx(ax,-0.1)};
         {'leftarrow',          @() me.hshiftAx(ax,-0.1)};
         {'shift-leftbracket',  @() me.hshiftAx(ax,-1/3)};
         {'shift-leftarrow',    @() me.hshiftAx(ax,-1/3)}};
        {{'rightbracket',       @() me.hshiftAx(ax,0.1)};
         {'rightarrow',         @() me.hshiftAx(ax,0.1)};
         {'shift-rightbracket', @() me.hshiftAx(ax,1/3)};
         {'shift-rightarrow',   @() me.hshiftAx(ax,1/3)}};
      };
      keymap = me.setHotKeys(ax, HOTKEYS, ACTIONS, keys);
    end

    function keymap = setPowerRangesHotKeys(me, ax, keys)
      HOTKEYS = 'hgvc';
      ACTIONS = {
        {'h', @() me.hexpandAx(ax,2)};
        {'g', @() me.hexpandAx(ax,0.5)};
        {'v', @() me.scalePowerRanges(ax,sqrt(2))};
        {'c', @() me.scalePowerRanges(ax,sqrt(0.5))};
        {{'leftbracket', @() me.hshiftAx(ax,-0.1)};
         {'leftarrow',   @() me.hshiftAx(ax,-0.1)};
         {'shift-leftbracket', @() me.hshiftAx(ax,-1/3)};
         {'shift-leftarrow',   @() me.hshiftAx(ax,-1/3)}};
        {{'rightbracket', @() me.hshiftAx(ax,0.1)};
         {'rightarrow',   @() me.hshiftAx(ax,0.1)};
         {'shift-rightbracket', @() me.hshiftAx(ax,1/3)};
         {'shift-rightarrow',   @() me.hshiftAx(ax,1/3)}};
      };
      keymap = me.setHotKeys(ax, HOTKEYS, ACTIONS, keys);
    end
    
  end
  
  methods (Static)

    function sax = saveAxAppearance(ax)
      warning off
      sax = struct(ax);
      warning on
    end
    
    function restoreAxAppearance(ax, sax)
      FF = sunlab.seizurego.TDTPlotter.AX_APPEARANCE_FIELDS;
      for ff = 1:numel(FF)
        ax.(FF{ff}) = sax.(FF{ff});
      end
      
      % XTick appearance
      if strcmp(sax.XTickLabelMode,'manual') && isempty(sax.XTickLabel)
        ax.XTickLabel = {};
      elseif isa(ax,'NumericRuler')
        ax.XAxis.Exponent = 0;
        xtickformat(ax,'%g');
      end      
    end
    
    function cm = setContextMenu(ax, menu, menucfg, choice)
      [~,sel] = ismember(choice, menu);
      valid   = sel > 0;
      choice  = choice(valid);
      sel     = menucfg(sel(valid));
      cm.mnu  = uicontextmenu(ancestor(ax,'figure'));
      extras  = {};
      for ii = 1:numel(sel)
        if strcmp(sel{ii}{1},'Text')
          cm.mui(ii) = uimenu(cm.mnu, sel{ii}{:}, extras{:});
          extras = {};
        else
          extras = sel{ii};
        end
      end
      ax.ContextMenu = cm.mnu;      
    end
    
    function keymap = setHotKeys(ax, menu, actions, keys)
      [~,sel] = ismember(keys, menu);
      valid   = sel > 0;
      keys    = keys(valid);
      sel     = actions(sel(valid));
      
      if ~isempty(ax.UserData) || ~isfield(ax.UserData,'hotkey')
        keymap = containers.Map();
      else
        keymap = ax.UserData.hotkey;
      end
      for ii = 1:numel(sel)
        if iscell(sel{ii}{1})
          for kk = 1:numel(sel{ii})
            keymap(sel{ii}{kk}{1}) = sel{ii}{kk}{2};
          end
        else
          keymap(sel{ii}{1}) = sel{ii}{2};
        end
      end
      ax.UserData.hotkey = keymap;
    end
    
    function hexpandAx(ax, scale)
      if exist('event','var')
        curpt = get(ax,'CurrentPoint');
      else
        curpt = mean(ax.XLim);        
      end
      xlim  = ax.XLim - curpt(1);
      xlim  = xlim / scale;
      ax.XLim = xlim + curpt(1);      
    end
    
    function hshiftAx(ax, shift)
      xl = xlim(ax);
      dx = diff(xl) * shift;
      xlim(ax, xl + dx);
    end
        
  end
  
  
  methods (Access = protected)
    
    function H = plotEEGFuture(me, baseEEG, ax, cfg)

      % Save axes appearance
      axcfg = cell(size(ax));
      for aa = 1:numel(ax)
        axcfg{aa} = me.saveAxAppearance(ax(aa));
      end

      % Plot new data
      if cfg.plot_multichan
        if ~isfield(cfg, 'plotcfg')
          plotcfg = struct();
        else
          plotcfg = cfg.plotcfg;
        end
        if numel(plotcfg) ~= numel(ax)
          plotcfg = repmat(plotcfg,1,numel(ax));
        end
        [plotcfg.eegbase_cfg] = deal(cfg);
        H = me.plotMultiEEG(ax, baseEEG, plotcfg);     
      else
        H = me.plotSingleEEG(ax, baseEEG, cfg.chan);      
      end

      % Restore axis appearance
      for aa = 1:numel(ax)
        ax_ = ax(aa);
        me.restoreAxAppearance(ax_, axcfg{aa});
        me.setEEGContextMenu(ax_, cfg.hotkeys);
      end
      
      % singleton return
      if numel(ax) == 1 && iscell(H)
        H = H{1};
      end

    end

    function H = plotSpectroFuture(me, baseSpectro, ax, cfg)

      % baseSpectro = fetchOutputs(F);

      % Plot on multiple ax: save time and memory regenerating data
      H = cell(size(ax));
      for aa = 1:numel(ax)
        ax_ = ax(aa);
        % Plotting commands can mess with our axis appearance
        axcfg = me.saveAxAppearance(ax_);
                
        if cfg.is_multispectro
          H{aa} = me.plotMultiSpectro(ax_, baseSpectro, cfg);      
        else
          H{aa} = me.plotSingleSpectro(ax_, baseSpectro, cfg);
        end
        
        me.restoreAxAppearance(ax_, axcfg);
        me.setSpectroContextMenu(ax_, cfg.hotkeys);
        me.scaleSpectro(ax_, cfg.qlim, cfg.cmap);
        me.showSpectro(ax_, 'base', true, cfg.wfilt2);
      end

      % singleton return
      if numel(ax) == 1
        H = H{1};
      end      

    end


    function [H, pulsogram] = plotPulsoFuture(me, pulsogram, ax, cfg)

      % Plotting commands can mess with our axis appearance
      axcfg = me.saveAxAppearance(ax);

      if cfg.is_multi
        H = me.plotMultiPulso(ax, pulsogram, cfg);      
      else
        H = me.plotSinglePulso(ax, pulsogram, cfg);
      end

      me.restoreAxAppearance(ax, axcfg);
      me.setPulsoContextMenu(ax, cfg.hotkeys);    
    
    end

    function [datS, sbase, cbase] = getPowerRange1(me, sbase, cbase, cfg, psettings)
      
      DEFAULT_SCALE = 32;

      if psettings.mode ~= "dc"
        if isempty(sbase)
          sbase = me.getPowerRangeSpectroBase(cfg);
        end
        if isempty(cbase)
          cbase = me.getPowerRangeCoastlineBase(cfg);
        end
      end
            
      switch psettings.mode
        case "hfo_fast_ripple"
          fdat = me.filterSpectro(sbase, [250 500], psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "hfo_ripple"
          fdat = me.filterSpectro(sbase, [80 200], psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "hfo_combined"
          fdat = me.filterSpectro(sbase, [80 500], psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "betagamma"
          fdat = me.filterSpectro(sbase, [10 60], psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "gamma"
          fdat = me.filterSpectro(sbase, [40 80], psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "beta"
          fdat = me.filterSpectro(sbase, [10 40], psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "theta"
          fdat = me.filterSpectro(sbase, [0 10], psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "spectral_band"
          fdat = me.filterSpectro(sbase, psettings.frange, psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "total_spectral_power"
          fdat = me.filterSpectro(sbase, [0 Inf], psettings);
          datS = struct('time', sbase.spectroT, 'data', fdat, 'ch_scale', DEFAULT_SCALE);
        case "total_coastline"
          if isfield(me.data,'PulseFreq__hz')
            sniplen = 1000/me.data.PulseFreq__hz;
          else
            sniplen = 100; % FIXME
          end
          fdat = me.filterCoastline(cbase, [0 sniplen], psettings);
          datS = struct('time', cbase.pulseOn__sec, 'data', fdat, 'ch_scale', DEFAULT_SCALE);            
        case "pulso_band_coastline"
          fdat = me.filterCoastline(cbase, psettings.trange, psettings);
          datS = struct('time', cbase.pulseOn__sec, 'data', fdat, 'ch_scale', DEFAULT_SCALE);            
        case "immediate_coastline"            
          fdat = me.filterCoastline(cbase, [0 20], psettings);
          datS = struct('time', cbase.pulseOn__sec, 'data', fdat, 'ch_scale', DEFAULT_SCALE);            
        case "secondary_coastline"
          fdat = me.filterCoastline(cbase, [20 60], psettings);
          datS = struct('time', cbase.pulseOn__sec, 'data', fdat, 'ch_scale', DEFAULT_SCALE);            
        case "dc"
          if me.has_raweeg
            dcbase = me.getBaseEEG(0, struct('src','raw'));
            [fdat, dcfs] = me.filterEEGDC(dcbase.EEG_raw, me.data.EEGfs__hz);
            ts = (0:size(fdat,2)-1) / dcfs;
            tt = ts + me.data.EEG_timestamp(1);              
            datS = struct('time', tt, 'data', fdat, 'ch_scale', 4*DEFAULT_SCALE);
          else
            datS = struct('time', 0:2, 'data', nan(me.data.nChan,3), 'ch_scale', 4*DEFAULT_SCALE);
          end
        otherwise
          datS = [];
      end
    end
    
    function sbase = getPowerRangeSpectroBase(me, cfg)
      sbase = me.getBaseSpectro(cfg.chan, cfg.spectralcfg);
      sbase.spectroP_ = 10.^(sbase.spectroP/10);
      sbase.totalP_   = squeeze(sum(sbase.spectroP_,1))';
      sbase.stimmaskF = false(size(sbase.spectroF));
      if isfield(me.data,'PulseFreq__hz') && me.data.PulseFreq__hz
        if ~isfield(cfg,'stimlockbw__hz'), cfg.stimlockbw__hz = 2; end
        stimfs = me.data.PulseFreq__hz;
        nharm = ceil(sbase.spectroF(end) / stimfs);
        for ii = 1:nharm
          fmask = sbase.spectroF > ii*stimfs-cfg.stimlockbw__hz/2 & ...
                  sbase.spectroF < ii*stimfs+cfg.stimlockbw__hz/2;
          sbase.stimmaskF(fmask) = true;
        end  
      end
    end
          
    function cbase = getPowerRangeCoastlineBase(me, cfg) 
      if isfield(me.data,'PulseFreq__hz')
        cfg.pulsocfg.sniplen__ms = max(cfg.pulsocfg.sniplen__ms,1000/me.data.PulseFreq__hz + 20);
      else
        cfg.pulsocfg.sniplen__ms = 120;
      end
        
      cbase = me.getPulso(cfg.chan, cfg.pulsocfg);
      if ndims(cbase.psnip) == 2
        cbase.psnip = reshape(cbase.psnip, [1 size(cbase.psnip)]);
      end
      cbase.psnip_ = smoothdata(cbase.psnip,2,'movmean',4*round(me.data.EEGfs__hz/1000/2)+1);
      cbase.psnip_ = abs(diff(cbase.psnip_,1,2));
      cbase.pulseOn__sec = cbase.pulseOn__sec(:)';
      
      if isfield(me.data,'PulseFreq__hz')      
        tmask        = cbase.pulseT__ms < 1000/me.data.PulseFreq__hz;
        cbase.total_ = squeeze(sum(cbase.psnip_(:,tmask(1:end-1),:),2));
      else
        cbase.total_ = squeeze(sum(cbase.psnip_,2));
      end            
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
      hfohist.histT = hfohist.histT(1:end-1) + binsz/2 + me.data.DivergentPoint__sec;      
    end
    
    function updateMarker_(me, markerid, value)
      valid = ishandle(me.markers.(markerid));
      me.markers.(markerid) = me.markers.(markerid)(valid);
      if ~isempty(me.markers.(markerid))
        [me.markers.(markerid).XData] = deal(value);
      end
    end
    
    function showMarker_(me, markerid, show)
      if ~iscell(markerid), markerid = {markerid}; end      
      for ii = 1:numel(markerid)
        valid = ishandle(me.markers.(markerid{ii}));
        me.markers.(markerid{ii}) = me.markers.(markerid{ii})(valid);
        if ~isempty(me.markers.(markerid{ii}))
          if show
            [me.markers.(markerid{ii}).Visible] = deal('on');
          else
            [me.markers.(markerid{ii}).Visible] = deal('off');
          end
        end
      end
    end

    function updateXLine_(me, lineid, value)
      valid = ishandle(me.markers.(lineid));
      me.markers.(lineid) = me.markers.(lineid)(valid);
      if ~isempty(me.markers.(lineid)) && ~isnan(value) && ~isinf(value)
        [me.markers.(lineid).Value] = deal(value);
      end
    end

    function showXLine_(me, lineid, show)
      if ~iscell(lineid), lineid = {lineid}; end   
      for ii = 1:numel(lineid)
        valid = ishandle(me.markers.(lineid{ii}));
        me.markers.(lineid{ii}) = me.markers.(lineid{ii})(valid);
        if ~isempty(me.markers.(lineid{ii}))
          if show
            [me.markers.(lineid{ii}).Visible] = deal('on');
          else
            [me.markers.(lineid{ii}).Visible] = deal('off');
          end
        end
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
    
    function showDurationLine(me, show)
      valid = ishandle(me.markers.szdur);
      me.markers.szdur = me.markers.szdur(valid);
      if ~isempty(me.markers.szdur)
        if show
          [me.markers.szdur.Visible] = deal('on');
        else
          [me.markers.szdur.Visible] = deal('off');
        end
      end
    end
    
    
    function setDefaultCMAP(me)
      clines  = lines(7);
      cppoly  = panpolybi(7);
      me.cmap.raw     = [0.9 0.9 0.9];
      me.cmap.eeg     = [clines; clines .^ 1/2; clines .^ 2];
      me.cmap.burst   = [1 0.5 0];
      me.cmap.pulse   = [1 0.5 0.5];
      me.cmap.beta    = clines(2,:);
      me.cmap.theta   = clines(4,:);
      me.cmap.ripp    = clines(3,:);
      me.cmap.frip    = clines(6,:);
      me.cmap.szmark  = [0 1 0];
      me.cmap.szstart = [0 0 0];
      me.cmap.szend   = [0.7 0.7 0.7];
      me.cmap.parox   = [0 0.7 0];
      me.cmap.behav   = [0.7 0 0.7];
      me.cmap.begen   = [1 0 0];
      me.cmap.custommarker = [0.7 0 0];
      me.cmap.gcamp   = cppoly(3,:);
      me.cmap.gcamp2  = cppoly(4,:);
      me.cmap.rcamp   = clines(2,:) .^ 0.5;
      me.cmap.rcamp2  = cppoly(2,:);
      me.cmap.gca     = me.cmap.gcamp;
      me.cmap.gca2    = me.cmap.gcamp2;
      me.cmap.rca     = me.cmap.rcamp;
      me.cmap.rca2    = me.cmap.rcamp2;
      me.cmap.isb     = cppoly(6,:);
      me.cmap.power   = [0,0,0; clines([5 6 1 7 4 3],:); clines(2,:) .^ 0.5; clines(2,:)];
    end
    
    
  end
  

  methods (Static, Access=protected)


    function [spectro,scfg] = getSpectro(eeg, fs, scfg)
      spectro = sunlab.eeg.getEEGSpectro(eeg, fs, scfg);
    end
    
    function dat = filterSpectro(S, frange, cfg)
      fs = 1 / median(diff(S.spectroT));
      movWin = round(cfg.movwin__s * fs);
      fmask  = S.spectroF >= frange(1) & S.spectroF <= frange(2);
      if isfield(cfg,'stimlocked') && cfg.stimlocked
        if cfg.stimlocked == 1
          % identify stim-locked response only
          fmask = fmask & S.stimmaskF;
        elseif cfg.stimlocked == -1
          % remove stim-locked response
          fmask = fmask & ~S.stimmaskF;
        end
      end
      dat = squeeze(sum(S.spectroP_(fmask,:,:),1))';
      
      if isfield(cfg,'units')
        switch cfg.units
          case "%total"
            dat = 100 * dat ./ S.totalP_;
          otherwise % dB
            dat = 10*log10(dat+eps);  
        end
      else
        dat = 10*log10(dat+eps);  
      end
      dat = movmean(dat,movWin,2);
    end
    
    function dat = filterCoastline(S, trange, cfg)
      fs     = 1 / median(diff(S.pulseOn__sec));
      movWin = round(cfg.movwin__s * fs);
      nchan  = size(S.psnip_,1);
      if ~isfield(cfg,'use_onset')
        cfg.use_onset = 0;
      end
      if cfg.use_onset
        onset = cfg.onset__ms;
      else
        onset = zeros(1,nchan);
      end
      
      dat = zeros(nchan, size(S.psnip_,3));
      for cc = 1:nchan
        trng   = trange + onset(cc);
        tmask  = S.pulseT__ms >= trng(1) & S.pulseT__ms <= trng(2);        
%         [cc trng sum(tmask)]
        dat(cc,:) = squeeze(sum(S.psnip_(cc,tmask(1:end-1),:),2));
      end
      
      if isfield(cfg,'units')
        switch cfg.units
          case "%total"
            dat  = 100 * dat ./ datT;
          otherwise % dB
            dat = 20*log10(dat+eps);  
        end
      else
        dat = 20*log10(dat+eps);  
      end
      dat = movmean(dat,movWin,2);
      
    end

    function eegdat = filterEEG(eegdat, offset, hp, lp, fs)
      eegdat = eegdat + offset(:);
      eegdat = eegdat';
      if hp
        eegdat = highpass(eegdat, hp, fs, 'ImpulseResponse', 'iir');
      end
      if lp
        eegdat = lowpass(eegdat, lp, fs, 'ImpulseResponse', 'iir');
      end
      eegdat = eegdat - offset';
    end
    
    function anchorPowerRanges_(plines, starttime)      
      for ii = 1:numel(plines)
        plots  = plines{ii}.patch;
        offset = plines{ii}.offset;
        scaler = plines{ii}.scale;
        for jj = 1:numel(plots)
          tpre0 = plots(jj).XData(2:end-1) - starttime;
          tpre0 = tpre0 < 1 & tpre0 >= -21;
          ydata = plots(jj).YData([false; tpre0; false],:);        
          mpre0 = mean(ydata);
          spre0 = std(ydata) / scaler(jj);
          plots(jj).YData(2:end-1) = (plots(jj).YData(2:end-1) - mpre0) / spre0 + offset(jj);
          plots(jj).YData([1 end]) = offset(jj);
          % [ii jj offset(jj) mpre0 mean(plots(jj).YData)]
        end
      end
      drawnow
    end
    

    function [eeg_dc, dcfs] = filterEEGDC(eegraw0, fs)

      ndec   = round(fs/100);
      dcfs   = fs / ndec;      
      
      eeg_dc = cell(size(eegraw0,1),1);
      for cc = 1:size(eegraw0,1)
        eegraw = eegraw0(cc,:);
        rawdc_lp = lowpass(eegraw(:), 1/10, fs, 'ImpulseResponse','iir');
        rawdc_lp  = rawdc_lp';
        
        % rescale data
        lp_scaler = rawdc_lp(:) \ eegraw(:);
        rawdc_lp  = rawdc_lp * lp_scaler;
        
        % TDT setting ~ 1/1200 to 3 hz lowpass
        rawdc_drift  = lowpass(eegraw(:), 1/3600, fs, 'ImpulseResponse','iir');
        rawdc_drift  = rawdc_drift';
        drift_scaler = rawdc_drift(:) \ eegraw(:);
        rawdc_drift  = rawdc_drift * drift_scaler;
        
        eeg_dc{cc} = decimate(double(rawdc_lp-rawdc_drift),ndec);
      end
      eeg_dc = cat(1,eeg_dc{:});

    end


    function setLineWidth(lhandles, linewidth, highlight)
      ax = lhandles(1).Parent;
      [lhandles.LineWidth] = deal(linewidth);      
      if highlight
        lmask = ismember(ax.Children, lhandles);
        uistack(ax.Children(lmask),'top');
      end
    end

    function setLineColor(lhandles, linecolor, highlight)
      ax = lhandles(1).Parent;
      [lhandles.Color] = deal(linecolor);      
      if highlight == 1
        lmask = ismember(ax.Children, lhandles);
        uistack(ax.Children(lmask),'top');
      elseif highlight == -1
        lmask = ismember(ax.Children, lhandles);
        uistack(ax.Children(lmask),'bottom');
      end
    end
    
    function scaleSingleAx(ax, scaler)
      if scaler == 0, ax.YLimMode = 'auto'; return; end
      ylim = ax.YLim;
      midy = mean(ylim);
      ylim = (ylim - midy) / scaler;
      ax.YLim = ylim + midy;      
    end
    
    function scaleMultiChAx(ax, scaler, lineID)
      
      if ischar(lineID), lineID = {lineID}; end

      for ii = 1:numel(lineID)
        if ~isfield(ax.UserData, lineID{ii}) || isempty(ax.UserData.(lineID{ii}))
          continue;
        end        
        
        offset = ax.UserData.ch_offset(:);
        ax.UserData.ch_scale = ax.UserData.ch_scale * scaler;
        for jj = 1:numel(ax.UserData.(lineID{ii}))
          dat = ax.UserData.(lineID{ii})(jj).data.y{1};
          dat = (dat - offset(:)') * scaler;
          ax.UserData.(lineID{ii})(jj).data.y{1} = dat + offset(:)';
          ax.UserData.(lineID{ii})(jj).force_rerender = true;
          ax.UserData.(lineID{ii})(jj).renderData();         
          for cc = 1:numel(ax.UserData.(lineID{ii})(jj).h_and_l.h_line{1})
            ll = ax.UserData.(lineID{ii})(jj).h_and_l.h_line{1}(cc);
            ll.DataTipTemplate.DataTipRows(2).Value = @(x,y) (y-offset(cc))/ax.UserData.ch_scale(cc);    
          end

          % % update raw data
          % if isfield(ax.UserData,'dat')
          %   dat = ax.UserData.dat.(lineID{ii});
          %   dat = (dat - offset) * scaler;
          %   ax.UserData.dat.(lineID{ii}) = dat + offset;        
          % end
        end
      end
    end
        
    function setAxViewableChannels(ax, nCh)
      ax.UserData
      if isfield(ax.UserData, 'setViewableChannels')
        ax.UserData.setViewableChannels(nCh);
      end
    end

  end
end