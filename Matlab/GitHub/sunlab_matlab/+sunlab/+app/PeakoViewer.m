classdef PeakoViewer < handle
%% App for viewing Peakograms
% Requires Stacked Pulso saved file
%     PeakogramViewer()
%     PeakogramViewer(file)

% Analysis ideas:
%  - Stim periodity with each segment: F1/F0
%  - Occur every stim?
%  - Average millisecond for each positive/negative peak band
%  - Up or down trend for each positive/negative peak band
%  - Fit polymoial to each positive/negative peak band
%  - Implement auto-regressor thinning
%  - Examine Powersteps
%  - Examine Dread Probes

  properties (Constant)
    VERSION     = "PeakoViewer, v1.1.0, 2024.6.6"
    FIGSIZE     = [900 700];
    LABEL_STYLE = {'FontSize', 9, 'FontWeight', 'bold', 'HorizontalAlignment', 'right'};
    AXES_STYLE  = {'ActivePositionProperty', 'position', 'FontSize', 10}; 
  end

  properties % (SetAccess=protected)
    ui
    pdat
    chtable
    evttable
  end
  
  methods

    %%
    %   PeakoViewer()
    %   PeakoViewer(file)

    function app = PeakoViewer(file)

      % Open file selector
      if ~exist('file','var')
        file = app.uigetfile();
      end

      % Legends table
      cmap = tab20(20);
      app.chtable          = table();
      app.chtable.ChName   = arrayfun(@(x) ['Ch',num2str(x)], (1:20)', 'UniformOutput', false);
      app.chtable.PColor   = cmap.^1.6;
      app.chtable.NColor   = cmap.^0.6;
      app.chtable.Valid(:) = true;

      app.evttable           = table();
      app.evttable.EventName = arrayfun(@(x) ['Event',num2str(x)], (1:5)', 'UniformOutput', false);
      app.evttable.X         = (0:100:400)';
      app.evttable.Show(:)   = true;
      
      % Initialize UI
      app.initUI();

      % Load data
      if ~isempty(file)
        app.loadData(file);
      end
      
    end


    function initUI(app)

      % Create figure and main panels

      ui = struct();
      ui.fig = figure('Name',app.VERSION, ...
        'NumberTitle','off','MenuBar','none','Toolbar','none');
        % 'WindowKeyPressFcn', @app.processHotKey, 'CloseRequestFcn', @app.closeFig);
      ui.fig.Position(2)   = 50; %ui.fig.Position(2) + ui.fig.Position(4) - app.FIGSIZE(2);
      ui.fig.Position(3:4) = app.FIGSIZE;
        
      ui.lay.main      = uix.HBoxFlex('Parent', ui.fig,      'Padding', 15, 'Spacing', 10);
      ui.lay.mainsets  = uix.VBox    ('Parent', ui.lay.main, 'Padding',  0, 'Spacing', 10);
      ui.lay.mainright = uix.VBox    ('Parent', ui.lay.main, 'Padding',  0, 'Spacing', 10);
      ui.lay.mainfile  = uix.VBox    ('Parent', ui.lay.mainright, 'Padding', 0, 'Spacing', 5);
      ui.lay.mainplot  = uix.Grid    ('Parent', ui.lay.mainright, 'Padding', 5, 'Spacing', 0);
      ui.lay.plotbtn = uix.HBox('Parent', ui.lay.mainright);
      ui.lay.main.Widths = [300 -1];
      
      % File 
      ui.lay.file  = uix.HBox ('Parent',ui.lay.mainfile, 'Padding', 0, 'Spacing', 5);
                     uix.Empty('Parent',ui.lay.file);
      ui.lbl.file  = uicontrol('Parent',ui.lay.file, 'Style','text',      'String','Source File:', 'FontWeight','bold', 'HorizontalAlignment','left');
      ui.txt.file  = uicontrol('Parent',ui.lay.file, 'Style','edit',      'String','', 'Enable', 'inactive');
      ui.btn.file  = uicontrol('Parent',ui.lay.file, 'Style','pushbutton','String','...', 'Callback', @(~,~) app.uigetfile(true));
      ui.btn.save  = uicontrol('Parent',ui.lay.file, 'Style','pushbutton','CData', app.loadicon('file_save.png'), ...
        'Tooltip', 'Save peaks to Excel', 'Callback', @(~,~) app.savePeaks);      
                     uix.Empty('Parent',ui.lay.file);
      ui.lay.file.Widths  = [10 70 -1 25 25 0];
      ui.lay.mainright.Heights = [22 -1 25];

      % Analytical buttons
                       uix.Empty('Parent', ui.lay.plotbtn,  'Visible', 'off'); 
      ui.btn.avgsnip = uicontrol('Parent', ui.lay.plotbtn, 'Style', 'pushbutton', 'String', 'Plot Average EEG Snippet', 'Callback', @app.plotAverageEEG);
                       uix.Empty('Parent', ui.lay.plotbtn,  'Visible', 'off'); 
      ui.lay.plotbtn.Widths  = [-1 200 -1];
      
      app.ui = ui;
      app.initUIPlot();
      app.initUISettings();

    end

    function initUIPlot(app)

      ui = app.ui;

      % Peakogram plot
              uix.Empty('Parent', ui.lay.mainplot,  'Visible', 'off'); 
              uix.Empty('Parent', ui.lay.mainplot,  'Visible', 'off'); 
      ui.ax.pks = axes ('Parent', ui.lay.mainplot,  app.AXES_STYLE{:});
              uix.Empty('Parent', ui.lay.mainplot,  'Visible', 'off'); 
      ui.ax.xmark = [];
      ui.lay.mainplot.Widths  = [60 -1];
      ui.lay.mainplot.Heights = [-1 40];      
    
      axtoolbar(ui.ax.pks,'default');
      enableDefaultInteractivity(ui.ax.pks);

      % Plot handles
      app.ui.pks = {};

      app.ui = ui;

      % Channel selector
        
    end

    function initUISettings(app)
      
      warning off
      ui = app.ui;

      % main buttons
      ui.lay.settingtabs = uitabgroup('Parent',ui.lay.mainsets);
      ui.tab.setdetect   = uitab(ui.lay.settingtabs,'Title','Peak Detection');
      ui.tab.setplot     = uitab(ui.lay.settingtabs,'Title','Plot Settings');
      ui.lay.setdetect   = uix.VBox  ('Parent', ui.tab.setdetect, 'Padding', 10, 'Spacing', 10);
      ui.lay.setplot     = uix.VBox  ('Parent', ui.tab.setplot,   'Padding', 10, 'Spacing', 10);
      
      % Detection tab
      ui.pan.filt  = uix.Panel('Parent', ui.lay.setdetect, 'Title','Data Smoothing');
      ui.pan.pks   = uix.Panel('Parent', ui.lay.setdetect, 'Title','Peak Detection');
      ui.lay.butt  = uix.HBox ('Parent', ui.lay.setdetect, 'Padding', 0, 'Spacing', 10);
      ui.btn.plot  = uicontrol('Parent', ui.lay.butt, 'Style','pushbutton', 'String', 'Update Plot', ...
        'FontSize', 10, 'FontWeight', 'bold', 'BackgroundColor', [0.5 1 0.5], ...
        'Callback', @(~,~) app.plotPeaks);      
      ui.btn.reset = uicontrol('Parent', ui.lay.butt, 'Style','pushbutton', 'CData', app.loadicon('Reset_16.png'), ...
        'Callback', @(~,~) app.resetSettings, 'Tooltip', 'Reset Changed settings');
      ui.lay.butt.Widths = [-1 50];
      ui.lay.setdetect.Heights = [140 112 50];

      % Plot settings tabe
      ui.pan.view     = uix.Panel('Parent', ui.lay.setplot, 'Title','Plot');
      ui.lay.channels = uix.VBox ('Parent', ui.lay.setplot, 'Padding', 0, 'Spacing', 2);
      ui.lay.events   = uix.VBox ('Parent', ui.lay.setplot, 'Padding', 0, 'Spacing', 2);
      ui.lay.setplot.Heights = [195 -2 -1];
      
      % Filter settings
      % - y-axis method
      % - y-axis window
      % - x-axis method
      % - x-aixs window     
      ui.lay.filt  = uix.Grid   ('Parent',ui.pan.filt, 'Padding', 10, 'Spacing', 5);
      ui.lbl.ymeth = uicontrol  ('Parent',ui.lay.filt, 'Style','text', 'String', 'Y method:',     'HorizontalAlignment','right');
      ui.lbl.ywin  = uicontrol  ('Parent',ui.lay.filt, 'Style','text', 'String', 'Y window (ms):','HorizontalAlignment','right');
      ui.lbl.xmeth = uicontrol  ('Parent',ui.lay.filt, 'Style','text', 'String', 'X method:',     'HorizontalAlignment','right');
      ui.lbl.xwin  = uicontrol  ('Parent',ui.lay.filt, 'Style','text', 'String', 'X window:',     'HorizontalAlignment','right');
      ui.lst.ymeth = uicontrol  ('Parent',ui.lay.filt, 'Style','popupmenu', 'String', {'none','movmean','movmedian','gaussian','lowess','loess','rlowess','rloess','sgolay'}, 'Value', 9, 'Callback', @app.markDirty);
      ui.num.ywin  = uicomponent('Parent',ui.lay.filt, 'Style','JSpinner');
      ui.lst.xmeth = uicontrol  ('Parent',ui.lay.filt, 'Style','popupmenu', 'String', {'none','movmean','movmedian','gaussian','lowess','loess','rlowess','rloess','sgolay'}, 'Value', 1, 'Callback', @app.markDirty);
      ui.num.xwin  = uicomponent('Parent',ui.lay.filt, 'Style','JSpinner');
      ui.txt.ymeth = uicontrol  ('Parent',ui.lay.filt, 'Style','edit', 'String', '', 'Enable', 'inactive', 'BackgroundColor',[0.9 0.9 0.9]);
      ui.txt.ywin  = uicontrol  ('Parent',ui.lay.filt, 'Style','edit', 'String', '', 'Enable', 'inactive', 'BackgroundColor',[0.9 0.9 0.9]);
      ui.txt.xmeth = uicontrol  ('Parent',ui.lay.filt, 'Style','edit', 'String', '', 'Enable', 'inactive', 'BackgroundColor',[0.9 0.9 0.9]);
      ui.txt.xwin  = uicontrol  ('Parent',ui.lay.filt, 'Style','edit', 'String', '', 'Enable', 'inactive', 'BackgroundColor',[0.9 0.9 0.9]);
      ui.lay.filt.Heights = [22 22 22 22];
      ui.lay.filt.Widths  = [105 -1 70];
            
      % Peak detection settings
      % - MinPeakHeight
      % - MinPeakProminence
      % - MinPeakDistance (separation)
      ui.lay.pks   = uix.Grid   ('Parent',ui.pan.pks, 'Padding', 10, 'Spacing', 5);
      ui.lbl.psize = uicontrol  ('Parent',ui.lay.pks, 'Style','text', 'String', 'Min size (sd):',      'HorizontalAlignment','right');
      ui.lbl.pprom = uicontrol  ('Parent',ui.lay.pks, 'Style','text', 'String', 'Min prominence (sd):', 'HorizontalAlignment','right');
      ui.lbl.psep  = uicontrol  ('Parent',ui.lay.pks, 'Style','text', 'String', 'Min separation (ms):','HorizontalAlignment','right');
      ui.num.psize = uicomponent('Parent',ui.lay.pks, 'Style','JSpinner');
      ui.num.pprom = uicomponent('Parent',ui.lay.pks, 'Style','JSpinner');
      ui.num.psep  = uicomponent('Parent',ui.lay.pks, 'Style','JSpinner');
      ui.txt.psize = uicontrol  ('Parent',ui.lay.pks, 'Style','edit', 'String', '', 'Enable', 'inactive', 'BackgroundColor',[0.9 0.9 0.9]);
      ui.txt.pprom = uicontrol  ('Parent',ui.lay.pks, 'Style','edit', 'String', '', 'Enable', 'inactive', 'BackgroundColor',[0.9 0.9 0.9]);
      ui.txt.psep  = uicontrol  ('Parent',ui.lay.pks, 'Style','edit', 'String', '', 'Enable', 'inactive', 'BackgroundColor',[0.9 0.9 0.9]);
      ui.lay.pks.Heights = [22 22 22];
      ui.lay.pks.Widths  = [105 -1 70];
      
      % Display settings
      ui.lay.view  = uix.Grid   ('Parent',ui.pan.view, 'Padding', 10, 'Spacing', 5);
      ui.lbl.maxsz = uicontrol  ('Parent',ui.lay.view, 'Style','text', 'String', 'Marker base size:', 'HorizontalAlignment','right');
      ui.lbl.minsz = uicontrol  ('Parent',ui.lay.view, 'Style','text', 'String', 'Min size to show:', 'HorizontalAlignment','right');
      ui.lbl.xmin  = uicontrol  ('Parent',ui.lay.view, 'Style','text', 'String', 'X min:', 'HorizontalAlignment','right');
      ui.lbl.xmax  = uicontrol  ('Parent',ui.lay.view, 'Style','text', 'String', 'X max:', 'HorizontalAlignment','right');
      ui.lbl.ymin  = uicontrol  ('Parent',ui.lay.view, 'Style','text', 'String', 'Y min (ms):', 'HorizontalAlignment','right');
      ui.lbl.ymax  = uicontrol  ('Parent',ui.lay.view, 'Style','text', 'String', 'Y max (ms):', 'HorizontalAlignment','right');
      ui.num.maxsz = uicomponent('Parent',ui.lay.view, 'Style','JSpinner');
      ui.num.minsz = uicomponent('Parent',ui.lay.view, 'Style','JSpinner');
      ui.num.minx  = uicomponent('Parent',ui.lay.view, 'Style','JSpinner');
      ui.num.maxx  = uicomponent('Parent',ui.lay.view, 'Style','JSpinner');
      ui.num.miny  = uicomponent('Parent',ui.lay.view, 'Style','JSpinner');
      ui.num.maxy  = uicomponent('Parent',ui.lay.view, 'Style','JSpinner');
      ui.lay.view.Heights = 22*ones(1,6);
      ui.lay.view.Widths  = [105 -1];
            
      app.formatJSpinner(ui.num.xwin,    3,    0, Inf,   1, '.0', {@app.markDirty});
      app.formatJSpinner(ui.num.ywin,    3,    0, Inf, 0.5, '.0', {@app.markDirty});
      app.formatJSpinner(ui.num.psize,   5,    0, Inf, 0.5, '.0', {@app.markDirty});
      app.formatJSpinner(ui.num.pprom,   3,    0, Inf, 0.1, '.0', {@app.markDirty});
      app.formatJSpinner(ui.num.psep,    3,    0, Inf, 0.5, '.0', {@app.markDirty});
      app.formatJSpinner(ui.num.maxsz,   2,    0, Inf, 0.5, '.0', {@app.updateMarkerSize});
      app.formatJSpinner(ui.num.minsz, 0.1,    0, Inf, 0.1, '.0', {@app.updateMarkerSize});
      app.formatJSpinner(ui.num.minx,  -50, -Inf, Inf,   1,  '0', {@app.updateAxRange});
      app.formatJSpinner(ui.num.maxx,  500, -Inf, Inf,   1,  '0', {@app.updateAxRange});
      app.formatJSpinner(ui.num.miny,    0, -Inf, Inf,   1,  '0', {@app.updateAxRange});
      app.formatJSpinner(ui.num.maxy,   80, -Inf, Inf,   1,  '0', {@app.updateAxRange});
      warning on
      
      app.ui = ui;
      app.initPlotLegend();

    end
     
    function initPlotLegend(app)

      % Channel selector
      app.ui.chk.allch    = uicontrol('Parent', app.ui.lay.channels, 'Style', 'checkbox', 'String', 'All Channels', 'Value', 1, 'Callback',  @app.updatePlotVisibility);
      app.ui.tbl.channels = uitable  ('Parent', app.ui.lay.channels, 'CellEditCallback', @app.updatePlotVisibility);
      app.ui.lay.channels.Heights = [22 -1];

      app.updateChannelsTable();
      app.ui.tbl.channels.ColumnName     = {'+/-',' ','Positive',' ','Negative'};
      app.ui.tbl.channels.RowName        = {};
      app.ui.tbl.channels.ColumnEditable = [true, true, false, true, false];
      app.ui.tbl.channels.ColumnWidth    = {90, 18, 'auto', 18, 'auto'};

      % Events selector
      app.ui.chk.allevt = uicontrol('Parent', app.ui.lay.events, 'Style', 'checkbox', 'String', 'All Event Markers', 'Value', 1, 'Callback',  @app.updateEventVisibility);
      app.ui.tbl.events = uitable  ('Parent', app.ui.lay.events, 'CellEditCallback', @app.updateEventVisibility);
      app.ui.lay.events.Heights = [22 -1];

      % Reset selection
      app.evttable.Show(:) = true;
      app.ui.tbl.events.Data = table2cell(app.evttable(:,{'Show','X','EventName'}));      
      app.ui.tbl.events.ColumnName     = {' ','X','Event Name'};
      app.ui.tbl.events.RowName        = {};
      app.ui.tbl.events.ColumnEditable = [true, false, false];
      app.ui.tbl.events.ColumnWidth    = {18, 'auto','auto'};

    end


    function file = uigetfile(app, loadnplot)
      if isempty(app.ui)
        file = '';
      else
        file = app.ui.txt.file.String;
      end
      [filename, pathname] = uigetfile('*.mat', 'Select a saved Stacked Pulso File', file);
      if filename(1) == 0
        file = [];
      else
        file = fullfile(pathname,filename);
        if exist('loadnplot','var') && loadnplot
          app.loadData(file);
        end
      end      
    end


    function loadData(app, file)
      app.ui.txt.file.String = file;
      warning off      
      pbar = waitbar(0, sprintf('Loading "%s" ...', file), 'WindowStyle', 'modal');
      warning on

      % load pulsostack data
      pdat = load(file, 'cfg', 'channel_map', 'evts_table', 'pcamean', 'pcasd', 'xx', 'yy');    

      % load powerstep file
      if isfield(pdat.cfg,'PROJECT') && strcmp(pdat.cfg.PROJECT, 'Optogenetics PowerStepping Recording')
        pdat = app.loadPowerStepDat(file);
      end
        
      if any(~isfield(pdat, {'cfg', 'channel_map', 'evts_table', 'pcamean', 'xx', 'yy'}))
        errordlg('Unknown MAT file content. Unable to generate Peakogram.', 'Loading File');
        close(pbar);
        return;
      end
      app.pdat = pdat;
      waitbar(0.1, pbar);

      % Update events table
      app.evttable = table(app.pdat.cfg.NEW_SEGTIME(2:end-1)', app.pdat.cfg.SEG_LABELS(2:end-1)', ...
        'VariableNames', {'X','EventName'});
      app.evttable.Show(:) = true;
      app.ui.tbl.events.Data = table2cell(app.evttable(:,{'Show','X','EventName'}));

      % plot peaks
      app.plotPeaks(pbar);

      % update legends table
      chname = app.pdat.channel_map.Properties.VariableNames(2:end);
      nChan  = min(numel(chname), height(app.chtable));
      app.chtable.ChName(1:nChan) = chname(1:nChan);
      app.chtable.Valid (:)       = false;
      app.chtable.Valid (1:nChan) = true;
      app.updateChannelsTable();

      close(pbar);
    end
   
    function plotPeaks(app, pbar)
      
      if isempty(app.pdat), return; end

      % Add progressd bar
      parent_pbar = exist('pbar','var');
      if ~parent_pbar
        pbar = waitbar(0, 'Plotting Peakogram ...', 'WindowStyle', 'modal');
      end

      fs = 1000/median(diff(app.pdat.yy));

      % Get settings
      ysmooth  = app.ui.lst.ymeth.String{app.ui.lst.ymeth.Value};
      xsmooth  = app.ui.lst.xmeth.String{app.ui.lst.xmeth.Value};
      ywin     = round(app.ui.num.ywin.Value * fs / 1000);
      xwin     = round(app.ui.num.xwin.Value);
      pkheight = app.ui.num.psize.Value;
      pkprom   = app.ui.num.pprom.Value;
      pkdist   = round(app.ui.num.psep.Value * fs / 1000);
        
      CH_LABELS  = app.pdat.channel_map.Properties.VariableNames(2:end);
      SEG_TIMES  = app.evttable.X;
      % SEG_LABELS = app.evttable.EventName;
      % SEG_LABELS = cellfun(@(x,y) sprintf('%d\\newline%s',x,y), num2cell(SEG_TIMES), SEG_LABELS, 'UniformOutput', false);
        
      % Smoothing
      mpsnip = app.pdat.pcamean;
      if ~strcmp(ysmooth,'none')
        mpsnip = smoothdata(mpsnip, 2, ysmooth, ywin);
      end
      if ~strcmp(xsmooth,'none')
        mpsnip = smoothdata(mpsnip,  3, xsmooth, xwin);
      end
      
      waitbar(0.2, pbar);
      
      yt     = app.pdat.yy;
      xt     = app.pdat.xx;
      % ymask  = yt <= 80;
      pulseT = yt; %(ymask);
      rmask  = xt < 0;
      rstd   = sqrt(mean(mpsnip(:,:,rmask).^2, [2 3]));
      mpsnip = mpsnip ./ rstd;

      cla(app.ui.ax.pks);
      set(app.ui.ax.pks, 'Color', 'k', 'XTick',SEG_TIMES, 'TickLabelInterpreter','tex');
      app.ui.ax.xmark = xline(app.ui.ax.pks, SEG_TIMES,'w');
      ylabel(app.ui.ax.pks, 'Pulse time (ms)')
      app.updateAxRange();

      hold(app.ui.ax.pks,'on');
      warning off
      app.ui.pks = {};
      for cc = 1:numel(CH_LABELS)
      
        ppkLocs = cell(size(mpsnip,3),1);
        npkLocs = cell(size(mpsnip,3),1);
      
        for tt = 1:size(mpsnip,3)
      
          % mpavg_ = squeeze(mpsnip(cc,ymask,tt));
          mpavg_ = squeeze(mpsnip(cc,:,tt));
      
          % Find peaks
          [ppks,plocs,pwid,pprrom] = findpeaks( mpavg_,'MinPeakHeight',pkheight,'MinPeakProminence',pkprom,'MinPeakDistance',pkdist); 
          [npks,nlocs,nwid,nprrom] = findpeaks(-mpavg_,'MinPeakHeight',pkheight,'MinPeakProminence',pkprom,'MinPeakDistance',pkdist);
      
          ppkLocs{tt} = [xt(tt)*ones(numel(plocs),1), pulseT(plocs)', (1:numel(plocs))', ppks(:), pwid(:), pprrom(:)];
          npkLocs{tt} = [xt(tt)*ones(numel(nlocs),1), pulseT(nlocs)', (1:numel(nlocs))', npks(:), nwid(:), nprrom(:)];
          
        end
        ppkLocs = cat(1, ppkLocs{:});
        npkLocs = cat(1, npkLocs{:});
        
        % change to table to improved readability
        ppkLocs = array2table(ppkLocs, 'VariableNames', {'xt','yt','id','pkz','width','prom'});
        npkLocs = array2table(npkLocs, 'VariableNames', {'xt','yt','id','pkz','width','prom'});

        app.ui.pks{1,cc} = scatter(app.ui.ax.pks, ppkLocs.xt, ppkLocs.yt, 1, app.chtable.PColor(cc,:),'^','filled');
        app.ui.pks{2,cc} = scatter(app.ui.ax.pks, npkLocs.xt, npkLocs.yt, 1, app.chtable.NColor(cc,:),'v','filled');
        app.ui.pks{1,cc}.UserData = ppkLocs;
        app.ui.pks{2,cc}.UserData = npkLocs;

        % data tip labels
        dtip = app.ui.pks{1,cc}.DataTipTemplate;
        dtip.DataTipRows(1).Label = 'X-Time';    
        dtip.DataTipRows(2).Label = 'Y-Time (ms)';
        dtip.DataTipRows(3).Label = 'Size (sd)';
        dtip.DataTipRows(3).Value = double(ppkLocs.pkz);
        dtip.DataTipRows(4).Label = 'Ch';
        dtip.DataTipRows(4).Value = cellstr(repmat(string(CH_LABELS{cc})+"+",height(ppkLocs),1));

        dtip = app.ui.pks{2,cc}.DataTipTemplate;
        dtip.DataTipRows(1).Label = 'X-Time';    
        dtip.DataTipRows(2).Label = 'Y-Time (ms)';
        dtip.DataTipRows(3).Label = 'Size (sd)';
        dtip.DataTipRows(3).Value = double(-npkLocs.pkz);
        dtip.DataTipRows(4).Label = 'Ch';
        dtip.DataTipRows(4).Value = cellstr(repmat(string(CH_LABELS{cc})+"-",height(npkLocs),1));
        
        waitbar(0.2 + 0.8*cc/numel(CH_LABELS), pbar);
      
      end
      warning on  
      % title('Peaks')
      % legstr1 = string(CH_LABELS) + "+";
      % legstr2 = string(CH_LABELS) + "-";
      % legstr  = [legstr1; legstr2];
      % legend(sh(:),legstr(:),'Color','w','Location','NorthWestOutside')

      app.updateMarkerSize();
       
      % Update current settings text
      app.ui.txt.ymeth.String  = ysmooth;
      app.ui.txt.xmeth.String  = xsmooth;
      app.ui.txt.ywin.String   = num2str(1000*ywin/fs);
      app.ui.txt.xwin.String   = num2str(xwin);
      app.ui.txt.psize.String  = num2str(pkheight);
      app.ui.txt.pprom.String  = num2str(pkprom);
      app.ui.txt.psep.String   = num2str(1000*pkdist/fs);

      app.markDirty(app.ui.lst.ymeth,[],false);
      app.markDirty(app.ui.lst.xmeth,[],false);
      app.markDirty(app.ui.num.ywin, [],false);
      app.markDirty(app.ui.num.xwin, [],false);
      app.markDirty(app.ui.num.psize,[],false);
      app.markDirty(app.ui.num.pprom,[],false);
      app.markDirty(app.ui.num.psep, [],false);
      app.ui.btn.plot.BackgroundColor = [0.9 0.9 0.9];

      app.updateEventVisibility();

      if ~parent_pbar
        close(pbar)
      end

    end
     
    function updateAxRange(app, src, evt)
   
      minx = app.ui.num.minx.Value;
      maxx = app.ui.num.maxx.Value;
      miny = app.ui.num.miny.Value;
      maxy = app.ui.num.maxy.Value;

      axis(app.ui.ax.pks, [minx maxx miny maxy]);

      % app.ui.txt.minx.String  = num2str(minx);
      % app.ui.txt.maxx.String  = num2str(maxx);
      % app.ui.txt.miny.String  = num2str(miny);
      % app.ui.txt.maxy.String  = num2str(maxy);
      
    end

    function updateMarkerSize(app, src, evt)
      
      if isempty(app.ui.pks), return; end

      mksize = app.ui.num.maxsz.Value;
      minmk  = app.ui.num.minsz.Value;
            
      for cc = 1:size(app.ui.pks,2)

        ppkLocs = app.ui.pks{1,cc}.UserData;
        npkLocs = app.ui.pks{2,cc}.UserData;

        basesize = quantile([ppkLocs.prom;npkLocs.prom], 0.9);
        % basesize = max(basesize, 1);
        ppkLocs.mksize = ppkLocs.prom / basesize;
        npkLocs.mksize = npkLocs.prom / basesize;
        % ppkLocs.mksize = ppkLocs.mksize.^2;
        % npkLocs.mksize = npkLocs.mksize.^2;
        ppkmask = ppkLocs.mksize < minmk;
        npkmask = npkLocs.mksize < minmk;

        % Assign nan to masked data points
        %  - this means we do not need toupdate datatip assignments
        
        sz = mksize*ppkLocs.mksize;
        sz(ppkmask) = nan;
        app.ui.pks{1,cc}.SizeData = sz;

        sz = mksize*npkLocs.mksize;
        sz(npkmask) = nan;
        app.ui.pks{2,cc}.SizeData = sz;
      end

      % app.ui.txt.maxsz.String  = num2str(mksize);
      % app.ui.txt.minsz.String  = num2str(minmk);

    end


    function markDirty(app,src,evt,dirty)
      if ~exist('dirty','var'), dirty = true; end

      if dirty
        switch class(src)
          case {'matlab.ui.container.internal.JavaWrapper', 'javahandle_withcallbacks.javax.swing.JSpinner'}
            get(src.Editor,'TextField').setBackground(java.awt.Color(1, 0.7, 0.7));
          otherwise
            src.BackgroundColor = [1 0.7 0.7];
        end
        app.ui.btn.plot.BackgroundColor = [1 0.7 0.7];
      
      else
        switch class(src)
          case {'matlab.ui.container.internal.JavaWrapper', 'javahandle_withcallbacks.javax.swing.JSpinner'}
            get(src.Editor,'TextField').setBackground(java.awt.Color(1, 1, 1));
          otherwise
            src.BackgroundColor = [1 1 1];
        end
      end
    end

    function resetSettings(app)
      
      % Reset settings from previous run
      app.ui.lst.ymeth.Value = find(strcmp(app.ui.txt.ymeth.String, app.ui.lst.ymeth.String));
      app.ui.lst.xmeth.Value = find(strcmp(app.ui.txt.xmeth.String, app.ui.lst.xmeth.String));
      app.ui.num.ywin.Value  = round(str2double(app.ui.txt.ywin .String) * 10) / 10;
      app.ui.num.xwin.Value  = round(str2double(app.ui.txt.xwin .String) * 10) / 10;
      app.ui.num.psize.Value = round(str2double(app.ui.txt.psize.String) * 10) / 10;
      app.ui.num.pprom.Value = round(str2double(app.ui.txt.pprom.String) * 10) / 10;
      app.ui.num.psep.Value  = round(str2double(app.ui.txt.psep .String) * 10) / 10;
      
      % Wait for the JSpinner callbacks to finish executing (pink labelling)
      pause(0.1);

      % Unset colors
      app.markDirty(app.ui.lst.ymeth,[],false);
      app.markDirty(app.ui.lst.xmeth,[],false);
      app.markDirty(app.ui.num.ywin, [],false);
      app.markDirty(app.ui.num.xwin, [],false);
      app.markDirty(app.ui.num.psize,[],false);
      app.markDirty(app.ui.num.pprom,[],false);
      app.markDirty(app.ui.num.psep, [],false);
      app.ui.btn.plot.BackgroundColor = [0.9 0.9 0.9];

    end

    function updateChannelsTable(app)

      % Reset selection
      app.chtable.All(:)      = true;
      app.chtable.Positive(:) = true;
      app.chtable.Negative(:) = true;

      % Rename Marker labels

      app.chtable.PMarker  = cellfun(@(x,y) ...
        sprintf('<html><font size=4 color=%02x%02x%02x>\x25b2</font> %s+</html>', ...
        round(255*x(1)), round(255*x(2)), round(255*x(3)), y), ...
        num2cell(app.chtable.PColor,2),app.chtable.ChName, 'UniformOutput',false);

      app.chtable.NMarker  = cellfun(@(x,y) ...
        sprintf('<html><font size=4 color=%02x%02x%02x>\x25bc</font> %s-</html>', ...
        round(255*x(1)), round(255*x(2)), round(255*x(3)), y), ...
        num2cell(app.chtable.NColor,2),app.chtable.ChName, 'UniformOutput',false);

      tbldat = table2cell(app.chtable(app.chtable.Valid,{'All','Positive','PMarker','Negative','NMarker'}));
      app.ui.tbl.channels.Data = tbldat;
      
    end

    function updateEventVisibility(app, src, evt)
      
      if isempty(app.ui.pks), return; end

      if ~exist('src','var')
        % do nothing

      elseif src == app.ui.chk.allevt
        vis = app.ui.chk.allevt.Value;
        if vis
          [app.ui.ax.xmark.Visible] = deal('on');
        else
          [app.ui.ax.xmark.Visible] = deal('off');
        end
        app.ui.tbl.events.Data(:,1) = {vis == 1};
        
      else        
        evtid = evt.Indices(1);
        vis   = evt.NewData;
        if vis
          app.ui.ax.xmark(evtid).Visible = 'on';
        else
          app.ui.ax.xmark(evtid).Visible = 'off';
        end
      end

      % Update X Tick marks
      showmask = cell2mat(app.ui.tbl.events.Data(:,1));
      SEG_TIMES  = app.evttable.X;
      SEG_LABELS = app.evttable.EventName;
      SEG_LABELS = cellfun(@(x,y) sprintf('%d\\newline%s',x,y), num2cell(SEG_TIMES), SEG_LABELS, 'UniformOutput', false);
      SEG_LABELS(~showmask) = {''};
      app.ui.ax.pks.XTickLabel = SEG_LABELS;

    end

    function updatePlotVisibility(app, src, evt)

      if isempty(app.ui.pks), return; end

      if src == app.ui.chk.allch

        vis = app.ui.chk.allch.Value == 1;
        if vis, visstr = 'on'; else, visstr = 'off'; end
        
        allpks = cat(1, app.ui.pks{:});
        [allpks.Visible] = deal(visstr);
        app.ui.tbl.channels.Data(:,1) = {vis};
        app.ui.tbl.channels.Data(:,2) = {vis};
        app.ui.tbl.channels.Data(:,4) = {vis};

      else

        ch  = evt.Indices(1);
        pk  = evt.Indices(2);
        vis = evt.NewData;
        if vis, visstr = 'on'; else, visstr = 'off'; end
        
        switch pk
          case 1
            app.ui.pks{1,ch}.Visible = visstr;
            app.ui.pks{2,ch}.Visible = visstr;
            src.Data{ch,2} = vis;
            src.Data{ch,4} = vis;
  
          case 2
            app.ui.pks{1,ch}.Visible = visstr;
            src.Data{ch,1} = src.Data{ch,2} || src.Data{ch,4};
  
          case 4
            app.ui.pks{2,ch}.Visible = visstr;
            src.Data{ch,1} = src.Data{ch,2} || src.Data{ch,4};
  
        end
        
      end

    end

    function savePeaks(app)
      if isempty(app.ui.pks), return; end

      CH_LABELS = string(app.pdat.channel_map.Properties.VariableNames(2:end));

      % Gather all data
      pktable = cell(size(app.ui.pks));
      for cc = 1:size(app.ui.pks,2)
        pktable{1,cc} = app.ui.pks{1,cc}.UserData;
        pktable{1,cc}.Channel(:) = CH_LABELS(cc);
        pktable{1,cc}.Sign(:)    = +1;

        pktable{2,cc} = app.ui.pks{2,cc}.UserData;
        pktable{2,cc}.Channel(:) = CH_LABELS(cc);
        pktable{2,cc}.Sign(:)    = -1;        
      end

      pktable  = cat(1, pktable{:});
      varnames = string(pktable.Properties.VariableNames);
      varnames(varnames == "xt")    = "EventTime";
      varnames(varnames == "yt")    = "PeakTime__ms";
      varnames(varnames == "id")    = "EventTime_PeakID";
      varnames(varnames == "pkz")   = "PeakHeight__z";
      varnames(varnames == "width") = "PeakWidth__ms";
      varnames(varnames == "prom")  = "PeakProminence__z";
      pktable.Properties.VariableNames = varnames;

      % Save to Excel
      [filename, pathname] = uiputfile({'*.xls','*.xlsx'}, 'Save Peakogram data');
      if filename(1) == 0, return; end

      outfile = fullfile(pathname,filename);
      wb = waitbar(0.2,sprintf('Saving to "%s"',outfile));      
      writetable(pktable,outfile,'Sheet','Peaks');
      waitbar(0.4,wb);      
      writetable(app.pdat.channel_map,outfile,'Sheet','ChannelMap');
      waitbar(0.6,wb);      
      writetable(app.pdat.evts_table, outfile,'Sheet','Events');
      waitbar(0.8,wb);   

      segtable = table(app.pdat.cfg.NEW_SEGTIME(:), app.pdat.cfg.SEG_LABELS(:), [' ';app.pdat.cfg.SEG_MARKERS(:);' '], ...
        'VariableNames', {'NewEventTime','EventNameShort','EventName'});
      writetable(segtable, outfile,'Sheet','EventTimeMapping');
      waitbar(1,wb);   

      msgbox(sprintf('Peakogram data saved in "%s"', outfile),'Save Peakogram data','modal');
      close(wb);

    end
        

    function plotAverageEEG(app, src, evt)

      if isempty(app.ui.pks), return; end

      % Identify selected events
      showmask   = [app.ui.tbl.events.Data{:,1}];
      SEG_TIMES  = [-Inf; app.evttable.X(showmask); Inf];
      SEG_LABELS = app.evttable.EventName(showmask);
      YBINS      = app.pdat.yy(1:3:end);
      yy         = YBINS(1:end-1) + diff(YBINS)/2;

      pktable = cell(numel(SEG_TIMES)-1,1);

      figure
      tiledlayout(numel(SEG_TIMES)-1,2)
      for ii = 1:numel(SEG_TIMES)-1

        % Average eeg
        ax(ii,1) = nexttile;
        idx = app.pdat.xx >= SEG_TIMES(ii) & app.pdat.xx < SEG_TIMES(ii+1);
        avgeeg = mean(app.pdat.pcamean(:,:,idx),3);
        plot(app.pdat.yy,1e3*avgeeg);
        set(ax(ii,1),'ColorOrder', app.chtable.PColor);
        if isinf(SEG_TIMES(ii))
          title(sprintf('X < %s', SEG_LABELS{ii}));
        elseif isinf(SEG_TIMES(ii+1))
          title(sprintf('X >= %s', SEG_LABELS{ii-1}));
        else
          title(sprintf('%s < X <= %s', SEG_LABELS{ii-1}, SEG_LABELS{ii}));
        end
        set(ax(ii,1),'XTickLabel',{},'YTickLabel',{},'Box','off')

        % Peak histogram
        ax(ii,2) = nexttile;
        hold on
        for jj = size(app.ui.pks,2):-1:1
          ppkx   = app.ui.pks{1,jj}.XData;
          ppmask = ppkx >= SEG_TIMES(ii) & ppkx < SEG_TIMES(ii+1);
          pcount = histcounts(app.ui.pks{1,jj}.YData(ppmask),YBINS);
          npkx   = app.ui.pks{2,jj}.XData;
          npmask = npkx >= SEG_TIMES(ii) & npkx < SEG_TIMES(ii+1);
          ncount = histcounts(app.ui.pks{2,jj}.YData(npmask),YBINS);
          pcount = pcount / numel(idx);
          ncount = ncount / numel(idx);
          
          findpeaks(pcount)

          plot(yy, pcount,'Color',app.chtable.PColor(jj,:));
          plot(yy,-ncount,'Color',app.chtable.NColor(jj,:));
        end
        set(ax(ii,2),'XTickLabel',{},'YTickLabel',{},'Box','off')

      end
      set(ax(end,1),'XTickLabelMode','auto','YTickLabelMode','auto')
      ylabel(ax(end,1),'mV');
      xlabel(ax(end,1),'ms');

      set(ax(end,2),'XTickLabelMode','auto','YTickLabelMode','auto')
      ylabel(ax(end,2),'rate');
      xlabel(ax(end,2),'ms');
      
      linkaxes(ax(:,1))
      linkaxes(ax(:,2))
      xlim(ax(1,2),xlim(ax(1,1)));

    end





  end


  methods (Static)

    function formatJSpinner(js, val, minval, maxval, step, dispformat, callback)
      js.Model  = javax.swing.SpinnerNumberModel(val, minval, maxval, step);
      js.Editor = javaObject('javax.swing.JSpinner$NumberEditor', js.JavaComponent, dispformat);
      js.StateChangedCallback = callback;
    end


    function img = loadicon(src)
      [img, map, alpha] = imread(src);
      sz = size(img);
      if any(sz > 16)
        if ~isempty(map)
          img = imresize(img, map, [16 16]);
        else
          img = imresize(img, [16 16]);
        end
        if ~isempty(alpha)
          alpha = imresize(alpha, [16 16], 'nearest');
        end          
      end
      if ~isempty(map)
        img  = img + 1;
        img_ = map(img,:);
        img_ = reshape(img_, [size(img) 3]);
        if isempty(alpha)
          finfo = imfinfo(src);
          alpha = img ~= finfo.TransparentColor;
        end
        img  = img_;
      end
      if isa(img,'uint8')
        img = double(img)/255;
      elseif isa(img,'uint16')
        img = double(img)/65535;
      end
      if ~isempty(alpha)
        if ndims(img) == 3
          img = reshape(img, [], 3);
          img(alpha == 0,:) = nan;
          img = reshape(img, [size(alpha) 3]);
        else
          img(alpha == 0) = nan;
        end
      end
    end

    function [pdat, axrange] = loadPowerStepDat(psfile)

      pstepdat = load(psfile, 'cfg', 'sniptable', 'ts__ms');

      pdat = struct();

      % Set up app.pdat.cfg
      if ~ismember('power__mW',pstepdat.sniptable.Properties.VariableNames)
        pstepdat.sniptable = sortrows(pstepdat.sniptable,'power__V');
        [uniqueV, uidx]    = unique(pstepdat.sniptable.power__V);
        pstepdat.cfg.SEG_MARKERS = cellstr(uniqueV(:)' + "V");
        zeroidx = find(uniqueV > 0, 1);
        uidx = uidx - uidx(zeroidx);
      else
        pstepdat.sniptable = sortrows(pstepdat.sniptable,'power__mW');
        [uniquemW, uidx]   = unique(pstepdat.sniptable.power__mW);
        pstepdat.cfg.SEG_MARKERS = cellstr(uniquemW(:)' + "mW");
        zeroidx = find(uniquemW > 0, 1);
        uidx = uidx - uidx(zeroidx);
      end
      pstepdat.cfg.SEG_LABELS  = [{''} pstepdat.cfg.SEG_MARKERS {''}];
      pstepdat.cfg.NEW_SEGTIME = [-Inf uidx(:)' Inf];
      pdat.cfg = pstepdat.cfg;

      pdat.xx = (1:height(pstepdat.sniptable)) + uidx(1) - 1;
      pdat.yy = pstepdat.ts__ms.eeg;


      % Set up app.pdat.channel_map
      chnum = fieldnames(pstepdat.cfg.expcfg);
      chnum = chnum(startsWith(chnum,'Ch'));
      chidx = str2double(extractAfter(chnum,'Ch'));
      [chidx, sidx] = sort(chidx);
      chnum = chnum(sidx);
      chname = cellfun(@(x) pstepdat.cfg.expcfg.(x), chnum, 'UniformOutput', false);
      mask   = cellfun(@isempty, chname);
      chstruct = cell2struct([{string(pstepdat.cfg.expcfg.Recording)}; num2cell(chidx(~mask))], ...
        ['Recording'; chname(~mask)]);
      pdat.channel_map = struct2table(chstruct);

      % Set up app.pdat.evts_table
      pdat.evts_table = table();
      
      % Set up pulsogram (ch x yy x xx)
      snip_ = cellfun(@(x) permute(pstepdat.sniptable.(x+"_snip__V"),[3 2 1]), ...
        chnum, 'UniformOutput', false);
      pdat.pcamean = cat(1, snip_{:});
      pdat.pcasd   = nan(size(pdat.pcamean));

      % recommend new axis range
      axrange = [];

    end
  end

end