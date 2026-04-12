classdef InterictalSpikulator < matlab.mixin.Copyable

  properties (Constant)
    VERSION = 'v1.0.3, 2023.9.18';
    FIGSIZE = [1100 860];

    HIGHLIGHT_TEXT  = {'FontSize', 9, 'FontWeight', 'bold', 'ForegroundColor', 'w', 'BackgroundColor', 'k'};
    LABEL_STYLE     = {'FontWeight', 'bold', 'HorizontalAlignment', 'right'};
    AXES_STYLE      = {'ActivePositionProperty', 'position', 'FontSize', 7}; 
    DIRTY_COLOR     = [1 0.7 0.7];
    CLEAN_COLOR     = [0.8 0.8 0.8];    
    DIRTY_CELL      = uistyle("BackgroundColor",[1 0.7 0.7]);
  end  

  properties (SetAccess= protected)
    ui;
    tdtdat;
    recdat;
    procdat;
    interdat;    
    nchan = 6;
    xlink;
    ylink;
    spkbins;
    spkbin_tt;
  end

  methods
    
    function app = InterictalSpikulator(db, recdat, varargin)

      app.loadTDTDat(db, recdat, varargin{:});
      app.initUI();      

      if isempty(app.tdtdat), return; end
      
      app.fillUIExpInfo();
      % app.plotExp();
    end

    function loadTDTDat(app, db, recdat, varargin)

      if isempty(recdat)
        app.nchan  = 6;
        app.tdtdat = [];
        return;

      elseif ischar(recdat) || isstring(recdat)
        if exist(recdat,'file')
          recdat_ = struct();
          [recdat_.tdtfolder,recdat_.recname] = fileparts(string(recdat));
          recdat_.reviewtxt   = "";
          recdat_.ImplantType = "";
          recdat_.ExpGroup    = "";
          recdat  = recdat_;

        else

          if startsWith(recdat,'EXP_')
            expid   = string(recdat);
            recdat  = db.recdb(expid,:);
            [matpath, matfiles] = db.getRecMATSource(expid);
  
            if matpath == ""
              errordlg('Incomplete experiment record. Try re-export from RecManager.', 'Error');
              return;
            end
  
            % open selector
            if numel(matfiles) > 1
              % Indicate segment start time
              [~,list] = fileparts(cellstr(matfiles));
              for mm = 2:numel(list)
                seg      = list{mm}(end);
                list{mm} = sprintf('%s [T%d]', list{mm}, recdat.(['seg_',seg','_start__sec']));
              end        
              [sel,isok] = listdlg('ListString',list, ...
                'Name','Segment', 'SelectionMode', 'single', 'ListSize', [240 120]);
              if ~isok, return; end
              matfiles = matfiles(sel);
            end
          
          else
            szid    = string(recdat);
            expid   = db.szdb.EXPID(szid);
            recdat  = db.recdb(expid,:);
            matfiles = db.getSeizureMATSource(szid);            
          end

          % Fill in essential fields for recdat
          [recdat.tdtfolder, recdat.recname] = fileparts(char(matfiles(1)));
          revfolder = fullfile(recdat.tdtfolder,'RecManager');
          revfiles  = dir(fullfile(revfolder,[recdat.recname,'.reviewed*']));
          if isempty(revfiles)
            recdat.reviewtxt = "";
          else
            [~,~,revtxt] = fileparts(revfiles(1).name);
            recdat.reviewtxt = string(revtxt);
          end      
          
          recdat.ImplantType = db.grandmousetable.ImplantType(recdat.Mouse);
          recdat.ExpGroup    = db.grandmousetable.ExpGroup(recdat.Mouse);
          
        end
      end      
            
      matfile = fullfile(recdat.tdtfolder,recdat.recname);
      fprintf('Loading %s ...\n', matfile);

      app.tdtdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile);     
      sfields    = fieldnames(app.tdtdat.streams);
      rqdata     = startsWith(sfields, {'EEG'});
      eegfield   = sfields(rqdata);
      
      if isempty(eegfield), app.tdtdat = []; app.nchan = 6; return; end
      app.tdtdat = sunlab.tdt.getstreamdata(app.tdtdat, eegfield);

      app.tdtdat.streams = renameStructField(app.tdtdat.streams, eegfield{1}, 'EEG');
      app.nchan  = size(app.tdtdat.streams.EEG.data,1);
      app.recdat = recdat;
            
    end

    function fillUIExpInfo(app)

      if isempty(app.tdtdat), return; end

      app.ui.txt.mouse.String = app.tdtdat.info.mouse;
      app.ui.txt.rec.String   = app.tdtdat.info.blockname;

      app.plotEEG();

      app.ui.btn.proc.BackgroundColor = app.DIRTY_COLOR;
      app.ui.btn.det .BackgroundColor = app.DIRTY_COLOR;

      app.ui.tbl.proc.Enable  = 'on';
      app.ui.btn.proc.Enable  = 'on';

    end


    function initUI(app)
      
      sunlabroot = which('sunlab.app.InterictalSpikulator');
      sunlabroot = fileparts(fileparts(sunlabroot));
      addpath(fullfile(sunlabroot,'icons'));
      
      app.ui = struct();
      ui.fig = figure('Name',['Interical Spikulator - ', app.VERSION], ...
        'NumberTitle','off','MenuBar','none','Toolbar','none');
      ui.fig.Position(2)   = 50; %ui.fig.Position(2) + ui.fig.Position(4) - app.FIGSIZE(2);
      ui.fig.Position(3:4) = app.FIGSIZE;
                  
      warning off
      ui.lay.main      = uix.HBox    ('Parent', ui.fig,      'Padding', 20, 'Spacing', 10);
      ui.lay.maincfg   = uix.VBox    ('Parent', ui.lay.main, 'Padding',  0, 'Spacing', 10);
      ui.lay.mainplots = uix.GridFlex('Parent', ui.lay.main, 'Padding',  0, 'Spacing', 5);
      ui.lay.main.Widths = [300, -1];           
            
      warning on
      app.ui = ui;
      
      app.initUIControls();
      app.initUIPlots();
      
    end

    function initUIControls(app)
      
      ui = app.ui;

      % Overall Framework
      ui.lay.cfghead = uix.VBox  ('Parent', ui.lay.maincfg, 'Padding',  0, 'Spacing',  5);
      ui.pan.cfgproc = uix.Panel ('Parent', ui.lay.maincfg, 'Title',  'Pre-Processing');
      ui.pan.cfgdet  = uix.Panel ('Parent', ui.lay.maincfg, 'Title',  'Spike Detection');
      ui.pan.cfgplot = uix.Panel ('Parent', ui.lay.maincfg, 'Title',  'Plot Controls');
      ui.btn.excel   = uicontrol ('Parent', ui.lay.maincfg, 'Style',  'pushbutton', 'String', 'Export to Excel', ...
        'Enable', 'off', 'FontSize', 10, 'BackgroundColor', [0.7 1 0.7], 'Callback', @app.export2Excel);
      ui.lay.maincfg.Heights = [60, 310, 160, 200, 50];

      ui.lay.cfgproc = uix.VBox ('Parent', ui.pan.cfgproc, 'Padding',  10, 'Spacing',  5);
      ui.lay.cfgdet  = uix.VBox ('Parent', ui.pan.cfgdet,  'Padding',  10, 'Spacing',  5);
      ui.lay.cfgplot = uix.VBox ('Parent', ui.pan.cfgplot, 'Padding',  10, 'Spacing',  5);

      % Meta info
      ui.txt.mouse   = uicontrol  ('Parent', ui.lay.cfghead, 'Style', 'edit', 'String', 'Mouse ID', app.HIGHLIGHT_TEXT{:});
      ui.txt.rec     = uicontrol  ('Parent', ui.lay.cfghead, 'Style', 'text', 'String', 'No Recording Loaded');
      ui.lay.cfghead.Heights = [30 22];

      % Pre-processing parameters
      ui.tbl.proc    = uitable   ('Parent', ui.lay.cfgproc, 'Tag', 'ProcParamse', 'RowName', [], 'Enable', 'off', ...
        'ColumnWidth',           {180, 45, 45}, ...
        'ColumnName',            {'Parameter','Current','<html><body><font color="#A00000"><b>New</b></font></body></html>'}, ...       
        'ColumnFormat',          {'char','numeric','numeric'}, ...       
        'ColumnEditable',        [false false, true], ...
        'CellEditCallback',      @app.ProcTableChanged);
      ui.btn.proc    = uicontrol ('Parent', ui.lay.cfgproc, 'Style', 'pushbutton', 'String', 'Process  ->  Detect  ->  Plot', ...
                                     'BackgroundColor', app.CLEAN_COLOR, 'Callback', @app.runPreprocessing, 'Enable', 'off');
      ui.lay.cfgproc.Heights = [-1 24];

      [~,~,cfg] = sunlab.iis.gaspard_iis_preproc_mod([]);
      ui.tbl.proc.Data = { ...
        'Working sampling rate (hz)',          cfg.working_fs__hz;
        'Butterworth filter order',            cfg.butter_order;
        'Bandpass low cutoff (hz)',            cfg.bandpass__hz(1);
        'Bandpass high cutoff (hz)',           cfg.bandpass__hz(2);
        'Adaptive SD window (ms)',             cfg.adaptive_sdwin__ms;
        'Adaptive SD compression',             cfg.adaptive_sd_weight;
        'dEEG smoothing window (ms)',          cfg.dt_smoothwin__ms;
        'dEEG upslope look-back (ms)',         cfg.up_offset__ms;
        'dEEG downslope look-ahead (ms)',      cfg.down_offset__ms;
        'Teager energy window (ms)',           cfg.teager_win__ms;
        'Pre-spike baseline look-back (ms)',   cfg.base_pre__ms;
        'Post-spike baseline look-ahead (ms)', cfg.base_post__ms;
        };
      ui.tbl.proc.Data(:,3) = ui.tbl.proc.Data(:,2);

      % Detection parameters
      ui.tbl.det    = uitable   ('Parent', ui.lay.cfgdet, 'Tag', 'DetectParams', 'RowName', [], 'Enable', 'off', ...
        'ColumnWidth',           {180, 45, 45}, ...
        'ColumnName',            {'Parameter','Current','<html><body><font color=#A00000><b>New</b></font></body></html>'}, ...       
        'ColumnFormat',          {'char','numeric','numeric'}, ...       
        'ColumnEditable',        [false false, true], ...
        'CellEditCallback',      @app.DetTableChanged);
      ui.btn.det    = uicontrol ('Parent', ui.lay.cfgdet, 'Style', 'pushbutton', 'String', 'Detect  ->  Replot', ...
                                     'BackgroundColor', app.CLEAN_COLOR, 'Callback', @app.runDetection, 'Enable', 'off');
      ui.lay.cfgdet.Heights = [-1 24];

      [~,cfg] = sunlab.iis.gaspard_iis_detect_mod([]);
      ui.tbl.det.Data = { ...
        'Min Mahalanobis distance',           cfg.mahal_lowerbound;
        'Max Mahalanobis distance',           cfg.mahal_upperbound;
        'Max Basline Mahalanobis',            cfg.mahal2_upperbound;
        'Min Spike separation (ms)',          cfg.separation__ms;
        };
      ui.tbl.det.Data(:,3) = ui.tbl.det.Data(:,2);
      
      % Plotting controls
      ui.lay.cfgplot2 = uix.Grid   ('Parent', ui.lay.cfgplot, 'Padding',  0, 'Spacing',  5);      
      ui.btn.detach   = uicontrol  ('Parent', ui.lay.cfgplot, 'Style', 'pushbutton', 'String', 'Copy to New Figure', 'Callback', @app.copyFigure);
      ui.lay.cfgplot.Heights = [-1 24];

      ui.txt.xrange   = uicontrol  ('Parent', ui.lay.cfgplot2, 'Style', 'text', 'String', 'X range:',      app.LABEL_STYLE{:});
      ui.txt.yrange   = uicontrol  ('Parent', ui.lay.cfgplot2, 'Style', 'text', 'String', 'EEG Y range:',  app.LABEL_STYLE{:});
      ui.txt.spkcount = uicontrol  ('Parent', ui.lay.cfgplot2, 'Style', 'text', 'String', 'Count spikes:', app.LABEL_STYLE{:});
      ui.txt.spkbin   = uicontrol  ('Parent', ui.lay.cfgplot2, 'Style', 'text', 'String', 'Bin size (s):', app.LABEL_STYLE{:});
      ui.txt.snips    = uicontrol  ('Parent', ui.lay.cfgplot2, 'Style', 'text', 'String', 'Max snippets:', app.LABEL_STYLE{:});
      ui.lay.xrange   = uix.HBox   ('Parent', ui.lay.cfgplot2, 'Padding',  0, 'Spacing',  3);      
      ui.lay.yrange   = uix.HBox   ('Parent', ui.lay.cfgplot2, 'Padding',  0, 'Spacing',  3);            
      ui.lst.spkcount = uicontrol  ('Parent', ui.lay.cfgplot2, 'Style',  'popupmenu', 'String', {'within x-range','total counts'}, 'Callback', @app.updateSpkCount);
      ui.lay.spkbin   = uix.HBox   ('Parent', ui.lay.cfgplot2, 'Padding',  0, 'Spacing',  3);            
      ui.lay.snips    = uix.HBox   ('Parent', ui.lay.cfgplot2, 'Padding',  0, 'Spacing',  3);            
      ui.lay.cfgplot2.Widths  = [80 -1];
      ui.lay.cfgplot2.Heights = [22 22 22 22 22];

      warning off
      ui.num.xrange1  = uicomponent('Parent', ui.lay.xrange, 'Style', 'JSpinner',   'Value',  0);
      ui.txt.xrange2  = uicontrol  ('Parent', ui.lay.xrange, 'Style', 'text',       'String', 'to', 'HorizontalAlignment', 'center');
      ui.num.xrange2  = uicomponent('Parent', ui.lay.xrange, 'Style', 'JSpinner',   'Value',  1000);
      ui.btn.fullx    = uicontrol  ('Parent', ui.lay.xrange, 'Style', 'pushbutton', 'String', 'all-x', 'Callback', @app.setFullX);
      ui.lay.xrange.Widths = [60 15 60 -1];
      
      ui.num.yrange1  = uicomponent('Parent', ui.lay.yrange, 'Style', 'JSpinner', 'Value', -2);
      ui.txt.yrange2  = uicontrol  ('Parent', ui.lay.yrange, 'Style', 'text', 'String', 'to', 'HorizontalAlignment', 'center');
      ui.num.yrange2  = uicomponent('Parent', ui.lay.yrange, 'Style', 'JSpinner', 'Value', 2);
      ui.btn.autoy    = uicontrol  ('Parent', ui.lay.yrange, 'Style', 'togglebutton', 'String', 'set', 'Callback', @app.setYRangeMode);
      ui.lay.yrange.Widths = [60 15 60 -1];

      ui.num.spkbin   = uicomponent('Parent', ui.lay.spkbin, 'Style', 'JSpinner', 'Value', 60);
      ui.lay.spkbin.Widths = [60];      
      
      ui.num.snips    = uicomponent('Parent', ui.lay.snips,  'Style', 'JSpinner', 'Value', 200);
      ui.lay.snips.Widths  = [60];      
      warning on

      app.formatJSpinner(ui.num.xrange1,    0, -Inf, Inf,   60,   '0', {@app.updateXrange});
      app.formatJSpinner(ui.num.xrange2, 1000, -Inf, Inf,   60,   '0', {@app.updateXrange});
      app.formatJSpinner(ui.num.yrange1,   -2, -Inf, Inf,  0.2, '0.0', {@app.updateYrange});
      app.formatJSpinner(ui.num.yrange2,    2, -Inf, Inf,  0.2, '0.0', {@app.updateYrange});
      app.formatJSpinner(ui.num.spkbin,    60,    1, Inf,    1,   '0', {@app.updateBinSize});
      app.formatJSpinner(ui.num.snips,    200,    0, Inf,  100,   '0', {@app.updateMaxSnips});
      
      app.ui = ui;      
    end

    function initUIPlots(app)

      ui = app.ui;

      % Channel labels
      chlabels = arrayfun(@(x) sprintf('Ch%d',x), 1:app.nchan, 'UniformOutput', false);      
      colwidth = {7, 20, 90};
      if istable(app.recdat)
        chnames  = app.recdat{:,chlabels};
        for cc = 1:numel(chlabels)
          if ~strcmp(chlabels{cc},chnames(cc)) && chnames(cc) ~= ""
            chlabels{cc} = [chlabels{cc},' - ', char(chnames(cc))];
          end
        end
        colwidth = {7, 50, 65};
      end

      % EEG plots     
      psnipdat = [];
      nsnipdat = [];
      for cc = 1:max(1,app.nchan)
        ui.ax.eeg(cc)  = app.initax(ui.lay.mainplots, 50, 0, app.AXES_STYLE{:}, 'Tag', sprintf('EEG%d',cc));
        hold(ui.ax.eeg(cc),'on')
        randdat = rand(1,101);
        psniptt = [1:11] + randi(round(numel(randdat)-11));
        nsniptt = [1:11] + randi(round(numel(randdat)-11));
        psnipdat(cc,:) = randdat(psniptt);
        nsnipdat(cc,:) = randdat(nsniptt);
        ui.plot.eeg(cc)       = plotBig(0:numel(randdat)-1, randdat,'Color',[0.5 0.5 0.5],'axes',ui.ax.eeg(cc),'obj',true);
        ui.plot.eeg_pspks(cc) = plot(ui.ax.eeg(cc), psniptt-1, psnipdat(cc,:), 'b');
        ui.plot.eeg_nspks(cc) = plot(ui.ax.eeg(cc), nsniptt-1, nsnipdat(cc,:), 'r');
        hold(ui.ax.eeg(cc),'off')
        ylabel(ui.ax.eeg(cc),chlabels{cc})        
      end
      
      % Spike Count plots
      ui.ax.spkcount(1)  = app.initax(ui.lay.mainplots, 50, 0,  app.AXES_STYLE{:}, 'Tag', 'PCounts');
      ui.ax.spkcount(2)  = app.initax(ui.lay.mainplots, 50, 30, app.AXES_STYLE{:}, 'Tag', 'NCounts');
      
      hold(ui.ax.spkcount(1),'on')
      hold(ui.ax.spkcount(2),'on')
      randdat = randi(100,[app.nchan 21]);
      ui.plot.spkcount(1,:) = plot(ui.ax.spkcount(1), 5*(0:size(randdat,2)-1), randdat);
      randdat = randi(100,[app.nchan 21]);
      ui.plot.spkcount(2,:) = plot(ui.ax.spkcount(2), 5*(0:size(randdat,2)-1), randdat);
      ylabel(ui.ax.spkcount(1),'Positive IIS (spks/min)')
      ylabel(ui.ax.spkcount(2),'Negative IIS (spks/min)')
      xlabel(ui.ax.spkcount(2),'Time (s)')   
      hold(ui.ax.spkcount(1),'off')
      hold(ui.ax.spkcount(2),'off')

      % Snippet plots
      for cc = 1:max(1,app.nchan)
        ui.ax.psnip(cc)  = app.initax(ui.lay.mainplots, 0, 0, app.AXES_STYLE{:}, 'Tag', sprintf('PSnip%d',cc));
        ui.plot.pspks{cc} = plot(ui.ax.psnip(cc), 0:size(psnipdat,2)-1, psnipdat(cc,:));
        colororder(ui.ax.psnip(cc),winter(256));
        axis(ui.ax.psnip(cc),'off')
        xlim(ui.ax.psnip(cc), [-2 size(psnipdat,2)+1])
      end
      ui.lay.plegend = uix.VBox ('Parent', ui.lay.mainplots, 'Spacing', 0, 'Padding', 10);
      ui.tbl.plegend = uitable  ('Parent', ui.lay.plegend, 'RowName', [], 'FontSize', 7, ...
        'ColumnWidth',           colwidth, ...
        'ColumnName',            {}, ...
        'ColumnEditable',        false);
      ui.ax.blank1   = uix.Empty('Parent',ui.lay.mainplots);

      for cc = 1:max(1,app.nchan)
        ui.ax.nsnip(cc)  = app.initax(ui.lay.mainplots, 0, 0, app.AXES_STYLE{:}, 'Tag', sprintf('NSnip%d',cc));
        ui.plot.nspks{cc} = plot(ui.ax.nsnip(cc), 0:size(nsnipdat,2)-1, nsnipdat(cc,:));
        colororder(ui.ax.nsnip(cc),autumn(256));
        axis(ui.ax.nsnip(cc),'off')
        xlim(ui.ax.nsnip(cc), [-2 size(nsnipdat,2)+1])
      end
      ui.ax.blank2   = uix.Empty('Parent', ui.lay.mainplots);
      ui.lay.nlegend = uix.VBox ('Parent', ui.lay.mainplots, 'Spacing', 0, 'Padding', 10);
      ui.tbl.nlegend = uitable  ('Parent', ui.lay.nlegend, 'RowName', [], 'FontSize', 7, ...
        'ColumnWidth',           colwidth, ...
        'ColumnName',            {}, ...
        'ColumnEditable',        false);
      ui.ax.blank3   = uix.Empty('Parent', ui.lay.nlegend);
      ui.lay.nlegend.Heights = [-1 30];

      % Legend tables
      cmap   = round(255*lines(app.nchan));
      tbldat = {};
      tbldat(:,1) = arrayfun(@(x) sprintf('<html><body bgcolor=%02x%02x%02x><pre color=FFFFFF>  </pre></body></html>',cmap(x,1),cmap(x,2),cmap(x,3)), 1:app.nchan, 'UniformOutput', false);
      tbldat(:,2) = chlabels(:);
      tbldat(:,3) = arrayfun(@(x) sprintf('(%.1f spks/min)',10*x), rand(1,app.nchan), 'UniformOutput', false);
      ui.tbl.plegend.Data = tbldat;
      tbldat(:,3) = arrayfun(@(x) sprintf('(%.1f spks/min)',10*x), rand(1,app.nchan), 'UniformOutput', false);
      ui.tbl.nlegend.Data = tbldat;
      
      ui.lay.mainplots.Widths  = [-1 150 150];
      ui.lay.mainplots.Heights = [-1*ones(1,max(1,app.nchan)) 150 180];

      app.ui = ui;      
      app.xlink = linkprop([app.ui.ax.eeg, app.ui.ax.spkcount], 'XLim');

    end

    function ProcTableChanged(app,src,evt)
      app.ui.btn.proc.BackgroundColor = app.DIRTY_COLOR;
    end

    function DetTableChanged(app,src,evt)
      app.ui.btn.det.BackgroundColor = app.DIRTY_COLOR;
    end
    
    function runPreprocessing(app,src,evt)
      
      wb = waitbar(0, 'Processing ...', 'Name', 'Spikulator', 'WindowStyle', 'modal');
      
      % pre process
      params = cell2mat(app.ui.tbl.proc.Data(:,3));
      cfg = struct();
      cfg.working_fs__hz      = params(1);
      cfg.butter_order        = params(2);
      cfg.bandpass__hz        = params(3:4);
      cfg.adaptive_sdwin__ms  = params(5);
      cfg.adaptive_sd_weight  = params(6);
      cfg.dt_smoothwin__ms    = params(7);
      cfg.up_offset__ms       = params(8);
      cfg.down_offset__ms     = params(9);
      cfg.teager_win__ms      = params(10);
      cfg.base_pre__ms        = params(11);
      cfg.base_post__ms       = params(12);
      
      waitbar(1/10, wb);      
      [app.procdat, app.interdat, app.procdat.cfg_proc] = ...
          sunlab.iis.gaspard_iis_preproc_mod(app.tdtdat.streams.EEG, cfg);
      app.procdat.time_ranges = app.tdtdat.time_ranges;
      app.procdat.info        = app.tdtdat.info;
      waitbar(4/10, wb);
      app.plotEEG();
      
      app.ui.tbl.proc.Data(:,2) = app.ui.tbl.proc.Data(:,3);
      app.ui.btn.proc.BackgroundColor = app.CLEAN_COLOR;
      app.ui.tbl.det.Enable = 'on';
      app.ui.btn.det.Enable = 'on';

      % Call detect
      waitbar(5/10,wb,'IIS Detection ...');
      app.runDetection(wb);

      waitbar(1,wb)
      close(wb);

    end

    function runDetection(app,src,evt)
      
      % waitbar input
      close_waitbar = true;
      if isa(src,'matlab.ui.Figure')
        wb = src;    
        close_waitbar = false;
      else
        wb = waitbar(0, 'IIS Detection ...', 'Name', 'Spikulator', 'WindowStyle', 'modal');
      end        

      % Detect
      params = cell2mat(app.ui.tbl.det.Data(:,3));
      cfg = struct();      
      cfg.mahal_lowerbound    = params(1);
      cfg.mahal_upperbound    = params(2);
      cfg.mahal2_upperbound   = params(3);
      cfg.separation__ms      = params(4);
      [app.procdat, app.procdat.cfg_detect] = sunlab.iis.gaspard_iis_detect_mod(app.procdat, cfg);

      waitbar(5/10, wb);
      app.ui.tbl.det.Data(:,2) = app.ui.tbl.det.Data(:,3);
      app.ui.btn.det.BackgroundColor = app.CLEAN_COLOR;
      
      % Call replot
      waitbar(6/10, wb, 'Plotting ...');
      app.plotIIS();

      waitbar(1, wb);
      if close_waitbar
        close(wb);
      end

    end

    function plotEEG(app,src,evt)
      if isempty(app.tdtdat), return; end

      % Plot processed data if available, otherwise original
      if isempty(app.procdat)
        eegdat = 1e3*app.tdtdat.streams.EEG.data;
        eegtt  = (0:size(eegdat,2)-1) / app.tdtdat.streams.EEG.fs + app.tdtdat.time_ranges(1);
      else
        eegdat = app.procdat.fdata;
        eegtt  = (0:size(eegdat,2)-1) / app.procdat.ffs + app.procdat.time_ranges(1);
      end

      % Dealing with plotBig objects      
      for cc = 1:app.nchan
        delete(app.ui.plot.eeg(cc).h_and_l.h_line{1});
        delete(app.ui.plot.eeg(cc));
        hold(app.ui.ax.eeg(cc),'on');
        app.ui.plot.eeg(cc) = plotBig(eegtt, eegdat(cc,:), 'Color',[0.5 0.5 0.5], 'axes', app.ui.ax.eeg(cc), 'obj', true);
        uistack(app.ui.plot.eeg(cc).h_and_l.h_line{1}, 'bottom') 

        % clear spikes
        app.ui.plot.eeg_pspks(cc).YData(:) = nan;                 
        app.ui.plot.eeg_nspks(cc).YData(:) = nan;                 
        delete(app.ui.plot.pspks{cc});
        delete(app.ui.plot.nspks{cc});
      end

      app.xlink = linkprop(app.ui.ax.eeg,'XLim');
      if isempty(app.procdat)
        app.setFullX();
        app.ui.btn.autoy.Value = 0;
      else
        app.updateXrange();
      end

      % clear spike counts
      for ii = 1:numel(app.ui.plot.spkcount)
        app.ui.plot.spkcount(ii).YData(:) = nan;
      end
      app.ui.tbl.plegend.Data(:,3) = {''};
      app.ui.tbl.nlegend.Data(:,3) = {''};
      
    end
    
    function plotIIS(app,src,evt)
      app.plotSnips();
      app.plotSpikeCounts();      
      app.updateSpkLegend();
    end

    function plotSnips(app,src,evt)

      if isempty(app.procdat) || ~isfield(app.procdat,'idx_spikes'), return; end

      SNIP_WIN__ms = [-50 100];
      max_snips    = app.ui.num.snips.Value;

      eegftt     = (0:size(app.procdat.fdata,2)-1) / app.procdat.ffs + app.procdat.time_ranges(1);
      if app.ui.lst.spkcount.Value == 1
        % within x-range
        time_range__sec = [app.ui.num.xrange1.Value app.ui.num.xrange2.Value];
      else
        % total spike counts
        time_range__sec = eegftt([1 end]);      
      end      

      time_range = round((time_range__sec - app.procdat.time_ranges(1)) * app.procdat.ffs) + 1;
      snipwin    = ceil(SNIP_WIN__ms  /1000 * app.procdat.ffs);
      sniptt     = 1000 * (snipwin(1):snipwin(2)) / app.procdat.ffs;

      for cc = 1:app.nchan

        % Positive spike snippet  
        ppklocs = app.procdat.idx_spikes{cc}(app.procdat.sign_spikes{cc} > 0);
        ppklocs(ppklocs < time_range(1)) = [];
        ppklocs(ppklocs > time_range(2)) = [];
      
        psnipidx = (snipwin(1):snipwin(2))' + ppklocs;
        psniptt  = eegftt(psnipidx);
        psniptt  = reshape(psniptt,size(psnipidx));
        psniptt(end+1,:) = psniptt(end,:);
      
        psnipdat = app.procdat.fdata(cc,psnipidx);
        psnipdat = reshape(app.procdat.fdata(cc,psnipidx),size(psnipidx));
        psnipdat(end+1,:) = nan;
        app.ui.plot.eeg_pspks(cc).XData = psniptt(:)';
        app.ui.plot.eeg_pspks(cc).YData = psnipdat(:)';
        
        delete(app.ui.plot.pspks{cc});
        if ~isempty(psnipdat)
          nstep = ceil(size(psnipdat,2) / max_snips);      
          app.ui.plot.pspks{cc} = plot(app.ui.ax.psnip(cc), sniptt, psnipdat(1:end-1,1:nstep:end));
        end
        xlim(app.ui.ax.psnip(cc),SNIP_WIN__ms + diff(SNIP_WIN__ms)*0.1*[-1 1])
        colororder(app.ui.ax.psnip(cc),winter(256))
        axis(app.ui.ax.psnip(cc),'off')
      
        % negative peaks
        npklocs = app.procdat.idx_spikes{cc}(app.procdat.sign_spikes{cc} < 0);
        npklocs(npklocs < time_range(1)) = [];
        npklocs(npklocs > time_range(2)) = [];

        nsnipidx = (snipwin(1):snipwin(2))' + npklocs;
        nsniptt  = eegftt(nsnipidx);
        nsniptt  = reshape(nsniptt,size(nsnipidx));
        nsniptt(end+1,:) = nsniptt(end,:);
      
        nsnipdat = app.procdat.fdata(cc,nsnipidx);
        nsnipdat = reshape(app.procdat.fdata(cc,nsnipidx),size(nsnipidx));
        nsnipdat(end+1,:) = nan;
        app.ui.plot.eeg_nspks(cc).XData = nsniptt(:)';
        app.ui.plot.eeg_nspks(cc).YData = nsnipdat(:)';

        delete(app.ui.plot.nspks{cc});
        if ~isempty(nsnipdat)
          nstep = ceil(size(nsnipdat,2) / max_snips);
          app.ui.plot.nspks{cc} = plot(app.ui.ax.nsnip(cc), sniptt, nsnipdat(1:end-1,1:nstep:end));
        end
        xlim(app.ui.ax.nsnip(cc),SNIP_WIN__ms + diff(SNIP_WIN__ms)*0.1*[-1 1])
        colororder(app.ui.ax.nsnip(cc),autumn(256))
        axis(app.ui.ax.nsnip(cc),'off')
        
      end

      app.setYRangeMode();

    end

    function plotSpikeCounts(app,src,evt)

      if isempty(app.procdat) || ~isfield(app.procdat,'idx_spikes'), return; end

      binsize__sec  = app.ui.num.spkbin.Value;
      eegftt        = (0:size(app.procdat.fdata,2)-1) / app.procdat.ffs + app.procdat.time_ranges(1);
      iis_bins      = eegftt(1):binsize__sec:eegftt(end);      
      app.spkbin_tt = iis_bins(1:end-1) + binsize__sec/2;

      app.spkbins = [];
      for cc = 1:app.nchan

        % Positive spike snippet  
        ppklocs = app.procdat.idx_spikes{cc}(app.procdat.sign_spikes{cc} > 0);
        ppkT    = eegftt(ppklocs);
        spkcount = histcounts(ppkT,iis_bins);
        app.spkbins(cc,:,1) = spkcount / binsize__sec * 60;  % in spks/min
        app.ui.plot.spkcount(1,cc).XData = app.spkbin_tt;
        app.ui.plot.spkcount(1,cc).YData = app.spkbins(cc,:,1);
        
        % negative peaks
        npklocs  = app.procdat.idx_spikes{cc}(app.procdat.sign_spikes{cc} < 0);
        npkT     = eegftt(npklocs);
        spkcount = histcounts(npkT,iis_bins);
        app.spkbins(cc,:,2) = spkcount / binsize__sec * 60;  % in spks/min
        app.ui.plot.spkcount(2,cc).XData = app.spkbin_tt;
        app.ui.plot.spkcount(2,cc).YData = app.spkbins(cc,:,2);

      end

      linkprop(app.ui.ax.spkcount, 'YLim');
      ylim(app.ui.ax.spkcount(1),[0 max(app.spkbins(:))]);

      app.xlink = linkprop([app.ui.ax.eeg, app.ui.ax.spkcount], 'XLim');

      app.ui.btn.excel.Enable = 'on';
            
    end

    function updateSpkLegend(app,src,evt)

      if isempty(app.procdat) || ~isfield(app.procdat,'idx_spikes'), return; end

      eegftt = (0:size(app.procdat.fdata,2)-1) / app.procdat.ffs + app.procdat.time_ranges(1);
      if app.ui.lst.spkcount.Value == 1
        time_range__sec = [app.ui.num.xrange1.Value app.ui.num.xrange2.Value];
      else
        time_range__sec = eegftt([1 end]);
      end

      spkrate = [];
      for cc = 1:app.nchan

        % Positive spike snippet  
        ppklocs = app.procdat.idx_spikes{cc}(app.procdat.sign_spikes{cc} > 0);
        ppkT    = eegftt(ppklocs);
        spkrate(cc,1) = 60 * sum(ppkT >= time_range__sec(1) & ppkT <= time_range__sec(2)) / diff(time_range__sec);
        
        % negative peaks
        npklocs  = app.procdat.idx_spikes{cc}(app.procdat.sign_spikes{cc} < 0);
        npkT     = eegftt(npklocs);
        spkrate(cc,2) = 60 * sum(npkT >= time_range__sec(1) & npkT <= time_range__sec(2)) / diff(time_range__sec);

      end

      tbldat = arrayfun(@(x) sprintf('(%.1f spks/min)',x), spkrate(:,1), 'UniformOutput', false);
      app.ui.tbl.plegend.Data(:,3) = tbldat;
      tbldat = arrayfun(@(x) sprintf('(%.1f spks/min)',x), spkrate(:,2), 'UniformOutput', false);
      app.ui.tbl.nlegend.Data(:,3) = tbldat;

    end

    function updateXrange(app,src,evt)
      x1 = app.ui.num.xrange1.Value;
      x2 = app.ui.num.xrange2.Value;
      xlim(app.ui.ax.eeg(1),sort([x1 x2])+[0 1e-5]);

      % FIXME: forcerender
      for cc = 1:app.nchan
        app.ui.plot.eeg(cc).force_rerender = 1;
        app.ui.plot.eeg(cc).renderData();
      end

      if app.ui.lst.spkcount.Value == 1
        app.plotSnips();
        app.updateSpkLegend();
      end
    end

    function setFullX(app,src,evt)
      xx = app.ui.plot.eeg(1).data.x{1};
      xl = [xx.start_time, xx.end_time];
      xl(1) = floor(xl(1));
      xl(2) = ceil(xl(2));
      xlim(app.ui.ax.eeg(1),xl);
      app.ui.num.xrange1.Value = xl(1);
      app.ui.num.xrange2.Value = xl(2);
    end

    function updateYrange(app,src,evt)
      if app.ui.btn.autoy.Value
        y1 = app.ui.num.yrange1.Value;
        y2 = app.ui.num.yrange2.Value;
        ylim(app.ui.ax.eeg(1),sort([y1 y2])+[0 1e-5]);
      end
    end

    function setYRangeMode(app,src,evt)
      if app.ui.btn.autoy.Value
        app.ylink = linkprop([app.ui.ax.eeg, app.ui.ax.psnip, app.ui.ax.nsnip],'YLim');
        app.updateYrange();
      else
        delete(app.ylink)
        set([app.ui.ax.eeg, app.ui.ax.psnip, app.ui.ax.nsnip],'YLimMode','auto')
        app.ylink = [];
      end
    end

    function updateSpkCount(app,src,evt)
      app.updateSpkLegend();
      if exist('src','var')
        app.plotSnips();
      end
    end

    function updateBinSize(app,src,evt)
      app.plotSpikeCounts();
    end

    function updateMaxSnips(app,src,evt)
      app.plotSnips();
    end

    function copyFigure(app,src,evt)
      cp = copy(app);
    end

    function export2Excel(app,src,evt)
      % Export:
      %   - Binned spike counts for all channels
      %   - Detection parameters

      % File selector
      [filename, pathname] = uiputfile({'*.xls; *.xlsx'}, 'Export to Excel');
      if filename(1) == 0, return; end
      exfile = fullfile(pathname, filename);      
      
      % Spike Counts
      pspkvar  = arrayfun(@(x) sprintf('PSpikesCh%d__spkspmin',x), 1:app.nchan, 'UniformOutput', false);
      nspkvar  = arrayfun(@(x) sprintf('NSpikesCh%d__spkspmin',x), 1:app.nchan, 'UniformOutput', false);
      pspks    = num2cell(app.spkbins(:,:,1)',1);
      nspks    = num2cell(app.spkbins(:,:,2)',1);
      spktable = table(app.spkbin_tt(:), pspks{:}, nspks{:}, 'VariableName',['Time__sec', pspkvar, nspkvar]);

      % Parameters
      params = cell2mat(app.ui.tbl.proc.Data(:,2));
      cfg = struct();
      cfg.working_fs__hz      = params(1);
      cfg.butter_order        = params(2);
      cfg.bandpass_lo__hz     = params(3);
      cfg.bandpass_hi__hz     = params(4);
      cfg.adaptive_sdwin__ms  = params(5);
      cfg.adaptive_sd_weight  = params(6);
      cfg.dt_smoothwin__ms    = params(7);
      cfg.up_offset__ms       = params(8);
      cfg.down_offset__ms     = params(9);
      cfg.teager_win__ms      = params(10);
      cfg.base_pre__ms        = params(11);
      cfg.base_post__ms       = params(12);
      
      params = cell2mat(app.ui.tbl.det.Data(:,2));
      cfg.mahal_lowerbound    = params(1);
      cfg.mahal_upperbound    = params(2);
      cfg.mahal2_upperbound   = params(3);
      cfg.separation__ms      = params(4);

      cfg.binsize__sec        = app.ui.num.spkbin.Value;
      
      cfgtable = table(fieldnames(cfg), struct2cell(cfg), 'VariableNames', {'Parameter','Value'});
      
      % Write to file
      writetable(spktable, exfile,'Sheet','Spike Counts');
      writetable(cfgtable, exfile,'Sheet','Settings');

      msgbox(sprintf('Data saved to "%s".', exfile), 'Export to Excel', 'modal');

    end

  end

  methods (Access=protected)

    function ax = initax(app, parent, leftpad, botpad, varargin)
      if botpad >= 0
        axpad = uix.Grid ('Parent', parent, 'Padding',  0, 'Spacing', 0);
                uix.Empty('Parent', axpad,  'Visible', 'off'); 
                uix.Empty('Parent', axpad,  'Visible', 'off'); 
        ax    = axes     ('Parent', axpad,  app.AXES_STYLE{:}, varargin{:});
        axpad.Widths  = [leftpad -1];
        axpad.Heights = [-1 botpad];      
      elseif botpad < 0
        toppad = abs(botpad);
        axpad = uix.Grid ('Parent', parent, 'Padding',  0, 'Spacing', 0);
                uix.Empty('Parent', axpad,  'Visible', 'off'); 
                uix.Empty('Parent', axpad,  'Visible', 'off'); 
                uix.Empty('Parent', axpad,  'Visible', 'off'); 
        ax    = axes     ('Parent', axpad,  app.AXES_STYLE{:}, varargin{:});
        axpad.Widths  = [leftpad -1];
        axpad.Heights = [toppad -1];      
      end
    end

    function formatJSpinner(app, js, val, minval, maxval, step, dispformat, callback)
      js.Model  = javax.swing.SpinnerNumberModel(val, minval, maxval, step);
      js.Editor = javaObject('javax.swing.JSpinner$NumberEditor', js.JavaComponent, dispformat);
      js.StateChangedCallback = callback;
    end
    
    function cp = copyElement(app)

      % Shallow copy
      cp = copyElement@matlab.mixin.Copyable(app);

      % Copy UI
      cp.initUI();
      cp.ui.tbl.proc.Data      = app.ui.tbl.proc.Data;
      cp.ui.tbl.det.Data       = app.ui.tbl.det.Data;
      cp.ui.num.xrange1.Value  = app.ui.num.xrange1.Value;
      cp.ui.num.xrange2.Value  = app.ui.num.xrange2.Value;
      cp.ui.num.yrange1.Value  = app.ui.num.yrange1.Value;
      cp.ui.num.yrange2.Value  = app.ui.num.yrange2.Value;
      cp.ui.num.spkbin.Value   = app.ui.num.spkbin.Value;
      cp.ui.num.snips.Value    = app.ui.num.snips.Value;      
      cp.ui.btn.autoy.Value    = app.ui.btn.autoy.Value;
      cp.ui.lst.spkcount.Value = app.ui.lst.spkcount.Value;

      if isempty(app.tdtdat), return; end
      cp.fillUIExpInfo();
      cp.plotEEG();

      if isfield(app.procdat,'idx_spikes')
        cp.plotIIS();
      end
      
    end

  end


end