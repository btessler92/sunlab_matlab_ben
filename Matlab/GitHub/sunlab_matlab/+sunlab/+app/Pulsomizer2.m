classdef Pulsomizer2 < handle
%% Class to review spontaneodaus pulsograms
  
  properties (Constant)
    VERSION = "v2.4.9, 2025.10.10";

    CSR_MODES = ["~","Ch1-4","All","Sz","PC1"];
    % Add lead-based CSR modes
  end

  properties
    ui structobj = structobj(struct());
    active_plots
    active_dat
    dat
    mzdat
    excel 
    excel_currscorer 
    excel_allscorers
    dirty_score = false;
    dirty_excel = false;
    marker_table_selection
    marker_table_position
  end


  methods
    
    function app = Pulsomizer2(dat, plotcfg)
     
      if ~exist('plotcfg','var')
        plotcfg = struct();
      end

      % Initilize UI
      app.initUI();

      % Initialize parralel pool
      p = gcp('nocreate');
      if isempty(p), parpool("threads"); end

      % Load data
      if exist('dat','var')
        if ischar(dat) || isstring(dat)
          app.loadData(dat,plotcfg);
        else
          app.dat = dat;
        end
      else
        
      end

      % Plot data
      app.plot();

    end

    %%
    function isok = loadData(app, dat, pulsocfg, wb)

      isok = false;
      
      % Load mat file
      if exist(dat,'file') || exist([dat,'.mat'],'file')
        datout = app.loadDataFile(dat, wb);
        if isempty(datout), return; end
        app.dat = datout;
        isok    = true;
      else
        return;
      end

      app.setUIDefaults(app.dat);

      if ~exist('pulsocfg','var')
        pulsocfg = struct();
      end        
      app.dat = app.getPulsogram(app.dat, pulsocfg);

    end

    %%
    function datout = loadDataFile(app, datin, wb)

      datout = [];

      fprintf('Load %s ...\n', datin);
      
      datfile = load(datin);        
      if exist('wb','var') && isvalid(wb{1})
        if numel(wb) == 3
          waitbar(wb{2}, wb{1}, wb{3});
        else
          waitbar(wb{2}, wb{1});
        end
      end

      % Dealing with an Emory EEG seizure file
      if isfield(datfile,'FileFormat')
        if datfile.FileFormat == "seegmat"
          datfile.filename = datin;
          datout = app.loadEmorySEEGDat(datfile);
        else
          datfile.FileType
        end
                
      % Dealing with a seizure file
      elseif isfield(datfile,'SeizureID')
        % app.ui.lst.commsig.Value = 2;
        datout = app.loadSzDat(datfile);

      % Deailing with a tdtmat file
      elseif isfield(datfile,'streams')

      end

    end

    %%
    function initUI(app)

      ui = app.ui;

      % Create Figure
      ui.fig = figure('Name', "Pulsomizer " + app.VERSION, ...
        'NumberTitle','off','MenuBar','none','Toolbar','none','CloseRequestFcn', @app.closeFig, ...
        'WindowButtonDownFcn', @app.toggleScorer, 'WindowButtonUpFcn', @app.toggleScorer);
      ui.fig.Position(2)   = 50; %ui.fig.Position(2) + ui.fig.Position(4) - app.FIGSIZE(2);
      ui.fig.Position(3:4) = [1400, 760];

      % Main figure layout
      ui.lay.main        = uix.HBoxFlex   ('Parent', ui.fig,             'Spacing', 10, 'Padding', 10);
      ui.lay.main_ctrls  = uix.VBox       ('Parent', ui.lay.main,        'Spacing',  7, 'Padding',  0);
      ui.tab.main_plots  = uitabgroup     ('Parent', ui.lay.main,        'SelectionChangedFcn', @app.reviewMainTabChange);
      ui.tab.main_eeg    = uitab          ('Parent', ui.tab.main_plots,  'Title', 'EEG & Pulsograms ');
      ui.tab.main_mzeeg  = uitab          ('Parent', ui.tab.main_plots,  'Title', 'Cross-Seizure EEG ');
      ui.tab.main_sum    = uitab          ('Parent', ui.tab.main_plots,  'Title', 'Subject Summary ');
      ui.lay.main.Widths = [335, -1];

      % Set up default colormaps
      ui.cmap.segline = lines(7);
      ui.cmap.segline = [0.7 0.7 0.7; ui.cmap.segline([5 2],:)];
      ui.cmap.marker  = [0 0 0];
      ui.cmap.clean   = [0.94 0.94 0.94];
      ui.cmap.dirty   = [1 0.7 0.7];
      ui.cmap.ready   = [0.7 1 0.7];
            
      % Initialize UI content
      app.initUIControls();
      app.initUIPlots();
      app.initUImzPlots();
      app.initUISummary();
      ui.fig.SizeChangedFcn = @app.updateScrollPaneSize;
      drawnow;

    end

    %%
    function initUIControls(app)
      ui = app.ui;

      % Panel overview
      ui.lay.excel    = uix.VBox  ('Parent', ui.lay.main_ctrls, 'Spacing',  5, 'Padding', 0);
      ui.pan.pulsocfg = uitabgroup('Parent', ui.lay.main_ctrls);
      ui.lay.butts    = uix.HBox  ('Parent', ui.lay.main_ctrls, 'Spacing',  2, 'Padding', 0);
                        uix.Empty ('Parent', ui.lay.main_ctrls);
      ui.pan.markers  = uix.VBox  ('Parent', ui.lay.main_ctrls, 'Spacing',  0, 'Padding', 0);
      ui.pan.plotcfg  = uitabgroup('Parent', ui.lay.main_ctrls);
      ui.lay.main_ctrls.Heights = [75 140 30 1 -1 290];
     
      % Identification Row
      ui.lay.ident    = uix.HBox ('Parent', ui.lay.excel, 'Spacing', 5, 'Padding', 0);
      ui.lbl.ident    = uicontrol('Parent', ui.lay.ident, 'Style', 'edit', 'String', 'Seizure ID', 'Enable', 'inactive', 'ForegroundColor', 'w', 'BackgroundColor', 'k', 'FontSize', 10, 'FontWeight', 'bold');
      ui.txt.scorer   = uicontrol('Parent', ui.lay.ident, 'Style', 'edit', 'String', '[scorer]',   'Enable', 'inactive');
      ui.pan.excelf   = uix.Panel('Parent', ui.lay.excel);
      ui.lay.excelf   = uix.HBox ('Parent', ui.pan.excelf, 'Spacing', 1, 'Padding', 5);
      ui.lbl.excel    = uicontrol('Parent', ui.lay.excelf, 'Style', 'text', 'String', 'Excel File: ', 'HorizontalAlignment', 'right');
      ui.txt.excel    = uicontrol('Parent', ui.lay.excelf, 'Style', 'edit', 'String', '[file name]',  'Enable', 'inactive');
      ui.btn.xls_open = uicontrol('Parent', ui.lay.excelf, 'Style', 'pushbutton', 'Callback', @app.openExcel, 'CData',  loadicon('open_24.png'), 'Tooltip', 'Open Excel File ...');
      
      ui.lay.excel.Heights = [30 35];
      ui.lay.ident.Widths  = [-1 50];
      ui.lay.excelf.Widths = [55 -1 22];
       
      % Pulso config Tab
      ui.tab.pulsocfg = uitab(ui.pan.pulsocfg, 'title', 'Pulso Config');
      ui.lay.scorers  = uix.HBox ('Parent', ui.pan.markers, 'Spacing', 0, 'Padding', 0);
      ui.tab.markers  = uix.Panel('Parent', ui.pan.markers);
      ui.tab.plotcfg  = uitab(ui.pan.plotcfg,  'title', 'Plot Config');    
      ui.pan.markers.Heights = [25 -1];

      % buttons and scorer list
      ui.btn.pulso    = uicontrol ('Parent', ui.lay.butts, 'Style', 'pushbutton', 'String', 'Update Pulso', 'Callback', @app.updatePulsogram, 'BackgroundColor', app.ui.cmap.ready, 'FontSize', 8, 'FontWeight', 'bold');      
                        uix.Empty ('Parent', ui.lay.butts);
      ui.btn.savesz   = uicontrol ('Parent', ui.lay.butts, 'Style', 'pushbutton' ,'String', 'Commit Seizure Timing', 'Callback', @app.commitScores,  'BackgroundColor', app.ui.cmap.ready);
      ui.btn.xls_save = uicontrol ('Parent', ui.lay.butts, 'Style', 'pushbutton', 'Callback', @app.saveExcel, 'CData',  loadicon('save_24.png'), 'Tooltip', 'Save ...');
      ui.lay.butts.Widths = [-1 4 -1 30];

      ui.txt.currscore  = uicontrol ('Parent', ui.lay.scorers, 'Style', 'edit', 'String', 'Current Markers', 'Enable', 'inactive', 'BackgroundColor', 'w', 'FontSize', 9);
      ui.txt.scorers(1) = uicontrol ('Parent', ui.lay.scorers, 'Style', 'edit', 'String', 'S1', 'Enable', 'inactive', 'BackgroundColor', [0.9 0.9 0.9]);
      ui.txt.scorers(2) = uicontrol ('Parent', ui.lay.scorers, 'Style', 'edit', 'String', 'S2', 'Enable', 'inactive', 'BackgroundColor', [0.9 0.9 0.9]);
      ui.lay.scorers.Widths = [150 40 40];

      cm = uicontextmenu(ui.fig);
      uimenu(cm, 'Text', 'Undo changes', 'MenuSelectedFcn', @(~,~) app.replaceMarkerTable(ui.txt.currscore));
      ui.txt.currscore.ContextMenu = cm;
      
      warning off

      % Pulso construction settings
      ui.lay.pulsocfg0 = uix.VBox   ('Parent', ui.tab.pulsocfg,  'Spacing', 0, 'Padding', 7);
      ui.lay.pulsocfg2 = uix.Grid   ('Parent', ui.lay.pulsocfg0, 'Spacing', 3, 'Padding', 0);
      ui.lbl.commsig   = uicontrol  ('Parent', ui.lay.pulsocfg2, 'Style', 'text',       'String', 'Common signal:', 'HorizontalAlignment', 'right');
      ui.lst.commsig   = uicontrol  ('Parent', ui.lay.pulsocfg2, 'Style', 'popupmenu',  'String', {'[No action]', 'From Ch1-4', 'From All channels', 'From Seizure channels','PC1'}, 'Value', 2, 'Callback', {@app.markPulsoCfgDirty, "commsig"});
      ui.txt.cur_commsig = uicontrol('Parent', ui.lay.pulsocfg2,  'Style', 'edit', 'String',   '~', 'UserData',  1, 'Enable', 'inactive', 'BackgroundColor', app.ui.cmap.clean);
      ui.lay.pulsocfg2.Widths  = [100 -1 75];
      ui.lay.pulsocfg2.Heights = 22*ones(1,1);      
      
      ui.lay.pulsocfg  = uix.Grid   ('Parent', ui.lay.pulsocfg0, 'Spacing', 3, 'Padding', 0);
      ui.lbl.bandpass  = uicontrol  ('Parent', ui.lay.pulsocfg, 'Style', 'text', 'String', 'Bandpass (Hz):',     'HorizontalAlignment', 'right');
      ui.lbl.snipwin   = uicontrol  ('Parent', ui.lay.pulsocfg, 'Style', 'text', 'String', 'Snip window (ms):',  'HorizontalAlignment', 'right');
      ui.lbl.thresh    = uicontrol  ('Parent', ui.lay.pulsocfg, 'Style', 'text', 'String', 'Threshold (x mad):', 'HorizontalAlignment', 'right');
      ui.num.hicut     = uijspinner ('Parent', ui.lay.pulsocfg, 'Value',   12, 'StateChangedCallback', {@app.markPulsoCfgDirty, "hicut"},     'Min', 1);
      ui.num.presnip   = uijspinner ('Parent', ui.lay.pulsocfg, 'Value', -100, 'StateChangedCallback', {@app.markPulsoCfgDirty, "presnip"});
      ui.num.thresh    = uijspinner ('Parent', ui.lay.pulsocfg, 'Value',    5, 'StateChangedCallback', {@app.markPulsoCfgDirty, "threshold"}, 'Min', 1);
      ui.num.locut     = uijspinner ('Parent', ui.lay.pulsocfg, 'Value',  200, 'StateChangedCallback', {@app.markPulsoCfgDirty, "locut"},     'Min', 1);
      ui.num.postsnip  = uijspinner ('Parent', ui.lay.pulsocfg, 'Value',  150, 'StateChangedCallback', {@app.markPulsoCfgDirty, "postsnip"});
                         uix.Empty  ('Parent', ui.lay.pulsocfg);
      ui.txt.cur_bandpass = uicontrol('Parent', ui.lay.pulsocfg, 'Style', 'edit', 'String',   '[12 200]', 'UserData',   [12 200], 'Enable', 'inactive', 'BackgroundColor', app.ui.cmap.clean);
      ui.txt.cur_snipwin  = uicontrol('Parent', ui.lay.pulsocfg, 'Style', 'edit', 'String', '[-100 150]', 'UserData', [-100 150], 'Enable', 'inactive', 'BackgroundColor', app.ui.cmap.clean);
      ui.txt.cur_thresh   = uicontrol('Parent', ui.lay.pulsocfg, 'Style', 'edit', 'String',          '5', 'UserData',          5, 'Enable', 'inactive', 'BackgroundColor', app.ui.cmap.clean);
      ui.lay.pulsocfg.Widths   = [100 -1 -1 75];
      ui.lay.pulsocfg.Heights  = 22*ones(1,3);      
      ui.lay.pulsocfg0.Heights = [25 75];      

      % Marker table
      ui.lay.markers   = uix.VBox('Parent', ui.tab.markers, 'Spacing', 5, 'Padding', 7);
      ui.lay.markedit  = uix.HBox('Parent', ui.lay.markers, 'Spacing', 5);
      ui.lbl.reflbl    = uicontrol  ('Parent', ui.lay.markedit, 'Style', 'text', 'String', 'T0 = ??s (ref point)', 'HorizontalAlignment', 'left', 'UserData', 0);
      ui.lbl.marklbl   = uicontrol  ('Parent', ui.lay.markedit, 'Style', 'text', 'String', 'Ch1-Rb: ', 'FontWeight', 'bold', 'HorizontalAlignment', 'right', 'UserData', [1,5]);
      ui.num.markval   = uijspinner ('Parent', ui.lay.markedit, 'Value',  0, 'StateChangedCallback',  @app.updateMarkerEditVal, 'Step', 0.1, 'Format', '.0');
      ui.lay.markedit.Widths = [-1 100 50];
      
      ui.table.markers = uitable ('Parent', ui.lay.markers, 'CellSelectionCallback', @app.selectMarkerEditVal);
      cm = uicontextmenu(ui.fig);
      markeritem(1) = uimenu(cm, 'Text', 'Set Highlighted Cell Value', 'MenuSelectedFcn', @app.setMarkerCellValue);
      markeritem(2) = uimenu(cm, 'Text', 'Zero Reverberant Phase',     'MenuSelectedFcn', {@app.setMarkerCellValue,"rp0"});
      markeritem(3) = uimenu(cm, 'Text', 'Zero Paroxysmal',            'MenuSelectedFcn', {@app.setMarkerCellValue,"px0"});
      ui.table.markers.ContextMenu = cm;

      % For scrolling the table to specific rows
      % ui.jobj.table.markers = findjobj(ui.table.markers);
      jscrollpane           = javaObjectEDT(findjobj(ui.table.markers));
      ui.jobj.table.markers = javaObjectEDT(jscrollpane.getViewport);

     
      ui.lay.markleg   = uix.HBox('Parent', ui.lay.markers);
      app.initMarkersTable(4, 0, 0, 0, 0, "");
      ui.lay.markers.Heights = [22 -1 15];

      uicontrol('Parent',ui.lay.markleg,'Style','text','String','Pre');
      uicontrol('Parent',ui.lay.markleg,'Style','edit','BackgroundColor',app.ui.cmap.segline(1,:),'Enable','inactive');
      uicontrol('Parent',ui.lay.markleg,'Style','text','String','Rb');
      uicontrol('Parent',ui.lay.markleg,'Style','edit','BackgroundColor',app.ui.cmap.segline(2,:),'Enable','inactive');
      uicontrol('Parent',ui.lay.markleg,'Style','text','String','Px');
      uicontrol('Parent',ui.lay.markleg,'Style','edit','BackgroundColor',app.ui.cmap.segline(3,:),'Enable','inactive');
      uicontrol('Parent',ui.lay.markleg,'Style','text','String','SzEnd');
      ui.lay.markleg.Widths = [30 -1 20 -1 20 -1 40]; % 15 80];

      % Plot config
      ui.lay.plotcfg    = uix.Grid   ('Parent', ui.tab.plotcfg, 'Spacing', 3, 'Padding', 7);
      ui.lbl.tileheight = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Tile height (px):',    'HorizontalAlignment', 'right');
      ui.lbl.eeg_xlim   = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'EEG x-lim (s):',       'HorizontalAlignment', 'right');
      ui.lbl.eeg_ylim   = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'EEG y-lim (mv):',      'HorizontalAlignment', 'right');
      ui.lbl.pulso_xsel = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Pulso x-mode:',        'HorizontalAlignment', 'right');
      ui.lbl.pulso_xlim = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Pulso x-lim (T0-Px):', 'HorizontalAlignment', 'right');
      ui.lbl.pulso_ylim = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Pulso y-lim (ms):',    'HorizontalAlignment', 'right');
      ui.lbl.pulso_clim = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Pulso c-lim (mad):',   'HorizontalAlignment', 'right');
      ui.lbl.pulso_sm   = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Smooth win (spks):',   'HorizontalAlignment', 'right');
      ui.lbl.spks_xlim  = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Spikes x-lim (ms):',   'HorizontalAlignment', 'right');
      ui.lbl.spks_ylim  = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Spikes y-lim (mad):',  'HorizontalAlignment', 'right');

      ui.num.tileheight = uijspinner ('Parent', ui.lay.plotcfg, 'Value', 100, 'StateChangedCallback', @app.updatePlotHeight, 'Min', 5, 'Step', 5);
      ui.num.eeg_xmin   = uijspinner ('Parent', ui.lay.plotcfg, 'Value', -60, 'StateChangedCallback', @app.updateEEGLims,    'Format', '.0');
      ui.num.eeg_ymin   = uijspinner ('Parent', ui.lay.plotcfg, 'Value',-1.5, 'StateChangedCallback', @app.updateEEGLims,    'Step', 0.1, 'Format', '.0');
      ui.lst.pulso_xmod = uicontrol  ('Parent', ui.lay.plotcfg, 'Value',   1, 'Callback',             @app.selectPulsoXmode, 'Style', 'popupmenu', 'String', {'T0-Px','EEG-time'});
      ui.num.pulso_xmin = uijspinner ('Parent', ui.lay.plotcfg, 'Value',-1.5, 'StateChangedCallback', @app.updatePulsoLims,  'Step', 0.1, 'Format', '.0');
      ui.num.pulso_ymin = uijspinner ('Parent', ui.lay.plotcfg, 'Value', -30, 'StateChangedCallback', @app.updatePulsoLims);
      ui.num.pulso_cmin = uijspinner ('Parent', ui.lay.plotcfg, 'Value', -12, 'StateChangedCallback', @app.updatePulsoLims);
      ui.num.pulso_sm   = uijspinner ('Parent', ui.lay.plotcfg, 'Value',   7, 'StateChangedCallback', @app.updatePulsoSmooth,'Step', 2);
      ui.num.spks_xmin  = uijspinner ('Parent', ui.lay.plotcfg, 'Value', -50, 'StateChangedCallback', @app.updateSpkLims);
      ui.num.spks_ymin  = uijspinner ('Parent', ui.lay.plotcfg, 'Value', -24, 'StateChangedCallback', @app.updateSpkLims);

                          uix.Empty  ('Parent', ui.lay.plotcfg);
      ui.num.eeg_xmax   = uijspinner ('Parent', ui.lay.plotcfg, 'Value',  60, 'StateChangedCallback', @app.updateEEGLims,    'Format', '.0');
      ui.num.eeg_ymax   = uijspinner ('Parent', ui.lay.plotcfg, 'Value', 1.5, 'StateChangedCallback', @app.updateEEGLims,    'Step', 0.1, 'Format', '.0');
                          uix.Empty  ('Parent', ui.lay.plotcfg);
      ui.num.pulso_xmax = uijspinner ('Parent', ui.lay.plotcfg, 'Value',   3, 'StateChangedCallback', @app.updatePulsoLims,  'Step', 0.1, 'Format', '.0');
      ui.num.pulso_ymax = uijspinner ('Parent', ui.lay.plotcfg, 'Value', 100, 'StateChangedCallback', @app.updatePulsoLims);
      ui.num.pulso_cmax = uijspinner ('Parent', ui.lay.plotcfg, 'Value',  12, 'StateChangedCallback', @app.updatePulsoLims);
      ui.lbl.pulso_bsub = uicontrol  ('Parent', ui.lay.plotcfg, 'Style', 'text', 'String', 'Baseline sub:', 'HorizontalAlignment', 'right');
      ui.num.spks_xmax  = uijspinner ('Parent', ui.lay.plotcfg, 'Value', 100, 'StateChangedCallback', @app.updateSpkLims);
      ui.num.spks_ymax  = uijspinner ('Parent', ui.lay.plotcfg, 'Value',  24, 'StateChangedCallback', @app.updateSpkLims);

                            uix.Empty('Parent', ui.lay.plotcfg);
      ui.btn.eeg_xleft    = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2190'), 'Callback', {@app.updateEEGLims,   "eegleft"},   'Tooltip', 'Shift left');
      ui.btn.eeg_ydown    = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2296'), 'Callback', {@app.updateEEGLims,   "eegyout"},   'Tooltip', 'Zoom out');
                            uix.Empty('Parent', ui.lay.plotcfg);
      ui.btn.pulso_xin    = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', '><',              'Callback', {@app.updatePulsoLims, "pulsoxout"}, 'Tooltip', 'X-axis Zoom out');
      ui.btn.pulso_ydown  = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2193'), 'Callback', {@app.updatePulsoLims, "pulsodown"}, 'Tooltip', 'Shift down');
      ui.btn.pulso_cin    = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', '><'             , 'Callback', {@app.updatePulsoLims, "pulsocin"},  'Tooltip', 'Contract Color Range');
      ui.chk.pulso_bsub   = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'checkbox',    'Value',  1,                'Callback',  @app.togglePulsoBaseline);
      ui.btn.spks_xleft   = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2190'), 'Callback', {@app.updateSpkLims,   "spksleft"},  'Tooltip', 'Shift left');
      ui.btn.spks_ydown   = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2296'), 'Callback', {@app.updateSpkLims,   "spksyout"},  'Tooltip', 'Zoom out');

                            uix.Empty('Parent', ui.lay.plotcfg);
      ui.btn.eeg_xright   = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2192'), 'Callback', {@app.updateEEGLims,   "eegright"},  'Tooltip', 'Shift right');
      ui.btn.eeg_yup      = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2295'), 'Callback', {@app.updateEEGLims,   "eegyin"},    'Tooltip', 'Zoom in');
                            uix.Empty('Parent', ui.lay.plotcfg);
      ui.btn.pulso_xout   = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', '<>',              'Callback', {@app.updatePulsoLims, "pulsoxin"},  'Tooltip', 'X-axis Zoom in');
      ui.btn.pulso_yup    = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2191'), 'Callback', {@app.updatePulsoLims, "pulsoup"},   'Tooltip', 'Shift up');
      ui.btn.pulso_cout   = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', '<>'             , 'Callback', {@app.updatePulsoLims, "pulsocout"}, 'Tooltip', 'Expand Color Range');
                            uix.Empty('Parent', ui.lay.plotcfg);
      ui.btn.spks_xright  = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2192'), 'Callback', {@app.updateSpkLims,   "spksright"}, 'Tooltip', 'Shift right');
      ui.btn.spks_yup     = uicontrol('Parent', ui.lay.plotcfg, 'Style', 'pushbutton', 'String', sprintf('\x2295'), 'Callback', {@app.updateSpkLims,   "spksyin"},   'Tooltip', 'Zoom in');                                

      ui.lay.plotcfg.Widths  = [100 -1 -1 22 22];
      ui.lay.plotcfg.Heights = 22*ones(1,10);
    
      warning on
     
    end

    %%
    function initUISummary(app)
      ui = app.ui;

      % Main EEG plot layout
      ui.lay.sum_vbox    = uix.VBox ('Parent', ui.tab.main_sum,    'Spacing',  7, 'Padding', 10);
      ui.lay.sum_header  = uix.HBox ('Parent', ui.lay.sum_vbox,    'Spacing',  5, 'Padding',  0);
      ui.table.summary   = uitable  ('Parent', ui.lay.sum_vbox);
      ui.lay.sum_vbox.Heights = [22 -1];

      % Layout Header toolstrip
      ui.lst.sum_mouse   = uicontrol('Parent', ui.lay.sum_header, 'Style', 'popupmenu',  'String', {'[subject]'}, 'Value', 1, 'Callback', @app.getSummary, 'Enable', 'off');
      ui.lst.sum_mode    = uicontrol('Parent', ui.lay.sum_header, 'Style', 'popupmenu',  'String', {'RP Type','RP Time'}, 'Value', 1, 'Callback', @app.getSummary, 'Enable', 'off');
      ui.lst.sum_scorer  = uicontrol('Parent', ui.lay.sum_header, 'Style', 'popupmenu',  'String', {'[scorer]'}, 'Value', 1, 'Callback', @app.getSummary, 'Enable', 'off');
                           uix.Empty('Parent', ui.lay.sum_header);
      ui.btn.sum_export  = uicontrol('Parent', ui.lay.sum_header, 'Style', 'pushbutton', 'String', 'Export to Excel', 'Callback', @app.exportSummary);
      ui.lay.sum_header.Widths = [200 150 70 -1 100];
      
    end

    %%
    function initUIPlots(app)
      ui = app.ui;

      % Main EEG plot layout
      ui.lay.eeg_vbox    = uix.VBox       ('Parent', ui.tab.main_eeg,    'Spacing',  5, 'Padding', 10);
      ui.lay.eeg_header  = uix.HBox       ('Parent', ui.lay.eeg_vbox,    'Spacing',  5, 'Padding',  0);
      ui.lay.eeg_scroll  = uix.ScrollingPanel ('Parent', ui.lay.eeg_vbox, 'Padding', 0);
      ui.lay.eeg_vbox2   = uix.VBox       ('Parent', ui.lay.eeg_scroll,   'Spacing',  0, 'Padding',  0);
      ui.lay.eeg_hflex   = uix.HBoxFlex   ('Parent', ui.lay.eeg_vbox2,   'Spacing',  5, 'Padding',  0);
                           uix.Empty      ('Parent', ui.lay.eeg_vbox);
      ui.lay.eeg_vbox.Heights = [22 -1 0];
      
      % Layout Header toolstrip
      ui.lay.eeg_grp     = uix.HBox ('Parent', ui.lay.eeg_header, 'Spacing', 0, 'Padding', 0);
      ui.lst.szid        = uicontrol('Parent', ui.lay.eeg_grp, 'Style', 'popupmenu',  'String', {'[szid]'}, 'Enable', 'off', 'Callback', @app.loadExcelSeizure);
      ui.lbl.eeg_grp     = uicontrol('Parent', ui.lay.eeg_grp, 'Style', 'text',       'String', 'EEG Group: ', 'FontWeight','bold', 'FontSize', 8);      
      ui.lst.eeg_grp     = uicontrol('Parent', ui.lay.eeg_grp, 'Style', 'popupmenu',  'String', {'All','Earliest 12','----'}, 'Value', 1, 'Callback', @app.selectEEGGroup, 'Enable', 'off');
                           uix.Empty('Parent', ui.lay.eeg_grp);
      ui.btn.plotspks    = uicontrol('Parent', ui.lay.eeg_grp, 'Style', 'pushbutton', 'String', 'Update Spikes', 'BackgroundColor', 'w', 'Callback', @app.refreshSpikes);
      ui.lay.eeg_grp.Widths = [250 75 100 -1 100];
      
      % Layout plots
      ui.pan.eeg         = uipanel ('Parent', ui.lay.eeg_hflex, 'Title', 'Bandpassed EEG (mV)', 'FontSize', 9, 'FontWeight', 'bold');
      ui.lay.main_pulso  = uix.HBox('Parent', ui.lay.eeg_hflex, 'Spacing', 0, 'Padding', 0);
      ui.lay.main_spikes = uix.HBox('Parent', ui.lay.eeg_hflex, 'Spacing', 0, 'Padding', 0);
      ui.lay.eeg_hflex.Widths = [-3 -5 0];

      ui.pan.pulso_p   = uipanel ('Parent', ui.lay.main_pulso,  'Title', 'Pulsogram (++) [X0 = mean(Px)]', 'FontSize', 9, 'FontWeight', 'bold');
      ui.pan.pulso_n   = uipanel ('Parent', ui.lay.main_pulso,  'Title', 'Pulsogram (--) [X0 = mean(Px)]', 'FontSize', 9, 'FontWeight', 'bold');
      ui.pan.spikes_p  = uipanel ('Parent', ui.lay.main_spikes, 'Title', 'Spikes (++)', 'FontSize', 9, 'FontWeight', 'bold');
      ui.pan.spikes_n  = uipanel ('Parent', ui.lay.main_spikes, 'Title', 'Spikes (--)', 'FontSize', 9, 'FontWeight', 'bold');

      ui.sz1 = structobj(struct());      
      ui.sz1.lay.eeg_vbox    = ui.lay.eeg_vbox;
      ui.sz1.lay.eeg_vbox2   = ui.lay.eeg_vbox2;
      ui.sz1.lay.eeg_scroll  = ui.lay.eeg_scroll;
      ui.sz1.btn.plotspks    = ui.btn.plotspks;
      ui.sz1.tiles.eeg       = tiledlayout(ui.pan.eeg,      "vertical", 'TileSpacing', 'none', 'Padding','none');
      ui.sz1.tiles.pulso{1}  = tiledlayout(ui.pan.pulso_p,  "vertical", 'TileSpacing', 'none', 'Padding','none');
      ui.sz1.tiles.pulso{2}  = tiledlayout(ui.pan.pulso_n,  "vertical", 'TileSpacing', 'none', 'Padding','none');
      ui.sz1.tiles.spikes{1} = tiledlayout(ui.pan.spikes_p, 4, 3, 'TileSpacing', 'none', 'Padding','none');
      ui.sz1.tiles.spikes{2} = tiledlayout(ui.pan.spikes_n, 4, 3, 'TileSpacing', 'none', 'Padding','none');

      ui.sz1.ax.eeg      = matlab.graphics.axis.Axes.empty();
      ui.sz1.ax.pulso    = matlab.graphics.axis.Axes.empty();
      ui.sz1.plot.eeg    = matlab.graphics.chart.primitive.Line.empty();
      ui.sz1.plot.spks   = matlab.graphics.chart.primitive.Line.empty();
      ui.sz1.plot.avgspk = matlab.graphics.chart.primitive.Line.empty();
      ui.sz1.img.pulso   = matlab.graphics.primitive.Image.empty();

    end

    %%
    function initUImzPlots(app)
      ui = app.ui;

      % Main EEG plot layout
      ui.lay.mzeeg_vbox    = uix.VBox       ('Parent', ui.tab.main_mzeeg,    'Spacing',  7, 'Padding', 10);
      ui.lay.mzeeg_header  = uix.HBox       ('Parent', ui.lay.mzeeg_vbox,    'Spacing',  5, 'Padding',  0);
      ui.lay.mzeeg_scroll  = uix.ScrollingPanel ('Parent', ui.lay.mzeeg_vbox, 'Padding', 0);
      ui.lay.mzeeg_vbox2   = uix.VBox       ('Parent', ui.lay.mzeeg_scroll,   'Spacing',  0, 'Padding',  0);
      ui.lay.mzeeg_hflex   = uix.HBoxFlex   ('Parent', ui.lay.mzeeg_vbox2,   'Spacing',  5, 'Padding',  0);
                             uix.Empty      ('Parent', ui.lay.mzeeg_vbox);
      ui.lay.mzeeg_vbox.Heights = [22 -1 0];
      
      % Layout Header toolstrip
      ui.lst.mzsbj      = uicontrol('Parent', ui.lay.mzeeg_header, 'Style', 'popupmenu',  'String', {'[subject]'}, 'Value', 1, 'Callback', @app.loadMZSubject, 'Enable', 'off');
      ui.lst.mzchannel  = uicontrol('Parent', ui.lay.mzeeg_header, 'Style', 'popupmenu',  'String', {'[channel]'}, 'Value', 1, 'Callback', @app.loadMZChannel, 'Enable', 'off');
      ui.btn.mzloadsz   = uicontrol('Parent', ui.lay.mzeeg_header, 'Style', 'pushbutton', 'String', 'Load more Seizures', 'Callback', @app.loadMZSeizures, 'Enable', 'off');
                          uix.Empty('Parent', ui.lay.mzeeg_header);
      ui.btn.mzplotspks = uicontrol('Parent', ui.lay.mzeeg_header, 'Style', 'pushbutton', 'String', 'Update Spikes', 'BackgroundColor', 'w', 'Callback', @app.refreshSpikes);
      ui.lay.mzeeg_header.Widths = [150 100 150 -1 100];
      
      % Layout plots
      ui.pan.mzeeg     = uipanel ('Parent', ui.lay.mzeeg_hflex, 'Title', 'Bandpassed EEG (mV)', 'FontSize', 9, 'FontWeight', 'bold');
      ui.lay.mz_pulso  = uix.HBox('Parent', ui.lay.mzeeg_hflex, 'Spacing', 0, 'Padding', 0);
      ui.lay.mz_spikes = uix.HBox('Parent', ui.lay.mzeeg_hflex, 'Spacing', 0, 'Padding', 0);
      ui.lay.mzeeg_hflex.Widths = [-3 -5 0];

      ui.pan.mzpulso_p   = uipanel ('Parent', ui.lay.mz_pulso,  'Title', 'Pulsogram (++) [X0 = mean(Px)]', 'FontSize', 9, 'FontWeight', 'bold');
      ui.pan.mzpulso_n   = uipanel ('Parent', ui.lay.mz_pulso,  'Title', 'Pulsogram (--) [X0 = mean(Px)]', 'FontSize', 9, 'FontWeight', 'bold');
      ui.pan.mzspikes_p  = uipanel ('Parent', ui.lay.mz_spikes, 'Title', 'Spikes (++)', 'FontSize', 9, 'FontWeight', 'bold');
      ui.pan.mzspikes_n  = uipanel ('Parent', ui.lay.mz_spikes, 'Title', 'Spikes (--)', 'FontSize', 9, 'FontWeight', 'bold');

      ui.mz = structobj(struct());
      ui.mz.lay.eeg_vbox    = ui.lay.mzeeg_vbox;
      ui.mz.lay.eeg_vbox2   = ui.lay.mzeeg_vbox2;
      ui.mz.lay.eeg_scroll  = ui.lay.mzeeg_scroll;
      ui.mz.btn.plotspks    = ui.btn.mzplotspks;
      ui.mz.tiles.eeg       = tiledlayout(ui.pan.mzeeg,      "vertical", 'TileSpacing', 'none', 'Padding','none');
      ui.mz.tiles.pulso{1}  = tiledlayout(ui.pan.mzpulso_p,  "vertical", 'TileSpacing', 'none', 'Padding','none');
      ui.mz.tiles.pulso{2}  = tiledlayout(ui.pan.mzpulso_n,  "vertical", 'TileSpacing', 'none', 'Padding','none');
      ui.mz.tiles.spikes{1} = tiledlayout(ui.pan.mzspikes_p, 4, 3, 'TileSpacing', 'none', 'Padding','none');
      ui.mz.tiles.spikes{2} = tiledlayout(ui.pan.mzspikes_n, 4, 3, 'TileSpacing', 'none', 'Padding','none');

      ui.mz.ax.eeg      = matlab.graphics.axis.Axes.empty();
      ui.mz.ax.pulso    = matlab.graphics.axis.Axes.empty();
      ui.mz.plot.eeg    = matlab.graphics.chart.primitive.Line.empty();
      ui.mz.plot.spks   = matlab.graphics.chart.primitive.Line.empty();
      ui.mz.plot.avgspk = matlab.graphics.chart.primitive.Line.empty();
      ui.mz.img.pulso   = matlab.graphics.primitive.Image.empty();

    end


    %%
    function plot(app)
      if isempty(app.dat), return; end

      % clear spikes
      delete(app.ui.sz1.tiles.spikes{1}.Children);
      delete(app.ui.sz1.tiles.spikes{2}.Children);

      app.plotEEG   (app.ui.sz1, app.dat);
      app.plotPulso (app.ui.sz1, app.dat, 1);
      app.plotPulso (app.ui.sz1, app.dat, 2);
      app.setActivePlots("sz1");

      app.updatePlotHeight();
      app.updateEEGLims();
      app.updatePulsoLims();
      app.updateMarkers();

    end

    function plotMZ(app)
      if isempty(app.mzdat), return; end

      % clear spikes
      delete(app.ui.mz.tiles.spikes{1}.Children);
      delete(app.ui.mz.tiles.spikes{2}.Children);

      app.plotEEG   (app.ui.mz, app.mzdat);
      app.plotPulso (app.ui.mz, app.mzdat, 1);
      app.plotPulso (app.ui.mz, app.mzdat, 2);
      app.setActivePlots("mz");

      app.updatePlotHeight();
      app.updateEEGLims();
      app.updatePulsoLims();
      app.updateMarkers();

    end

  end

  methods (Access=protected)
    

    %%
    function setUIDefaults(app, eegdat)
      if isempty(eegdat), return; end
      switch eegdat.DataType
        case "szmat"
          app.setUIDefaults_SZMAT(eegdat);
        case "seegmat"
          app.setUIDefaults_SEEG(eegdat);
        case {"mzeeg_seegmat", "mzeeg_szmat"}
          app.setUIDefaults_MZEEG(eegdat);
      end      
    end
    
    function setUIDefaults_SZMAT(app, eegdat)

      % Tidy up
      app.ui.lbl.ident.String   = eegdat.SeizureID;
      app.ui.lst.commsig.Value  = 2;
      app.ui.num.eeg_xmin.Value = eegdat.DivergentPoint__sec - 15;
      app.ui.num.eeg_xmax.Value = eegdat.EndTime__sec + 10;
      
      % Set up eeg groups button
      app.ui.lst.eeg_grp.String(4:end) = [];
      app.ui.lst.eeg_grp.Value         = 1;
      app.ui.lst.eeg_grp.UserData      = []; 
      app.ui.lst.eeg_grp.Enable        = 'off';
      
      app.ui.lbl.reflbl.String   = sprintf('T0 = %.1fs (behavior onset)', eegdat.T0__sec);
      app.ui.lbl.reflbl.UserData = eegdat.T0__sec;
      
      app.initMarkersTable(eegdat.chlabel, ...
        eegdat.DivergentPoint__sec-300, ...
        eegdat.DivergentPoint__sec, ...
        eegdat.ParoxysmalStart__sec, ...
        eegdat.EndTime__sec, ...
        "~");

    end
    
    function setUIDefaults_SEEG(app, eegdat)
      
      % Tidy up
      app.ui.lbl.ident.String   = eegdat.SeizureID;
      app.ui.lst.commsig.Value  = 1;
      app.ui.num.eeg_xmin.Value = eegdat.DivergentPoint__sec - 30;
      app.ui.num.eeg_xmax.Value = eegdat.EndTime__sec + 10;
      
      % Set up eeg groups button
      old_eeg_grp = app.ui.lst.eeg_grp.String{app.ui.lst.eeg_grp.Value};
      eeglabels = cellfun(@(x) sprintf('%s (%d)',extractBefore(x(1)+"0",digitsPattern(1)),numel(x)), eegdat.chlabel_grp, 'UniformOutput', false);
      app.ui.lst.eeg_grp.String   = [app.ui.lst.eeg_grp.String(1:3); eeglabels'];
      app.ui.lst.eeg_grp.UserData = eegdat.eeggrp_ind;  
      [~,old_eeg_idx] = ismember(old_eeg_grp, app.ui.lst.eeg_grp.String);
      if old_eeg_idx > 0
        app.ui.lst.eeg_grp.Value = old_eeg_idx;
      end
      app.ui.lst.eeg_grp.Enable  = 'on';
      eegselect = app.ui.lst.eeg_grp.String{app.ui.lst.eeg_grp.Value};
      if strcmp(eegselect,'All')
        app.ui.lst.eeg_grp.Value = 2;
      end
      app.selectEEGGroup(app.ui.lst.eeg_grp, []);

      app.ui.lbl.reflbl.String   = sprintf('T0 = %.1fs (clinical onset)', eegdat.T0__sec);
      app.ui.lbl.reflbl.UserData = eegdat.T0__sec;

      app.initMarkersTable(eegdat.chlabel, ...
        eegdat.DivergentPoint__sec-300, ...
        eegdat.DivergentPoint__sec, ...
        eegdat.ParoxysmalStart__sec, ...
        eegdat.EndTime__sec, ...
        "~");

    end
    
    function setUIDefaults_MZEEG(app, eegdat)

      % Tidy up
      app.ui.lbl.ident.String   = eegdat.SubjectID;
      app.ui.num.eeg_xmin.Value = min([ 0; eegdat.DivergentPoint__sec]) - 15;
      app.ui.num.eeg_xmax.Value = max([30; eegdat.EndTime__sec])        + 10;
      
      % Set up eeg groups button
      app.ui.lst.eeg_grp.String(4:end) = [];
      app.ui.lst.eeg_grp.Value         = 1;
      app.ui.lst.eeg_grp.UserData      = []; 
      app.ui.lst.eeg_grp.Enable        = 'off';
      
      switch eegdat.DataType
        case "mzeeg_szmat"
          app.ui.lbl.reflbl.String = 'T0 = (behavior onset)';
        case "mzeeg_seeg"
          app.ui.lbl.reflbl.String = 'T0 = (clinical onset)';
        otherwise
          app.ui.lbl.reflbl.String = 'T0 = ()';
      end
     
      app.ui.lbl.reflbl.UserData = 0;
      
      app.initMarkersTable(eegdat.szlabel, ...
        eegdat.DivergentPoint__sec-300, ...
        eegdat.DivergentPoint__sec, ...
        eegdat.ParoxysmalStart__sec, ...
        eegdat.EndTime__sec, ...
        "~");

    end    


    %%
    function eegdat = removeCommonSignal(app, cfg, eegdat)

      rmcfg = struct();   % this can be used to set up non-default configurations
      % rmcfg.ExcludeMAD = 2; %cfg.threshold * 10;
      minSzT = min(app.ui.table.markers.UserData(:,2)) - 30;
      maxSzT = max(app.ui.table.markers.UserData(:,4)) + 30;
      rmcfg.SampleWeights = ones(size(eegdat.eeg_timestamps));
      rmcfg.SampleWeights(eegdat.eeg_timestamps > minSzT & eegdat.eeg_timestamps < maxSzT) = 100;

      % Identify channels used to determine common signals
      switch cfg.commonsig
        case "Ch1-4"
          rmcfg.SignalChans = 1:4;

        case "All"

        case "Sz"
          rmcfg.SignalChans = find(~cellfun(@isempty,app.ui.table.markers.Data(:,1)));

        case "PC1"
          rmcfg.PC1Only = true;
          
        otherwise   % case "none"
          eegdat.data    = eegdat.org_data;
          eegdat.chlabel = eegdat.org_chlabel;
          eegdat.rmcommonsig = false;
          return;
      end

      % Remove common sig
      [cleandat, rmoutput] = sunlab.eeg.remove_common_signal(eegdat.org_data, rmcfg);
      eegdat.data    = [cleandat; rmoutput.CommonSig];
      eegdat.chlabel = [eegdat.org_chlabel, "~"];
      eegdat.rmcommonsig = true;

    end

    %%
    function plotEEG(app, pgrp, eegdat)

      % commsig  = size(eegdat.data,1) - size(eegdat.org_data,1);
      nplots   = numel(eegdat.eeg_select);
      chlabels = app.ui.table.markers.Data(:,2);

      delete(pgrp.tiles.eeg.Children);
      pgrp.ax.eeg = matlab.graphics.axis.Axes.empty();

      for ii = 1:nplots

          pgrp.ax.eeg(ii) = nexttile(pgrp.tiles.eeg);
          ax = pgrp.ax.eeg(ii);

          eegid = eegdat.eeg_select(ii);
          app.addEEGContextMenus(ax, eegid); 

          hold(ax,'on')
          if iscell(eegdat.eeg_timestamps)
            pgrp.plot.eeg(ii) = plot(ax, eegdat.eeg_timestamps{eegid}, 1e3*eegdat.smoothdata{eegid});
            if all(isnan(eegdat.smoothdata{eegid}))
              set(ax, 'Color', [0.7 0.7 0.7])
              text(ax, 0, 0, 'Seizure EEG not loaded', 'VerticalAlignment', 'bottom', 'BackgroundColor', 'w')
            end
          else
            % app.ui.plot.eeg(ii) = plot(ax, eegdat.eeg_timestamps, 1e3*eegdat.data(eegid, :));
            pgrp.plot.eeg(ii) = plot(ax, eegdat.eeg_timestamps, 1e3*eegdat.smoothdata(eegid, :));
          end
          plot(ax, 0, 0, 'm*');

          pgrp.markers.segline(ii,3,1) = line(ax, nan(1,2), nan(1,2), 'LineWidth', 5, 'Color', [app.ui.cmap.segline(1,:) 0.5]);
          pgrp.markers.segline(ii,3,2) = line(ax, nan(1,2), nan(1,2), 'LineWidth', 5, 'Color', [app.ui.cmap.segline(2,:) 0.5]);
          pgrp.markers.segline(ii,3,3) = line(ax, nan(1,2), nan(1,2), 'LineWidth', 5, 'Color', [app.ui.cmap.segline(3,:) 0.5]);
          pgrp.markers.xline  (ii,3,:) = xline(ax, [nan nan nan], 'Color', [0 0 0 0.5]);

          yline(ax,1e3*[eegdat.pulso{1}.threshold(eegid) -eegdat.pulso{2}.threshold(eegid)],'k-')
          box(ax,'off');
          ylabel(ax,chlabels{eegid},'FontWeight','bold','interpreter','none')
          ax.XAxis.Exponent = 0;

          
          if ii ~= nplots || eegdat.rmcommonsig
            set(ax, 'XTickLabel', {});
          end          
      end

      % Draw common mode signal
      if eegdat.rmcommonsig

          pgrp.ax.eeg(nplots+1) = nexttile(pgrp.tiles.eeg);
          ax = pgrp.ax.eeg(nplots+1);

          eegid = size(eegdat.data,1);

          hold(ax,'on')
          if iscell(eegdat.eeg_timestamps)
            pgrp.plot.eeg(nplots+1) = plot(ax, eegdat.eeg_timestamps{eegid}, 1e3*eegdat.data{eegid}, 'Color', [0.8 0.8 0.8]);
          else
            pgrp.plot.eeg(nplots+1) = plot(ax, eegdat.eeg_timestamps, 1e3*eegdat.data(eegid, :), 'Color', [0.8 0.8 0.8]);
          end

          box(ax,'off');
          ylabel(ax,'~','FontWeight','bold','interpreter','none')
          ax.XAxis.Exponent = 0;

      end      

    end

    %%
    function plotPulso(app, pgrp, eegdat, idx)

      % cindex = 'rg';
      xmode = string(app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value});
      if xmode == "T0-Px"
        app.ui.num.pulso_xmin.Enabled = 1;
        app.ui.num.pulso_xmax.Enabled = 1;
      else
        app.ui.num.pulso_xmin.Enabled = 0;
        app.ui.num.pulso_xmax.Enabled = 0;
      end

      nplots = numel(eegdat.eeg_select);
      delete(pgrp.tiles.pulso{idx}.Children);
      app.ui.lst.pulso_xmod.UserData = {};

      % Smoothing window
      smwin = app.ui.num.pulso_sm.Value;
      
      % Update the Pulsogram plot based on the new data
      pulso = eegdat.pulso{idx};
      for ii = 1:nplots

        pgrp.ax.pulso(ii,idx) = nexttile(pgrp.tiles.pulso{idx});
        ax = pgrp.ax.pulso(ii,idx);
        eegid = eegdat.eeg_select(ii);

        P = pulso.psnip{eegid}./pulso.mad(eegid);
        if iscell(pulso.pulseT__ms)
          pulseT__ms = pulso.pulseT__ms{eegid};
        else
          pulseT__ms = pulso.pulseT__ms;
        end
        if xmode == "T0-Px"
          nn = 1:size(pulso.psnip{eegid}, 2);
          Ps = smoothdata(P,2,'movmean',smwin);
        else
          if iscell(eegdat.eeg_timestamps)
            nn = eegdat.eeg_timestamps{eegid}(1):0.05:eegdat.eeg_timestamps{eegid}(end);
          else
            nn = eegdat.eeg_timestamps(1):0.05:eegdat.eeg_timestamps(end);
          end
          P  = interp2(pulso.pulseOn__sec{eegid}, pulseT__ms(:), P, nn, pulseT__ms(:));
          Ps = smoothdata(P,2,'movmean', smwin);
        end

        hold(ax,'on')
        
        pgrp.img.pulso(ii,idx) = imagesc(ax, nn, pulseT__ms, Ps);
        pgrp.img.pulso(ii,idx).UserData = struct('src',P,'smoothed',Ps);
        app.addPulsoContextMenus(pgrp.img.pulso(ii,idx), eegid, idx);   

        pgrp.img.pulso0(ii,idx) = plot(ax, 0, 0, 'm*');

        pgrp.markers.segline(ii,idx,1) = line(ax, nan(1,2), nan(1,2), 'LineWidth', 5, 'Color', [app.ui.cmap.segline(1,:) 0.8]);
        pgrp.markers.segline(ii,idx,2) = line(ax, nan(1,2), nan(1,2), 'LineWidth', 5, 'Color', [app.ui.cmap.segline(2,:) 0.8]);
        pgrp.markers.segline(ii,idx,3) = line(ax, nan(1,2), nan(1,2), 'LineWidth', 5, 'Color', [app.ui.cmap.segline(3,:) 0.8]);
        pgrp.markers.xline  (ii,idx,:) = xline(ax, [nan nan nan], 'Color', 'k');
        
        pgrp.markers.rbtype(ii,idx) = text(0,1, ...
          [' ',app.ui.table.markers.Data{eegid,1}], ...
          'FOntSize', 14, 'FontWeight', 'bold', ...
          'Color', 'y', 'BackgroundColor', [0 0 0 0.3], ...
          'VerticalAlignment','top','Units','normalized', ...
          'UserData', ii, 'ButtonDownFcn', @app.toggleRbType);
        
        axis(ax, 'xy');
        set(ax,'Color','k');
        colormap(ax, inferno(256));
        ax.XAxis.Exponent = 0;
        ax.UserData = struct('xscale',1);
        
      end      


      % Draw common mode signal
      if eegdat.rmcommonsig

        pgrp.ax.pulso(nplots+1,idx) = nexttile(pgrp.tiles.pulso{idx});
        ax = pgrp.ax.pulso(nplots+1,idx);
        eegid = size(eegdat.data,1);

        P = pulso.psnip{eegid}./pulso.mad(eegid)/2;
        if iscell(pulso.pulseT__ms)
          pulseT__ms = pulso.pulseT__ms{eegid};
        else
          pulseT__ms = pulso.pulseT__ms;
        end
        if xmode == "T0-Px"
          nn = 1:size(pulso.psnip{eegid}, 2);
          Ps = smoothdata(P,2,'movmean',smwin);
        else
          if iscell(eegdat.eeg_timestamps)
            nn = eegdat.eeg_timestamps{eegid}(1):0.05:eegdat.eeg_timestamps{eegid}(end);
          else
            nn = eegdat.eeg_timestamps(1):0.05:eegdat.eeg_timestamps(end);
          end
          P  = interp2(pulso.pulseOn__sec{eegid}, pulseT__ms(:), P, nn, pulseT__ms(:));
          Ps = smoothdata(P,2,'movmean', smwin);
        end
        
        hold(ax,'on')
        pgrp.img.pulso(nplots+1,idx) = imagesc(ax, nn, pulseT__ms, Ps);
        pgrp.img.pulso(nplots+1,idx).UserData = struct('src',P,'smoothed',Ps);
        
        axis(ax, 'xy');
        set(ax,'Color','k');
        colormap(ax, gray(256));
        ax.XAxis.Exponent = 0;
        ax.UserData = struct('xscale',1);

      end

      pgrp.img.pulso((nplots+eegdat.rmcommonsig+1):end,:) = [];
      % drawnow();
      % linkaxes(tiles.Children, 'y')

    end

    
    %%
    function plotSpikes(app, pgrp, eegdat, idx)

      commsig = size(eegdat.data,1) - size(eegdat.org_data,1);
      nchan = numel(eegdat.eeg_select);
      delete(pgrp.tiles.spikes{idx}.Children);
      pgrp.tiles.spikes{idx}.GridSize = [nchan+commsig 3];

      % Update the Pulsogram plot based on the new data
      pulso = eegdat.pulso{idx};
      threshold = pulso.threshold * sign(1.5-idx);
      for ii = 1:nchan

        for xx = 1:3

          ax(ii,xx) = nexttile(pgrp.tiles.spikes{idx});
          hold(ax(ii,xx),'on')
          if xx == 1
            lcolor = 'k';
          else
            lcolor = app.ui.cmap.segline(xx,:);
          end

          if iscell(pulso.pulseT__ms)
            eegid = app.active_dat.eeg_select(ii);
            pulseT__ms = pulso.pulseT__ms{eegid};
          else
            pulseT__ms = pulso.pulseT__ms;
          end
            
          pgrp.plot.spks  (ii,xx,idx) = plot(ax(ii,xx), pulseT__ms, nan(size(pulseT__ms)), 'Color', [0.7 0.7 0.7 0.02]);
          pgrp.plot.avgspk(ii,xx,idx) = plot(ax(ii,xx), pulseT__ms, nan(size(pulseT__ms)), 'LineWidth', 2, 'Color', lcolor);

          xline(ax(ii,xx),0,'k:')
          yline(ax(ii,xx),threshold,'k:')

          if xx ~= 1
            set(ax(ii,xx), 'YTickLabel', {});
          end
          if ii ~= nchan
            set(ax(ii,xx), 'XTickLabel', {});
          end
          
        end        
        
      end      


      % Draw common mode signal
      if commsig

        for xx = 1:3
          ax(ii,xx) = nexttile(pgrp.tiles.spikes{idx});
          axis(ax(ii,xx),'off')          
        end      

      end


      % drawnow();
      % linkaxes(tiles.Children)      
    end


    %%
    function updateEEGLims(app, src, evt, cmd, vals)
      
      if isempty(app.active_dat), return; end

      xmode = string(app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value});

      % Load current limits
      eeg_xlim   = [app.ui.num.eeg_xmin.Value    app.ui.num.eeg_xmax.Value];
      eeg_ylim   = [app.ui.num.eeg_ymin.Value    app.ui.num.eeg_ymax.Value];

      % Process commands
      if exist('cmd','var')
        switch cmd
          case "pulsoxlim"
            eeg_xlim = vals;
            app.ui.num.eeg_xmin.Value = eeg_xlim(1);
            app.ui.num.eeg_xmax.Value = eeg_xlim(2);
          case "eegleft"
            eeg_xlim = eeg_xlim - 2;
            app.ui.num.eeg_xmin.Value = eeg_xlim(1);
            app.ui.num.eeg_xmax.Value = eeg_xlim(2);
          case "eegright"
            eeg_xlim = eeg_xlim + 2;
            app.ui.num.eeg_xmin.Value = eeg_xlim(1);
            app.ui.num.eeg_xmax.Value = eeg_xlim(2);
          case "eegyout"
            eeg_ylim = eeg_ylim + 0.2*[-1 1];
            app.ui.num.eeg_ymin.Value = eeg_ylim(1);
            app.ui.num.eeg_ymax.Value = eeg_ylim(2);
          case "eegyin"
            eeg_ylim = eeg_ylim - 0.2*[-1 1];
            if eeg_ylim(2) > eeg_ylim(1)
              app.ui.num.eeg_ymin.Value = eeg_ylim(1);
              app.ui.num.eeg_ymax.Value = eeg_ylim(2);  
            else
              eeg_ylim = [app.ui.num.eeg_ymin.Value app.ui.num.eeg_ymax.Value];            
            end
        end
      end

      if ~isempty(app.active_plots.ax.eeg)
        xlim(app.active_plots.ax.eeg, eeg_xlim);
        ylim(app.active_plots.ax.eeg, eeg_ylim);
      end

      if xmode == "EEG-time" 
        if ~exist('cmd','var') || (exist('cmd','var') && cmd ~= "pulsoxlim")
          app.updatePulsoLims([],[],'eegxlim',eeg_xlim)
        end
      end

      % Marker poitions
      mobj  = app.active_plots.markers;
      for channel = 1:numel(app.active_dat.eeg_select)
        mobj.segline(channel,3,1).YData = 0.95*eeg_ylim(2)*[1 1];
        mobj.segline(channel,3,2).YData = 0.95*eeg_ylim(2)*[1 1];
        mobj.segline(channel,3,3).YData = 0.95*eeg_ylim(2)*[1 1];
      end

    end
    
    %%
    function updatePulsoLims(app, src, evt, cmd, vals)
      
      if isempty(app.active_dat), return; end

      % Load current limits
      xmode = string(app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value});
      if xmode == "T0-Px"
        pulso_xlim = [app.ui.num.pulso_xmin.Value  app.ui.num.pulso_xmax.Value];
      else
        pulso_xlim = [app.ui.num.eeg_xmin.Value  app.ui.num.eeg_xmax.Value];
      end
      pulso_ylim = [app.ui.num.pulso_ymin.Value  app.ui.num.pulso_ymax.Value];
      pulso_clim = [app.ui.num.pulso_cmin.Value  app.ui.num.pulso_cmax.Value];

      % Process commands
      if exist('cmd','var')
        switch cmd
          case "eegxlim"
            pulso_xlim = vals;
          case "pulsoleft"
            if xmode == "T0-Px"
              pulso_xlim = pulso_xlim - 0.2;
              app.ui.num.pulso_xmin.Value = pulso_xlim(1);
              app.ui.num.pulso_xmax.Value = pulso_xlim(2);
            else
              pulso_xlim = pulso_xlim - 2;
            end
          case "pulsoright"
            if xmode == "T0-Px"
              pulso_xlim = pulso_xlim + 0.2;
              app.ui.num.pulso_xmin.Value = pulso_xlim(1);
              app.ui.num.pulso_xmax.Value = pulso_xlim(2);
            else
              pulso_xlim = pulso_xlim + 2;
            end
          case "pulsoxin"
            if xmode == "T0-Px"
              pulso_xlim = pulso_xlim - [-0.5 0.5];
              if (pulso_xlim(2) > pulso_xlim(1))
                app.ui.num.pulso_xmin.Value = pulso_xlim(1);
                app.ui.num.pulso_xmax.Value = pulso_xlim(2);
              else
                pulso_xlim = [app.ui.num.pulso_xmin.Value  app.ui.num.pulso_xmax.Value];
              end
            else
              pulso_xlim = pulso_xlim - [-5 5];
            end
          case "pulsoxout"
            if xmode == "T0-Px"
              pulso_xlim = pulso_xlim + [-0.5 0.5];
              app.ui.num.pulso_xmin.Value = pulso_xlim(1);
              app.ui.num.pulso_xmax.Value = pulso_xlim(2);
            else
              pulso_xlim = pulso_xlim + [-5 5];
            end
          case "pulsodown"
            pulso_ylim = pulso_ylim - 5;
            app.ui.num.pulso_ymin.Value = pulso_ylim(1);
            app.ui.num.pulso_ymax.Value = pulso_ylim(2);
          case "pulsoup"
            pulso_ylim = pulso_ylim + 5;
            app.ui.num.pulso_ymin.Value = pulso_ylim(1);
            app.ui.num.pulso_ymax.Value = pulso_ylim(2);
          case "pulsocin"
            pulso_clim = pulso_clim + 3*[1 -1];
            if (pulso_clim(2) > pulso_clim(1))            
              app.ui.num.pulso_cmin.Value = pulso_clim(1);
              app.ui.num.pulso_cmax.Value = pulso_clim(2);
            else
              pulso_clim = [app.ui.num.pulso_cmin.Value  app.ui.num.pulso_cmax.Value];
            end
          case "pulsocout"
            pulso_clim = pulso_clim + 3*[-1 1];
            app.ui.num.pulso_cmin.Value = pulso_clim(1);
            app.ui.num.pulso_cmax.Value = pulso_clim(2);
        end
      end

      if xmode == "EEG-time" &&  exist('cmd','var') && cmd ~= "eegxlim"
        app.updateEEGLims([],[],'pulsoxlim',pulso_xlim);
      end

      tiles = app.active_plots.tiles;
      for pp = 1:2
        if ~isempty(tiles.pulso{pp}.Children)
          ylim(tiles.pulso{pp}.Children, pulso_ylim);
          for ii = 1:numel(tiles.pulso{pp}.Children)
            clim(tiles.pulso{pp}.Children(ii), pulso_clim);
            xscale = tiles.pulso{pp}.Children(ii).UserData.xscale;
            xlim(tiles.pulso{pp}.Children(ii), xscale*pulso_xlim + [0 eps])
          end
        end
      end

      % Marker poitions
      mobj  = app.active_plots.markers;
      for channel = 1:numel(app.active_dat.eeg_select)
        mobj.segline(channel,1,1).YData = pulso_ylim(2)*[1 1];
        mobj.segline(channel,1,2).YData = pulso_ylim(2)*[1 1];
        mobj.segline(channel,1,3).YData = pulso_ylim(2)*[1 1];
        mobj.segline(channel,2,1).YData = pulso_ylim(2)*[1 1];
        mobj.segline(channel,2,2).YData = pulso_ylim(2)*[1 1];
        mobj.segline(channel,2,3).YData = pulso_ylim(2)*[1 1];
      end
      
    end


    %%
    function updatePulsoSmooth(app, ~, ~)

      if isempty(app.active_plots), return; end

      % Smoothing window
      smwin = app.ui.num.pulso_sm.Value;
      
      % Update the Pulsogram plot to new smoothing win
      for ii = 1:numel(app.active_plots.img.pulso)
        if ~isvalid(app.active_plots.img.pulso(ii)), continue; end
        P = app.active_plots.img.pulso(ii).UserData.src;        
        Ps = smoothdata(P,2,'movmean',smwin);
        app.active_plots.img.pulso(ii).UserData.smoothed = Ps;
        app.active_plots.img.pulso(ii).CData = Ps;        
      end      

      % Reapply baseline sub
      app.ui.lst.pulso_xmod.UserData = {};
      app.togglePulsoBaseline();
    end


    %%
    function togglePulsoBaseline(app, ~, ~)
      if isempty(app.active_plots), return; end

      xmode = string(app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value});
      old_pre_idx = app.ui.lst.pulso_xmod.UserData;
      if isempty(old_pre_idx) || numel(old_pre_idx) ~= numel(app.active_plots.img.pulso)
        old_pre_idx = repmat({[0 0]}, [1 numel(app.active_plots.img.pulso)]);  % reset
        app.ui.lst.pulso_xmod.UserData = old_pre_idx;
      end
      
      % Update the Pulsogram plot based on the new data
      for ii = 1:numel(app.active_plots.img.pulso)
        img = app.active_plots.img.pulso(ii);
        if ~ishandle(img), continue; end
        if ~app.ui.chk.pulso_bsub.Value
          img.CData = img.UserData.smoothed;
          app.ui.lst.pulso_xmod.UserData = {};

        elseif ~isempty(img.UserData) && ~isempty(img.UserData.smoothed)
          pre_idx(1) = img.Parent.UserData.pre;
          pre_idx(2) = img.Parent.UserData.endbs;
          if all(~isnan(pre_idx)) && diff(pre_idx) && any(pre_idx ~= old_pre_idx{ii})
            if xmode == "T0-Px"
              xmask = pre_idx(1):pre_idx(2)-1;
            else
              xmask = img.XData >= pre_idx(1) & img.XData < pre_idx(2);
            end
            preP = median(img.UserData.smoothed(:,xmask),2);
            img.CData = img.UserData.smoothed - preP;
            app.ui.lst.pulso_xmod.UserData{ii} = pre_idx;
          end
        end
      end
    end

    %%
    function updateSpkLims(app, src, evt, cmd)
      
      if isempty(app.active_dat), return; end

      % Load current limits
      spks_xlim  = [app.ui.num.spks_xmin.Value   app.ui.num.spks_xmax.Value];
      spks_ylim  = [app.ui.num.spks_ymin.Value   app.ui.num.spks_ymax.Value];
      spks_ylim(1) = min(-eps,spks_ylim(1));
      spks_ylim(2) = max( eps,spks_ylim(2));

      % Process commands
      if exist('cmd','var')
        switch cmd
          case "spksleft"
            spks_xlim = spks_xlim - 5;
            app.ui.num.spks_xmin.Value = spks_xlim(1);
            app.ui.num.spks_xmax.Value = spks_xlim(2);
          case "spksright"
            spks_xlim = spks_xlim + 5;
            app.ui.num.spks_xmin.Value = spks_xlim(1);
            app.ui.num.spks_xmax.Value = spks_xlim(2);
          case "spksyout"
            spks_ylim = spks_ylim + 3*[-1 1];
            app.ui.num.spks_ymin.Value = spks_ylim(1);
            app.ui.num.spks_ymax.Value = spks_ylim(2);
          case "spksyin"
            spks_ylim = spks_ylim - 3*[-1 1];
            spks_ylim(1) = min(-eps,spks_ylim(1));
            spks_ylim(2) = max( eps,spks_ylim(2));
            app.ui.num.spks_ymin.Value = spks_ylim(1);
            app.ui.num.spks_ymax.Value = spks_ylim(2);       
        end
      end
      if ~isempty(app.active_plots.tiles.spikes{1}.Children)
        xlim(app.active_plots.tiles.spikes{1}.Children, spks_xlim);
        ylim(app.active_plots.tiles.spikes{1}.Children, spks_ylim);
      end

      if ~isempty(app.active_plots.tiles.spikes{2}.Children)
        xlim(app.active_plots.tiles.spikes{2}.Children, spks_xlim);
        ylim(app.active_plots.tiles.spikes{2}.Children, spks_ylim);
      end

    end

    %%
    function updateMarkers(app, ~, ~)

      if isempty(app.active_dat), return; end
      if isempty(app.active_plots.img.pulso), return; end

      xmode   = string(app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value});

      % markers
      markers = app.ui.table.markers.UserData(app.active_dat.eeg_select,:);
      rb      = markers(:,2);
      px      = markers(:,3);
      meanRb  = mean(rb(rb~=0));
      meanPx  = max(mean(px(px~=0)), 10);  % HACK: min 10 secs

      if xmode == "T0-Px"
        pulso_xlim = [app.ui.num.pulso_xmin.Value, app.ui.num.pulso_xmax.Value];
      else
        pulso_xlim = [app.ui.num.eeg_xmin.Value, app.ui.num.eeg_xmax.Value];
      end

      if isnan(meanRb), meanRb= 0; end
      if isnan(meanPx), meanPx= 0; end
      
      pulso   = app.active_dat.pulso;
      mobj    = app.active_plots.markers;
      imgobj  = app.active_plots.img;
      for channel = 1:size(markers,1)

        eegid = app.active_dat.eeg_select(channel);

        % EEG markers
        mobj.segline(channel,3,1).XData = [markers(channel,1) markers(channel,2)];
        mobj.segline(channel,3,2).XData = [markers(channel,2) markers(channel,3)];
        mobj.segline(channel,3,3).XData = [markers(channel,3) markers(channel,4)];
          
        mobj.xline  (channel,3,1).Value = markers(channel,2);
        mobj.xline  (channel,3,2).Value = markers(channel,3);
        mobj.xline  (channel,3,3).Value = markers(channel,4);

        % Pulso markers
        for jj = 1:numel(pulso)
          
          % Update x-position
          xx = imgobj.pulso(channel,jj).XData;
          if numel(xx) <= 1

            if isscalar(xx)
              imgobj.pulso(channel,jj).Parent.UserData = struct( ...
                'xscale', 1, ...
                'zero',   1, ...
                'pre',    nan, ...
                'rb',     nan, ...
                'px',     nan, ...
                'szend',  nan, ...
                'endbs',  nan ...
              );
            end

            mobj.segline(channel,jj,1).XData = [nan nan];
            mobj.segline(channel,jj,2).XData = [nan nan];
            mobj.segline(channel,jj,3).XData = [nan nan];
  
            mobj.xline  (channel,jj,1).Value = nan;
            mobj.xline  (channel,jj,2).Value = nan;
            mobj.xline  (channel,jj,3).Value = nan;
            
            continue; 
          else
            markers_ = min(markers(channel,:),  pulso{jj}.pulseOn__sec{eegid}(end));
            markers_ = max(markers_,            pulso{jj}.pulseOn__sec{eegid}(1));
            xmark = [markers_ 0, meanRb, meanPx, min(markers_(2:3))-10];
            if xmode == "T0-Px"
              xx     = xx - xx(1) + 1;
              xmark  = interp1(pulso{jj}.pulseOn__sec{eegid}, xx, xmark, 'nearest', 1);
              xx     = xx - xmark(end-3);
              xscale = max(abs(xmark(end-1) - xmark(end-3)),10);
            else
              xscale = 1;
            end
            imgobj.pulso(channel,jj).XData  = xx;
            imgobj.pulso0(channel,jj).XData = 0; %xmark(end-2) - xmark(end);
  
            % Update x-limits
            xlim(imgobj.pulso(channel,jj).Parent, xscale*pulso_xlim + [0 eps]);
            imgobj.pulso(channel,jj).Parent.UserData = struct( ...
              'xscale', xscale, ...
              'zero',   xmark(end-3), ...
              'pre',    xmark(1), ...
              'rb',     xmark(2), ...
              'px',     xmark(3), ...
              'szend',  xmark(4), ...
              'endbs',  xmark(end) ...
            );
  
            % Update markers
            mobj.segline(channel,jj,1).XData = [xmark(1) xmark(2)] - xmark(end-3);
            mobj.segline(channel,jj,2).XData = [xmark(2) xmark(3)] - xmark(end-3);
            mobj.segline(channel,jj,3).XData = [xmark(3) xmark(4)] - xmark(end-3);
  
            mobj.xline  (channel,jj,1).Value = xmark(2) - xmark(end-3);
            mobj.xline  (channel,jj,2).Value = xmark(3) - xmark(end-3);
            mobj.xline  (channel,jj,3).Value = xmark(4) - xmark(end-3);
          end          
        end       

      end

      % Update common signal plot
      if app.active_dat.chlabel(end) == "~"

        eegid = size(app.active_dat.data,1);
        channel = size(markers,1) + 1;

        % Pulso markers
        for jj = 1:numel(pulso)

          % Update x-position
          xx = imgobj.pulso(channel,jj).XData;
          if isempty(xx)
            continue; 
          else
            xmark = [mean(markers,1,'omitmissing') 0, meanRb, meanPx, min(markers(:,2:3),[],'all')-10];
            if xmode == "T0-Px"
              xx     = xx - xx(1) + 1;
              xmark  = interp1(pulso{jj}.pulseOn__sec{eegid}, xx, xmark, 'nearest', 1);
              xscale = max(abs(xmark(end-1) - xmark(end-3)),10);
            else
              xscale = 1;
            end

            xx = xx - xmark(end-3);
            imgobj.pulso(channel,jj).XData  = xx;
  
            % Update x-limits
            xlim(imgobj.pulso(channel,jj).Parent, xscale*pulso_xlim + [0 eps]);
            imgobj.pulso(channel,jj).Parent.UserData = struct( ...
              'xscale', xscale, ...
              'zero',   xmark(end-3), ...
              'pre',    xmark(1), ...
              'rb',     xmark(2), ...
              'px',     xmark(3), ...
              'szend',  xmark(4), ...
              'endbs',  xmark(end) ...
            );
          end

        end
      end

      % Marks to refresh spikes plot
      app.togglePulsoBaseline();
      app.active_plots.btn.plotspks.BackgroundColor = [1 0.7 0.7];
      
    end

    %%
    function updatePlotHeight(app, ~, ~)
      if isempty(app.active_dat), return; end
      hh = app.ui.num.tileheight.Value;
      nplots = numel(app.active_dat.eeg_select) + (app.active_dat.chlabel(end) == "~");
      app.active_plots.lay.eeg_vbox2.Heights(1)  = hh*nplots + 22;
      app.active_plots.lay.eeg_scroll.Heights(1) = hh*nplots + 22;
      app.updateScrollPaneSize();
    end

    %%
    function initMarkersTable(app, chlabels, start_mark, rb, px, end_mark, rb_type)

      if isnumeric(chlabels)
        nchan = chlabels;
        chlabels = cellstr("Ch"+(1:nchan)');
      else
        if isstring(chlabels)
          chlabels = cellstr(chlabels);
        end
        nchan = numel(chlabels);
      end
      chlabels = chlabels(:);

      tdata = [start_mark, rb, px, end_mark];
      if size(tdata,1) == 1
        tdata = repmat(tdata, nchan, 1);
      end
      if size(rb_type,1) == 1
        rb_type = repmat(rb_type, nchan, 1);
      end
      datastr = arrayfun(@(x) num2str(x,'%.1f'), tdata, 'UniformOutput', false);
      datastr = [cellstr(rb_type) chlabels datastr];

      app.ui.table.markers.Data             = datastr;
      app.ui.table.markers.UserData         = tdata;
      app.ui.table.markers.RowName          = {};
      app.ui.table.markers.ColumnName       = {'~',' ','Pre','Rb','Px','SzEnd'};
      app.ui.table.markers.ColumnWidth      = [25, 70, repmat({50},1,4)];
      app.ui.table.markers.ColumnEditable   = false;      
      
      app.selectMarkerEditVal([], struct('Indices',[1 5]));
      app.dirty_score = false;
      app.ui.btn.savesz.BackgroundColor = app.ui.cmap.ready;
    end

    %%
    function selectMarkerEditVal(app, src, evt)
      
      if isempty(app.active_dat)
        return;
      else
        app.marker_table_selection = evt.Indices;
      end

      if isempty(evt.Indices), return; end

      % Highlight plot axes
      if ~isempty(app.active_plots)
        pgrp = app.active_plots;
        if ~isempty(pgrp.plot.eeg) && numel(pgrp.plot.eeg) >= numel(app.active_dat.eeg_select)
          try
            row   = evt.Indices(1,1);
            ax_id = find(row == app.active_dat.eeg_select);
            if ~isempty(ax_id)
              pgrp.plot.eeg(ax_id).Color = 'k';
              xl = pgrp.markers.xline(ax_id,1:2,:);
              [xl.Color] = deal('y');        
              pgrp.markers.xline(ax_id,3,1).Color = app.ui.cmap.segline(2,:);
              pgrp.markers.xline(ax_id,3,2).Color = app.ui.cmap.segline(3,:);
              pgrp.markers.xline(ax_id,3,3).Color = app.ui.cmap.segline(3,:);        
            end
  
            nonsel = isgraphics(pgrp.plot.eeg);
            nonsel(ax_id) = false;
            nonsel(numel(app.active_dat.eeg_select)+1:end) = false;
            axs = pgrp.plot.eeg(nonsel);
            [axs.Color] = deal(lines(1));
  
            nonsel = isgraphics(pgrp.markers.xline(:,1,1));
            nonsel(ax_id) = false;
            xl = pgrp.markers.xline(nonsel,:,:);
            if ~isempty(xl)
              [xl.Color] = deal('k');        
            end
          catch E
            E.getReport()
          end
        end
      end

      % Load marker value for spinner edit
      if evt.Indices(1,2) < 3, return; end      
      chan_id = app.ui.table.markers.Data{evt.Indices(1,1),2};
      mark_id = app.ui.table.markers.ColumnName{evt.Indices(1,2)};
      app.ui.lbl.marklbl.UserData = evt.Indices(1,:);
      app.ui.lbl.marklbl.String   = [chan_id,'-',mark_id,': '];
      app.ui.num.markval.Value    = app.ui.table.markers.UserData(evt.Indices(1,1),evt.Indices(1,2)-2);
      app.ui.num.markval.StateChangedCallback =  @app.updateMarkerEditVal;  % sometimes the callback is set to empty

    end

    %%
    function updateMarkerEditVal(app, src, evt)

      cll = app.ui.lbl.marklbl.UserData;
      val = app.ui.num.markval.Value;

      app.markMarkerTablePosition();
      oldval = app.ui.table.markers.UserData(cll(1),cll(2)-2);
      if val ~= oldval
        app.ui.table.markers.UserData(cll(1),cll(2)-2) = val;
        app.ui.table.markers.Data{cll(1),cll(2)}       = sprintf('%.1f',val);    
      end
      app.resetMarkerTablePosition();
      app.selectMarkerTableRow(cll(1),cll(2));
      app.marker_table_selection = cll;

      app.updateMarkerTable();
    end

    %%
    function updateMarkerTable(app)

      if isempty(app.active_dat), return; end

      % fix scrolling issue
      % app.scroll2MarkerTableSelection(app.marker_table_selection, app.active_dat.eeg_select([1 end]));

      app.updateMarkers();
      app.dirty_score = true; 
      app.ui.btn.savesz.BackgroundColor = app.ui.cmap.dirty;

    end

    %%
    function setMarkerCellValue(app, src, evt, mode)
      if isempty(app.active_dat), return; end

      selection = app.marker_table_selection;
      app.markMarkerTablePosition();
      if exist('mode','var') 
        selrows = unique(selection(:,1));
        if mode == "rp0"
          app.ui.table.markers.UserData(selrows,2) = app.ui.table.markers.UserData(selrows,3);
          app.ui.table.markers.Data(selrows,4) = arrayfun(@(x) sprintf('%.1f',x), app.ui.table.markers.UserData(selrows,2), 'UniformOutput', false);
          app.setRpType([], [], selrows, '~');
        elseif mode == "px0"
          app.ui.table.markers.UserData(selrows,2:4) = 0;
          app.ui.table.markers.Data(selrows,4:6) = {'0.0'};
          app.setRpType([], [], selrows, '.');
        end

      else
        % Open prompt to set numeric value
        selection(:,selection(:,2) < 3) = [];
        resp = inputdlg('Set Marker Value: ', 'Set Marker Value', 1, app.ui.table.markers.Data(selection(1,1),selection(1,2)));
        if isempty(resp), return; end
  
        respval = str2double(resp);
        if isnan(respval), return; end
  
        respstr = sprintf('%.1f',respval);
        for ii = 1:height(selection)
          app.ui.table.markers.Data{selection(ii,1),selection(ii,2)} = respstr;
          app.ui.table.markers.UserData(selection(ii,1),selection(ii,2)-2) = respval;
        end
        drawnow

      end
      app.resetMarkerTablePosition();

      % Update UI
      app.selectMarkerEditVal([], struct('Indices',selection(1,:)));
      app.updateMarkerTable();
      
    end

    %%
    function markPulsoCfgDirty(app, src, evt, id)

      oldsrc = [];
      dirty  = false;
      switch id
        case {"hicut", "locut"}
          oldsrc = app.ui.txt.cur_bandpass;
          oldval = app.ui.txt.cur_bandpass.UserData;
          newval = [app.ui.num.hicut.Value app.ui.num.locut.Value];
          dirty  = any(newval ~= oldval);

        case {"presnip","postsnip"}
          oldsrc = app.ui.txt.cur_snipwin;
          oldval = app.ui.txt.cur_snipwin.UserData;
          newval = [app.ui.num.presnip.Value app.ui.num.postsnip.Value];
          dirty  = any(newval ~= oldval);

        case "threshold"
          oldsrc = app.ui.txt.cur_thresh;
          oldval = app.ui.txt.cur_thresh.UserData;
          dirty  = app.ui.num.thresh.Value ~= oldval;

        case "commsig"
          oldsrc = app.ui.txt.cur_commsig;
          oldval = app.ui.txt.cur_commsig.UserData;
          dirty  = app.ui.lst.commsig.Value ~= oldval;
          
        otherwise
          return
      end

      if dirty
        oldsrc.BackgroundColor = app.ui.cmap.dirty;
      else
        oldsrc.BackgroundColor = app.ui.cmap.clean;
      end
      
      all_curr = [app.ui.txt.cur_bandpass, app.ui.txt.cur_snipwin, app.ui.txt.cur_thresh, app.ui.txt.cur_commsig];
      all_bg   = {all_curr.BackgroundColor};
      all_bg   = cat(1, all_bg{:});
      if any(all_bg(:,1) == 1)
        app.ui.btn.pulso.BackgroundColor = app.ui.cmap.dirty;
      else
        app.ui.btn.pulso.BackgroundColor = app.ui.cmap.ready;
      end

    end

    %%
    function updatePulsogram(app, ~, ~)
      
      if isempty(app.active_plots), return; end

      switch app.active_plots
        case app.ui.sz1

          wb = waitbar(0,'Processing Pulsogram ...', 'WindowStyle', 'modal');
    
          app.dat = app.getPulsogram(app.dat); %FIXME: select correct source
          waitbar(0.5, wb);
    
          app.plot();
          waitbar(1, wb);
    
          close(wb)
          
        case app.ui.mz

          wb = waitbar(0,'Processing Pulsogram ...', 'WindowStyle', 'modal');
    
          app.mzdat = app.getPulsogram_MZEEG(app.mzdat); %FIXME: select correct source
          waitbar(0.5, wb);
    
          app.plotMZ();
          waitbar(1, wb);
    
          close(wb)
          
      end
      
    end
    
    %%
    function eegin = getPulsogram(app, eegin, pulsocfg_)

      % Set up configuration
      pulsocfg = struct();
      pulsocfg.threshold     = app.ui.num.thresh.Value;
      pulsocfg.bandpass__hz  = [app.ui.num.hicut.Value   app.ui.num.locut.Value];
      pulsocfg.snipwin__ms   = [app.ui.num.presnip.Value app.ui.num.postsnip.Value];
      pulsocfg.commonsig     = app.CSR_MODES(app.ui.lst.commsig.Value);
      
      if exist('pulsocfg_','var')
        FF = fieldnames(pulsocfg_);
        for ff = FF(:)'
          pulsocfg.(ff{1}) = pulsocfg_.(ff{1});
        end
      end

      % Remove common mode signal
      eegin = app.removeCommonSignal(pulsocfg, eegin);

      % Calculate pulsogam
      if eegin.DataType == "szmat" || eegin.DataType == "seegmat"
   
        pulsocfg.sign_of_peak = "positive";
        [pulso_pos, eegdat] = sunlab.pulso.pulsogram_findpeaks2(eegin, pulsocfg);
        pulso_pos.pulseOn__original = pulso_pos.pulseOn__sec;
        for ii = 1:numel(pulso_pos.pulseOn__sec)
          pulso_pos.pulseOn__sec{ii} = pulso_pos.pulseOn__sec{ii} + eegin.eeg_timestamps(1);
        end
        eegin.smoothdata = eegdat.data;
    
        pulsocfg_ = pulsocfg;
        pulsocfg_.sign_of_peak = "negative";
        pulsocfg_.bandpass__hz = [];
        pulso_neg = sunlab.pulso.pulsogram_findpeaks2(eegdat, pulsocfg_);
        pulso_neg.pulseOn__original = pulso_neg.pulseOn__sec;
        for ii = 1:numel(pulso_neg.pulseOn__sec)
          pulso_neg.pulseOn__sec{ii} = pulso_neg.pulseOn__sec{ii} + eegin.eeg_timestamps(1);
        end  
        eegin.pulso{1} = pulso_pos;
        eegin.pulso{2} = pulso_neg;

        % update current values
        csrmode = find(pulsocfg.commonsig == app.CSR_MODES);
        if isempty(csrmode), csrmode = 1; end
        
        app.ui.txt.cur_bandpass.UserData = pulsocfg.bandpass__hz;
        app.ui.txt.cur_snipwin .UserData = pulsocfg.snipwin__ms;
        app.ui.txt.cur_thresh  .UserData = pulsocfg.threshold;
        app.ui.txt.cur_commsig .UserData = csrmode;
        
        app.ui.txt.cur_bandpass.String = mat2str(app.ui.txt.cur_bandpass.UserData);
        app.ui.txt.cur_snipwin .String = mat2str(app.ui.txt.cur_snipwin .UserData);
        app.ui.txt.cur_thresh  .String = num2str(app.ui.txt.cur_thresh  .UserData);
        app.ui.txt.cur_commsig .String = app.CSR_MODES(csrmode);
        
        app.ui.txt.cur_bandpass.BackgroundColor = app.ui.cmap.clean;
        app.ui.txt.cur_snipwin .BackgroundColor = app.ui.cmap.clean;
        app.ui.txt.cur_thresh  .BackgroundColor = app.ui.cmap.clean;
        app.ui.txt.cur_commsig .BackgroundColor = app.ui.cmap.clean;

        app.ui.num.hicut   .Value = pulsocfg.bandpass__hz(1);
        app.ui.num.locut   .Value = pulsocfg.bandpass__hz(2);
        app.ui.num.presnip .Value = pulsocfg.snipwin__ms(1);
        app.ui.num.postsnip.Value = pulsocfg.snipwin__ms(2);
        app.ui.num.thresh  .Value = pulsocfg.threshold;       
        app.ui.lst.commsig .Value = csrmode;

        app.ui.btn.pulso.BackgroundColor = app.ui.cmap.ready;        
      end

    end

    %%
    function openExcel(app, ~, ~)

      % check to save excel
      if ~isempty(app.excel) && app.dirty_excel
        rsp = questdlg('Loaded Excel has changed. Continue will overwrite loaded data. Continue?', 'Unsaved data', 'Continue', 'Cancel', 'Cancel');
        if strcmpi(rsp,'cancel'), return; end
      end

      % Open file
      [xlsfile, pathname] = uigetfile({'*.xls; *.xlsx'}, 'Open Excel File', app.ui.btn.xls_save.UserData);
      if xlsfile(1) == 0, return; end

      % Read table
      xdat = readtable(fullfile(pathname,xlsfile),'Sheet','Combined','TextType','string');
      if ~ismember('SeizureID',xdat.Properties.VariableNames)
        errordlg('Unknown Excel content format. Excel not loaded.','Error','Modal');
        return;
      end
      xdat.Properties.RowNames = xdat.SeizureID;      
      typevars = xdat.Properties.VariableNames(endsWith(xdat.Properties.VariableNames,'Type'));
      xdat = convertvars(xdat,typevars,'string');
      if ~ismember(xdat.Properties.VariableNames,"LastModScorer")
        xdat.LastModScorer(:) = "";
      end

      % Ask for User's Initials
      scorer = app.ui.txt.scorer.String;
      scorer = inputdlg('Scorer: ', 'Scorer Initials', 1, {scorer});
      scorer = string(upper(scorer{1}));
      app.ui.txt.scorer.String = scorer;

      % Update Scorer list
      [~,sheets] = xlsfinfo(fullfile(pathname,xlsfile));
      sheets = string(sheets);
      sheets(sheets == "Combined") = [];
      app.ui.txt.scorer.UserData = [sheets scorer];

      % Load all scorer data
      app.excel_allscorers = struct();
      for ii = 1:numel(sheets)
        sdat = readtable(fullfile(pathname,xlsfile),'Sheet',sheets(ii),'TextType','string');
        sdat.Properties.RowNames = sdat.SeizureID;
        typevars = sdat.Properties.VariableNames(endsWith(sdat.Properties.VariableNames,'Type'));
        sdat = convertvars(sdat,typevars,'string');
        FF   = intersect(xdat.Properties.VariableNames, sdat.Properties.VariableNames, 'stable');
        app.excel_allscorers.(sheets(ii)) = sdat(:,FF);
      end

      % Set current scorer
      if any(scorer == sheets)
        app.excel_currscorer = app.excel_allscorers.(scorer);
        szid = xdat.SeizureID;
        mask = ~ismember(szid, app.excel_currscorer.SeizureID);
        szid(mask) = "*" + szid(mask);
      else
        app.excel_currscorer = xdat([],:);
        szid = "*" + xdat.SeizureID;
      end

      % Update seizure list
      app.ui.lst.szid.String = szid;
      app.ui.lst.szid.Value  = min(app.ui.lst.szid.Value, numel(szid));
      
      % Update subject lists on Summary tabs
      if ~ismember('SubjectID',xdat.Properties.VariableNames)
        xdat.SubjectID = strtok(extractAfter(xdat.SeizureID,"SZ_"),'_');
      end
      sbjtable = groupsummary(xdat,'SubjectID');
      sbjtable.Label = sbjtable.SubjectID + " (" + sbjtable.GroupCount + ")";
      old_sbj = strtok(app.ui.lst.sum_mouse.String{app.ui.lst.sum_mouse.Value});
      app.ui.lst.sum_mouse.String = sbjtable.Label;
      [~,sbj_ind] = ismember(old_sbj, sbjtable.SubjectID);
      app.ui.lst.sum_mouse.Value = max(1,sbj_ind);

      % Update subject lists on Cross-Seizure tabs
      old_sbj = strtok(app.ui.lst.mzsbj.String{app.ui.lst.mzsbj.Value});
      app.ui.lst.mzsbj.String = sbjtable.Label;
      [~,sbj_ind] = ismember(old_sbj, sbjtable.SubjectID);
      app.ui.lst.mzsbj.Value = max(1,sbj_ind);
      
      % Update scorer list on Summary tab
      old_scr = app.ui.lst.sum_scorer.String{app.ui.lst.sum_scorer.Value};
      app.ui.lst.sum_scorer.String = ['Current',cellstr(sheets)];
      [~,scr_ind] = ismember(old_scr, app.ui.lst.sum_scorer.String);
      app.ui.lst.sum_scorer.Value = max(1,scr_ind);
      
      % Update rest of UI
      app.excel                        = xdat;
      app.ui.txt.excel.String          = xlsfile;
      app.ui.btn.xls_open.UserData     = pathname;
      app.ui.btn.xls_open.Tooltip      = pathname;
      app.ui.btn.xls_save.UserData     = fullfile(pathname,xlsfile);
      app.ui.btn.xls_save.Tooltip      = sprintf('Save "%s" ...', fullfile(pathname,xlsfile));
      app.ui.lst.szid.Enable           = 'on';
      app.ui.lst.mzsbj.Enable          = 'on';
      app.ui.lst.sum_mouse.Enable      = 'on';
      app.ui.lst.sum_mode.Enable       = 'on';
      app.ui.lst.sum_scorer.Enable     = 'on';
      app.ui.txt.excel.BackgroundColor = app.ui.cmap.clean;
      app.ui.btn.xls_save.BackgroundColor = app.ui.cmap.clean;
      app.dirty_excel                  = false;

    end

    %%
    function updateScorerList(app, slist)
      slist = unique(string(slist));
      delete(app.ui.txt.scorers);
      app.ui.txt.scorers(1:end) = [];
      for ii = 1:numel(slist)
        app.ui.txt.scorers(ii) = uicontrol ('Parent', app.ui.lay.scorers, 'Style', 'edit', 'String', slist(ii), 'Enable', 'inactive', 'BackgroundColor', [0.9 0.9 0.9]);
        cm = uicontextmenu(app.ui.fig);
        uimenu(cm, 'Text', sprintf('Load values from %s',slist(ii)), 'MenuSelectedFcn', @(~,~) app.replaceMarkerTable(app.ui.txt.scorers(ii)));
        app.ui.txt.scorers(ii).ContextMenu = cm;
      end
      app.ui.lay.scorers.Widths = [app.ui.lay.scorers.Widths(1) 40*ones(1,numel(slist))];
    end


    %%
    function saveExcel(app, ~, ~)
      % check dirty score
      if app.dirty_score
        rsp = questdlg('Present seizure data not saved. Saving Excel file will not include the on-screen scores. Continue?', 'Unsaved data', 'Continue', 'Cancel', 'Cancel');
        if strcmpi(rsp,'cancel'), return; end
      end

      try 
        old_xls = app.ui.btn.xls_save.UserData;
        [xlsfile, pathname] = uiputfile({'*.xls; *.xlsx'}, 'Save Excel', old_xls);
        if xlsfile(1) == 0, return; end
        new_xls = fullfile(pathname,xlsfile);

        % copies all worksheets
        if ~strcmp(old_xls,new_xls)
          copyfile(old_xls,new_xls);  
        end

        % Update excel
        writetable(app.excel,            new_xls, 'Sheet', 'Combined', 'WriteMode', 'overwritesheet');
        writetable(app.excel_currscorer, new_xls, 'Sheet', app.ui.txt.scorer.String, 'WriteMode', 'overwritesheet');

        % Tidy up UI
        % app.ui.txt.excel.String          = fullfile(pathname,xlsfile);
        app.ui.txt.excel.String          = xlsfile;
        app.ui.btn.xls_open.UserData     = pathname;
        app.ui.btn.xls_open.Tooltip      = pathname;
        app.ui.btn.xls_save.UserData     = fullfile(pathname,xlsfile);
        app.ui.btn.xls_save.Tooltip      = sprintf('Save "%s" ...', fullfile(pathname,xlsfile));
        app.ui.txt.excel.BackgroundColor = app.ui.cmap.clean;
        app.ui.btn.xls_save.BackgroundColor = app.ui.cmap.clean;
        app.dirty_excel                  = false;
        msgbox(sprintf('Saved to %s.', xlsfile), 'Save Excel', 'Modal');
      catch E
        errordlg(sprintf('Failed to save to %s.', xlsfile), 'Save Excel', 'Modal');
        E.getReport()
      end
    end

    %%
    function loadExcelSeizure(app, src, evt)
      
      szid = app.ui.lst.szid.String{app.ui.lst.szid.Value};
      if szid(1) == '*'
        szid = szid(2:end);
      end

      % check to save excel
      if app.dirty_score
        rsp = questdlg('Present seizure data not saved. Loading new seizure will overwrite the on-screen scores. Continue?', 'Unsaved data', 'Continue', 'Cancel', 'Cancel');
        if strcmpi(rsp,'cancel')
          if ~isempty(app.ui.lst.szid.UserData)
            app.ui.lst.szid.Value = app.ui.lst.szid.UserData;
          end
          return; 
        end
      else
        % confirm load new subject
        rsp = questdlg(sprintf('Seizure %s will be loaded. Continue?', szid), 'Confirm Load New Subject', 'Continue', 'Cancel', 'Cancel');
        if strcmpi(rsp,'cancel')
          if ~isempty(app.ui.lst.szid.UserData)
            app.ui.lst.szid.Value = app.ui.lst.szid.UserData;
          end
          return; 
        end
      end
      
      if ~ismember(app.excel.Properties.VariableNames,'FileFormat')
        fileformat = "szdat";
      else
        fileformat = app.excel.FileFormat(szid);
      end

      switch fileformat
        % % case "seegmat"
        % %   szfile = fullfile(app.excel.FilePath(szid), app.excel.SeizureID(szid));
        % %   szidx  = app.excel.SeizureIndex(szid);
        otherwise
          szfile = fullfile(app.excel.FilePath(szid), app.excel.SeizureID(szid));
          % szidx  = 1;
      end
      table_fields = app.excel.Properties.VariableNames;

      wb = waitbar(0.1, sprintf('Loading Seizure %s ...', szid));      
      set(gca(wb).Title,'Interpreter','none')
      wb.WindowStyle = 'modal';
      drawnow();

      % Set up pulsocfg and load seizure file
      pulsocfg = struct();
      if ismember('Pcfg_threshold', table_fields) && app.excel.Pcfg_threshold(szid) > 0
        pulsocfg.threshold = app.excel.Pcfg_threshold(szid);
      end
      if ismember('Pcfg_hicut', table_fields) && app.excel.Pcfg_hicut(szid) > 0
        pulsocfg.bandpass__hz  = [app.excel.Pcfg_hicut(szid) app.excel.Pcfg_locut(szid)];
      end
      if ismember('Pcfg_csrmode', table_fields) && ~ismissing(app.excel.Pcfg_csrmode(szid))
        pulsocfg.commonsig  = app.excel.Pcfg_csrmode(szid);
      end
      isok = app.loadData(char(szfile), pulsocfg, {wb, 0.3});
      if isok
        waitbar(0.7, wb);
      else
        errordlg(sprintf('Error loading: "%s"', szfile), 'Error', 'modal');
        close(wb);
        return;
      end

      % update channel specific markers
      ts = app.loadMarkerTiming_SZ1(app.excel(szid,:));
      app.ui.lst.szid.UserData = app.ui.lst.szid.Value;

      % Hack: T0 adjustment from Excel file
      if isfield(ts,'t0')
        app.dat.T0__sec        = ts.t0;
        app.dat.eeg_timestamps = app.dat.org_eeg_timestamps - app.dat.T0__sec;
        for ii = 1:numel(app.dat.pulso{1}.pulseOn__sec)
          app.dat.pulso{1}.pulseOn__sec{ii} = app.dat.pulso{1}.pulseOn__original{ii} + app.dat.eeg_timestamps(1);
        end  
        for ii = 1:numel(app.dat.pulso{2}.pulseOn__sec)
          app.dat.pulso{2}.pulseOn__sec{ii} = app.dat.pulso{2}.pulseOn__original{ii} + app.dat.eeg_timestamps(1);
        end          
        app.ui.lbl.reflbl.String   = sprintf('T0 = %.1fs (clinical onset)', app.dat.T0__sec);
        app.ui.lbl.reflbl.UserData = app.dat.T0__sec;
      end
      
      app.initMarkersTable(ts.chlabels, ts.pre, ts.rb, ts.px, ts.szend, ts.rb_type);
      app.selectEEGGroup(app.ui.lst.eeg_grp, []);

      % Load individual scorer score
      app.updateScorerList(app.ui.txt.scorer.UserData);  % refresh scorer list
      for ii = 1:numel(app.ui.txt.scorers)
        scorer = app.ui.txt.scorers(ii).String;
       
        if strcmp(scorer, app.ui.txt.scorer.String)
          xdat = app.excel_currscorer;
        else
          xdat = app.excel_allscorers.(scorer);
        end

        if ismember('SeizureID', xdat.Properties.VariableNames)
          xdat = xdat(szid == xdat.SeizureID,:);
        else
          xdat = app.excel([],:);
        end
        app.ui.txt.scorers(ii).UserData = xdat;

        if isempty(xdat)
          app.ui.txt.scorers(ii).ForegroundColor = 'w';
        else
          app.ui.txt.scorers(ii).ForegroundColor = 'k';
        end
      end

      if ~ismissing(app.excel.LastModScorer(szid)) && app.excel.LastModScorer(szid) ~= ""
        app.ui.txt.currscore.String = sprintf('Current Markers (%s)', app.excel.LastModScorer(szid));
      else
        app.ui.txt.currscore.String = 'Current Markers';
      end
      app.ui.txt.currscore.UserData = app.excel(szid,:);
      
      % Plot EEG
      waitbar(0.9, wb);      
      app.plot()
      
      waitbar(1, wb);      
      close(wb)      

    end

    %%
    function loadMZSubject(app, ~, ~)

      if isempty(app.excel), return; end
      
      sbj   = strtok(app.ui.lst.mzsbj.String{app.ui.lst.mzsbj.Value});
      szind = sort(app.excel.SeizureID(sbj == app.excel.SubjectID));
      % szind = find(app.excel.SubjectID == sbj);

      % check to save excel
      if app.dirty_score
        rsp = questdlg('Present timing scores not saved. Loading new EEG will overwrite the on-screen scores. Continue?', 'Unsaved data', 'Continue', 'Cancel', 'Cancel');
        if strcmpi(rsp,'cancel')
          if ~isempty(app.ui.lst.mzsbj.UserData)
            app.ui.lst.mzsbj.Value = app.ui.lst.mzsbj.UserData;
          end
          return; 
        end
        app.dirty_score = false;
      end
      
      % confirm load new subject
      if numel(szind) <= 6
        rsp = questdlg(sprintf('Review across %d seizures for %s. Loading may take a few minutes. Continue?', numel(szind), sbj), ...
          'Confirm Load New Subject', 'Load All Seizures', 'Cancel', 'Cancel');
      else
        rsp = questdlg(sprintf('Review across %d seizures for %s. Loading may take a few minutes. Continue?', numel(szind), sbj), ...
          'Confirm Load New Subject', 'Load All Seizures', 'Load Sz# 1-6', 'Cancel', 'Cancel');
      end
        
      if strcmpi(rsp,'cancel')
        if ~isempty(app.ui.lst.mzsbj.UserData)
          app.ui.lst.mzsbj.Value = app.ui.lst.mzsbj.UserData;
        end
        return; 
      end
      if contains(rsp,"1-6")
        szrange = 1:min(numel(szind),6);
      else
        szrange = 1:numel(szind);
      end

      wb = waitbar(0.1, 'Loading Seizures ...', 'WindowStyle', 'modal');      
      
      % Load EEG data
      mzeeg = app.loadMZData(szind(szrange), wb);
      
      % Aggregate Channel IDs
      chlabel = cellfun(@(x) x.chlabel, mzeeg, 'UniformOutput', false);
      chlabel = unique(cat(2,chlabel{:}));
      [~,chlabel] = app.sortChannels(chlabel,"_");
      chlabel = chlabel.FullName;

      % Finalize data struct
      app.mzdat = struct();
      app.mzdat.mzeeg      = cell(1,numel(szind));
      app.mzdat.mzeeg(szrange) = mzeeg;

      app.mzdat.DataType   = "mzeeg_"+mzeeg{1}.DataType;
      app.mzdat.SubjectID  = sbj;
      app.mzdat.SeizureID  = szind;
      app.mzdat.eeg_select = 1:numel(app.mzdat.SeizureID);
      app.mzdat.szlabel    = extractAfter(app.mzdat.SeizureID,app.mzdat.SubjectID+"_");      
      app.mzdat.chlabel    = chlabel;
      app.ui.lst.mzsbj.UserData = app.ui.lst.mzsbj.Value;
      
      % Update Channel selection list
      old_ch = app.ui.lst.mzchannel.String{app.ui.lst.mzchannel.Value};
      app.ui.lst.mzchannel.String = chlabel;
      [~,ch_ind] = ismember(old_ch, app.ui.lst.mzchannel.String);
      app.ui.lst.mzchannel.Value = max(1,ch_ind);
      
      % Load EEG for specified channel    
      waitbar(2/3, wb, 'Calculating Pulsogram and Plotting ...')

      % Set up pulsocfg and load seizure file
      pulsocfg = struct();
      pulsocfg.commonsig  = "~";
      if ismember('Pcfg_threshold', app.excel.Properties.VariableNames)
        threshold_ = min(app.excel.Pcfg_threshold(app.mzdat.SeizureID));
        if ~isnan(threshold_)
          pulsocfg.threshold = threshold_;
        end
      end
      if ismember('Pcfg_hicut', app.excel.Properties.VariableNames)
        bandpass__hz_  = [min(app.excel.Pcfg_hicut(app.mzdat.SeizureID)) max(app.excel.Pcfg_locut(app.mzdat.SeizureID))];
        if all(~isnan(bandpass__hz_))
          pulsocfg.bandpass__hz = bandpass__hz_;
        end
      end

      app.loadMZChannel([],[],pulsocfg);
      
      waitbar(1, wb);      
      close(wb)      

    end

    %%
    function mzeeg = loadMZData(app, szind, wb)

      % Load EEG data
      mzeeg  = cell(1,numel(szind));
      adjonset = ismember('ClinicalOnsetAdjust__sec',app.excel.Properties.VariableNames);
      for zz = 1:numel(szind)
        szfile = fullfile(app.excel.FilePath(szind(zz)), app.excel.SeizureID(szind(zz)));
        mzeeg{zz} = app.loadDataFile(char(szfile), {wb, zz/numel(szind) * 2/3, sprintf('Loading %d/%d Seizures ...', zz, numel(szind))});
        if adjonset
          mzeeg{zz}.T0__sec = mzeeg{zz}.ClinicalOnset__sec + app.excel.ClinicalOnsetAdjust__sec(szind(zz));
        end
        mzeeg{zz}.eeg_timestamps = mzeeg{zz}.org_eeg_timestamps - mzeeg{zz}.T0__sec;  
      end
      
    end

    %%
    function loadMZChannel(app, src, evt, pulsocfg)
      if isempty(app.mzdat), return; end
      
      % check to save excel
      if app.dirty_score
        rsp = questdlg('Present timing scores not saved. Loading new EEG will overwrite the on-screen scores. Continue?', 'Unsaved data', 'Continue', 'Cancel', 'Cancel');
        if strcmpi(rsp,'cancel')
          if ~isempty(app.ui.lst.mzchannel.UserData)
            app.ui.lst.mzchannel.Value = app.ui.lst.mzchannel.UserData;
          end
          return; 
        end
      end
      
      if ~exist('pulsocfg','var'), pulsocfg = struct(); end

      % Creat a waitbar for Callback activation
      if exist('src','var') && ~isempty(src)
        wb = waitbar(1/3, 'Replotting ...', 'WindowStyle', 'modal');
      end

      % Reset
      chid  = string(app.ui.lst.mzchannel.String{app.ui.lst.mzchannel.Value});
      mzdat = app.mzdat;
      mzdat.ChannelID      = chid;
      mzdat.org_data       = repmat({nan(1,3)}, [numel(mzdat.SeizureID),1]);
      mzdat.eeg_timestamps = repmat({-1:1},     [numel(mzdat.SeizureID),1]);      

      % Calculate pulsogram
      app.mzdat = app.getPulsogram_MZEEG(mzdat, pulsocfg);
      app.ui.lst.mzchannel.UserData = app.ui.lst.mzchannel.Value;
      
      % Update UI
      app.setUIDefaults(app.mzdat);

      % Load timing data from Excel file
      table_fields  = app.excel.Properties.VariableNames;
      timing_fields = table_fields(endsWith(table_fields,"__sec"));
      pulso_fields  = table_fields(endsWith(table_fields,"Pcfg"));
      score_fields  = table_fields(startsWith(table_fields,app.mzdat.ChannelID));
      ts = app.loadMarkerTiming_MZEEG(app.excel(app.mzdat.SeizureID,["SeizureID",timing_fields,pulso_fields,score_fields]));
      app.initMarkersTable(ts.chlabels, ts.pre, ts.rb, ts.px, ts.szend, ts.rb_type);

      % Load individual scorer score
      app.updateScorerList(app.ui.txt.scorer.UserData);  % refresh scorer list
      for ii = 1:numel(app.ui.txt.scorers)
        scorer = app.ui.txt.scorers(ii).String;

        if strcmp(scorer, app.ui.txt.scorer.String)
          xdat = app.excel_currscorer;
        else
          xdat = app.excel_allscorers.(scorer);
        end

        if ismember('SeizureID', xdat.Properties.VariableNames)
          scorer_fields = intersect([pulso_fields,score_fields],xdat.Properties.VariableNames);
          xdat = xdat(ismember(xdat.SeizureID,app.mzdat.SeizureID),["SeizureID",pulso_fields,scorer_fields]);
          xdat = outerjoin(xdat,app.excel(:,["SeizureID",timing_fields]), ...
            'Type','left','Keys','SeizureID','MergeKeys',1);
        else
          xdat = table();
        end
        app.ui.txt.scorers(ii).UserData = xdat;

        if isempty(xdat)
          app.ui.txt.scorers(ii).ForegroundColor = 'w';
        else
          app.ui.txt.scorers(ii).ForegroundColor = 'k';
        end
      end

      app.ui.txt.currscore.String = 'Current Markers';
      app.ui.txt.currscore.UserData = app.excel(app.mzdat.SeizureID,["SeizureID",timing_fields,pulso_fields,score_fields,"LastModScorer"]);
                
      % Plot EEG abd Pulsogram
      app.plotMZ()

      if exist('wb','var')
        waitbar(1, wb);
        close(wb)
      end
            
    end

    %%
    function loadMZSeizures(app, src, evt)
      if isempty(app.mzdat), return; end

      % check to save excel
      if app.dirty_score
        rsp = questdlg('Present timing scores not saved. Loading new EEG will overwrite the on-screen scores. Continue?', 'Unsaved data', 'Continue', 'Cancel', 'Cancel');
        if strcmpi(rsp,'cancel')
          if ~isempty(app.ui.lst.mzchannel.UserData)
            app.ui.lst.mzchannel.Value = app.ui.lst.mzchannel.UserData;
          end
          return; 
        end
      end

      % Open listdlg for seizure selection
      szid      = app.mzdat.SeizureID;
      notloaded = cellfun(@isempty, app.mzdat.mzeeg);
      szid(notloaded) = "*" + szid(notloaded);
      resp = listdlg('ListString', szid, 'PromptString', {'Select seizures to load (*not loaded).','All selected seizures will be reload:'}, ...
        'Name', 'Load Seizures', 'OKString', 'Load Selected', 'ListSize', [250 300]);
      if isempty(resp), return; end

      wb = waitbar(0.1, 'Loading Seizures ...', 'WindowStyle', 'modal');      
      sz2load = app.mzdat.SeizureID(resp);
      mzeeg   = app.loadMZData(sz2load, wb);
      app.mzdat.mzeeg(resp) = mzeeg;
      
      waitbar(2/3, wb, 'Calculating Pulsogram and Plotting ...')
      app.loadMZChannel();

      waitbar(1, wb)
      close(wb);
      
    end

    %%
    function mzdat = getPulsogram_MZEEG(app, mzdat, pulsocfg)

      if ~exist('pulsocfg','var'), pulsocfg = struct(); end

      mzdat.data       = repmat({nan(1,3)}, [numel(mzdat.SeizureID),1]);
      mzdat.smoothdata = repmat({nan(1,3)}, [numel(mzdat.SeizureID),1]);
      pulso            = cell(numel(mzdat.SeizureID),2);
      t0               = nan (numel(mzdat.SeizureID),1);
      
      % Process pulsogram for each Seizure
      for zz = 1:numel(mzdat.mzeeg)

        if isempty(mzdat.mzeeg{zz}), continue; end

        chmask = chid == mzeeg{zz}.chlabel;
        if any(chmask)
          mzdat.org_data{zz}       = mzeeg{zz}.org_data(chmask,:);
          mzdat.eeg_timestamps{zz} = mzeeg{zz}.eeg_timestamps;
        end

        if isempty(mzdat.mzeeg{zz}), continue; end
        mzeeg = mzdat.mzeeg{zz};
        mzeeg.org_data = mzdat.org_data{zz};
        mzeeg = app.getPulsogram(mzeeg, pulsocfg);
       
        mzdat.data{zz}       = mzeeg.data;
        mzdat.smoothdata{zz} = mzeeg.smoothdata;
        pulso(zz,:)          = mzeeg.pulso;
        t0(zz)               = mzeeg.T0__sec;        
      end

      % Tidy up pulsogram data
      mzdat.pulso = cell(1,2);
      for pp = 1:2
        for ii = 1:size(pulso,1)
          if isempty(pulso{ii,pp})
            mzdat.pulso{pp}.psnip{ii}        = zeros(5,3);
            mzdat.pulso{pp}.pulseOn__sec{ii} = -1:1;
            mzdat.pulso{pp}.pulseT__ms{ii}   = -2:2;
            mzdat.pulso{pp}.mad(ii)          = 1;
            mzdat.pulso{pp}.threshold(ii)    = 0;
          else
            mzdat.pulso{pp}.psnip{ii}        = pulso{ii,pp}.psnip{1};
            mzdat.pulso{pp}.pulseOn__sec{ii} = pulso{ii,pp}.pulseOn__sec{1};
            mzdat.pulso{pp}.pulseT__ms{ii}   = pulso{ii,pp}.pulseT__ms;
            mzdat.pulso{pp}.mad(ii)          = pulso{ii,pp}.mad;
            mzdat.pulso{pp}.threshold(ii)    = pulso{ii,pp}.threshold;
          end
        end
      end
      mzdat.T0__sec     = t0;
      mzdat.rmcommonsig = false;
      
      mzdat.DivergentPoint__sec  = app.excel.(mzdat.ChannelID+"Div")  (app.mzdat.SeizureID) - t0;
      mzdat.ParoxysmalStart__sec = app.excel.(mzdat.ChannelID+"Parox")(app.mzdat.SeizureID) - t0;
      mzdat.EndTime__sec         = app.excel.(mzdat.ChannelID+"End")  (app.mzdat.SeizureID) - t0;
      
    end


    %% Save Scores to internal data store
    function commitScores(app, ~, ~)

      if isempty(app.excel), return; end

      if app.active_dat.DataType == "szmat" || app.active_dat.DataType == "seegmat"

        szid = string(app.active_dat.SeizureID);

        % Add new seizures to the excel
        if ~any(szid == app.excel.SeizureID)
          app.excel.SeizureID(end+1) = szid;
          app.excel.Properties.RowNames{end} = char(szid);          
        end          

        % Align scorer worksheet fields with combined worksheet
        if any(szid == app.excel_currscorer.SeizureID)
          app.excel_currscorer(szid,:)  = app.excel(szid,app.excel_currscorer.Properties.VariableNames);
        else            
          app.excel_currscorer(end+1,:) = app.excel(szid,app.excel_currscorer.Properties.VariableNames);
          app.excel_currscorer.Properties.RowNames{end} = char(szid);
        end

        % Update worksheets with latest timing
        modtime              = datetime();
        app.excel            = commitScores_SZ1(app.excel, modtime);
        app.excel_currscorer = commitScores_SZ1(app.excel_currscorer, modtime);
        app.dirty_excel      = true;
        app.ui.txt.excel.BackgroundColor    = app.ui.cmap.dirty;
        app.ui.btn.xls_save.BackgroundColor = app.ui.cmap.dirty;

        msgbox({'Seizure timing saved.','[Remember to save Excel file to keep.]'}, 'Seizure timing', 'Modal');

        % Update seizure list
        [~,idx] = ismember("*"+szid, app.ui.lst.szid.String);
        if idx > 0
          app.ui.lst.szid.String{idx} = char(szid);
        end
        
      elseif startsWith(app.active_dat.DataType,"mzeeg")

        szid = string(app.active_dat.SeizureID(app.active_dat.eeg_select));
        chid = string(app.active_dat.ChannelID);

        % Align scorer worksheet fields with combined worksheet
        missing_szid = szid(~ismember(szid, app.excel_currscorer.SeizureID));
        if ~isempty(missing_szid)
          new_table = app.excel(missing_szid,app.excel_currscorer.Properties.VariableNames);
          ch_fields = new_table.Properties.VariableNames;
          timing_fields = ch_fields(endsWith(new_table.Properties.VariableNames,["Div","Parox","End"]));
          rbtype_fields = ch_fields(endsWith(new_table.Properties.VariableNames,"RbType"));
          new_table{:,timing_fields} = 0;
          new_table{:,rbtype_fields} = "";     
          app.excel_currscorer = [app.excel_currscorer; new_table];
        end

        modtime              = datetime();
        app.excel            = commitScores_MZEEG(app.excel, modtime);
        app.excel_currscorer = commitScores_MZEEG(app.excel_currscorer, modtime);
        app.dirty_excel      = true;
        app.ui.txt.excel.BackgroundColor    = app.ui.cmap.dirty;
        app.ui.btn.xls_save.BackgroundColor = app.ui.cmap.dirty;

        msgbox({'Seizure timing saved.','[Remember to save Excel file to keep.]'}, 'Seizure timing', 'Modal');

      end

      % Update scorer data
      app.dirty_score = false;
      app.ui.btn.savesz.BackgroundColor = app.ui.cmap.ready;
      app.ui.txt.currscore.String   = sprintf('Current Markers (%s)', app.ui.txt.scorer.String);
      app.ui.txt.currscore.UserData = app.excel(szid,:); 
      for ss = 1:numel(app.ui.txt.scorers)
        if strcmp(app.ui.txt.scorers(ss).String,app.ui.txt.scorer.String)
          app.ui.txt.scorers(ss).UserData = app.excel_currscorer(szid,:);
          app.ui.txt.scorers(ss).ForegroundColor = 'k';
          break;
        end
      end  


      function xdat = commitScores_SZ1(xdat, modtime)

        % Save modification ID
        xdat.LastModDate(szid)    = modtime;
        xdat.LastModScorer(szid)  = string(app.ui.txt.scorer.String);

        % Save pulso configuration
        xdat.Pcfg_hicut(szid)     = app.ui.txt.cur_bandpass.UserData(1);
        xdat.Pcfg_locut(szid)     = app.ui.txt.cur_bandpass.UserData(2);
        xdat.Pcfg_threshold(szid) = app.ui.txt.cur_thresh.UserData;
        xdat.Pcfg_csrmode(szid)   = string(app.ui.txt.cur_commsig.String);

        % Update channel specific markers
        nCh      = size(app.active_dat.org_data,1);
        chlabels = app.ui.table.markers.Data(:,2);
        rb       = app.ui.table.markers.UserData(:,2) + app.active_dat.T0__sec;
        px       = app.ui.table.markers.UserData(:,3) + app.active_dat.T0__sec;
        szend    = app.ui.table.markers.UserData(:,4) + app.active_dat.T0__sec;
        rb_type  = string(app.ui.table.markers.Data(:,1));
  
        for ii = 1:nCh
          chname = chlabels{ii};
          xdat.([chname,'Div'])   (szid) = rb(ii);
          xdat.([chname,'Parox']) (szid) = px(ii);
          xdat.([chname,'End'])   (szid) = szend(ii);          
          xdat.([chname,'RbType'])(szid) = rb_type(ii);          
        end

      end

      function xdat = commitScores_MZEEG(xdat, modtime)

        % Save modification ID
        xdat.LastModDate(szid)     = modtime;
        xdat.LastModScorer(szid)   = string(app.ui.txt.scorer.String);

        % Update channel specific markers
        rb       = app.ui.table.markers.UserData(:,2) + app.active_dat.T0__sec(app.active_dat.eeg_select);
        px       = app.ui.table.markers.UserData(:,3) + app.active_dat.T0__sec(app.active_dat.eeg_select);
        szend    = app.ui.table.markers.UserData(:,4) + app.active_dat.T0__sec(app.active_dat.eeg_select);
        rb_type  = string(app.ui.table.markers.Data(:,1));

        xdat.(chid+"Div")   (szid(~isnan(rb)))      = rb(~isnan(rb));
        xdat.(chid+"Parox") (szid(~isnan(px)))      = px(~isnan(px));
        xdat.(chid+"End")   (szid(~isnan(szend)))   = szend(~isnan(szend));          
        xdat.(chid+"RbType")(szid)                  = rb_type;                  

      end

    end
   
    %%
    function closeFig(app, ~, ~)
      % check to save excel
      if app.dirty_score || app.dirty_excel
        rsp = questdlg('Data not saved. Closing App will lose all unsaved data. Continue?', 'Unsaved data', 'Continue', 'Cancel', 'Cancel');
        if strcmpi(rsp,'cancel'), return; end
      end
      % if confirmed
        closereq;
        delete(app);
      % end
    end



    %%
    function markeritem = addPulsoContextMenus(app, img, ch, idx)
      ax = img.Parent;
      cm = uicontextmenu(ancestor(ax,'figure'));

      markeritem(1) = uimenu(cm, 'Text', 'Set Reverberant Point',  'MenuSelectedFcn', {@app.setPulsoTimeMarker, img, ch, idx, "rb"});
      markeritem(2) = uimenu(cm, 'Text', 'Set Paroxysmal Point',   'MenuSelectedFcn', {@app.setPulsoTimeMarker, img, ch, idx, "px"});
      markeritem(3) = uimenu(cm, 'Text', 'Set Seizure End',        'MenuSelectedFcn', {@app.setPulsoTimeMarker, img, ch, idx, "szend"});
      markeritem(4) = uimenu(cm, 'Text', 'Zero Reverberant Phase', 'MenuSelectedFcn', {@app.setPulsoTimeMarker, img, ch, idx, "rp0"}, 'Separator', 'On');          
      markeritem(5) = uimenu(cm, 'Text', 'Zero Paroxysmal',        'MenuSelectedFcn', {@app.setPulsoTimeMarker, img, ch, idx, "px0"});          

      markeritem(6)  = uimenu(cm, 'Text', '++ Reverberant phase',   'MenuSelectedFcn', {@app.setRpType, ch, '++'}, 'Separator', 'On');          
      markeritem(7)  = uimenu(cm, 'Text', '-- Reverberant phase',   'MenuSelectedFcn', {@app.setRpType, ch, '--'});          
      markeritem(8)  = uimenu(cm, 'Text', '+- Reverberant phase',   'MenuSelectedFcn', {@app.setRpType, ch, '+-'});       
      markeritem(9)  = uimenu(cm, 'Text', '~  Paroxysmal only',     'MenuSelectedFcn', {@app.setRpType, ch, '~'}); 
      markeritem(10) = uimenu(cm, 'Text', '?  Undecided',           'MenuSelectedFcn', {@app.setRpType, ch, '?'}); 
      markeritem(11) = uimenu(cm, 'Text', 'No Response',            'MenuSelectedFcn', {@app.setRpType, ch, '.'}); 

      markeritem(12) = uimenu(cm, 'Text', 'Copy to Clipboard', 'Separator', 'on', 'MenuSelectedFcn', {@app.copyPlot, ax, "vector"});

      img.ContextMenu = cm;    

    end

    %%
    function markeritem = addEEGContextMenus(app, ax, ch)

      cm = uicontextmenu(ancestor(ax,'figure'));
      
      markeritem(1) = uimenu(cm, 'Text', 'Set Reverberant Point',  'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, ch, "rb"});
      markeritem(2) = uimenu(cm, 'Text', 'Set Paroxysmal Point',   'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, ch, "px"});
      markeritem(3) = uimenu(cm, 'Text', 'Set Seizure End',        'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, ch, "szend"});
      markeritem(4) = uimenu(cm, 'Text', 'Zero Reverberant Phase', 'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, ch, "rp0"}, 'Separator', 'On');          
      markeritem(5) = uimenu(cm, 'Text', 'Zero Paroxysmal',        'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, ch, "px0"});          

      menu(1)        = uimenu(cm, 'Text', 'Set for all (in view) ...', 'Separator', 'on');
      markeritem(6)  = uimenu(menu(1), 'Text', 'Set Common Pre-onset start',   'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, 0, "pre"});
      markeritem(7)  = uimenu(menu(1), 'Text', 'Set Common Reverberant Point', 'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, 0, "rb"});
      markeritem(8)  = uimenu(menu(1), 'Text', 'Set Common Paroxysmal Point',  'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, 0, "px"});
      markeritem(9)  = uimenu(menu(1), 'Text', 'Set Common Seizure End',       'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, 0, "szend"});
      markeritem(10) = uimenu(menu(1), 'Text', 'Zero All Reverberant Phases',  'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, 0, "rp0"}, 'Separator', 'On');          
      markeritem(11) = uimenu(menu(1), 'Text', 'Zero All Paroxysmal Phases',   'MenuSelectedFcn', {@app.setEEGTimeMarker, ax, 0, "px0"});          

      menu(2)        = uimenu(cm, 'Text', 'Copy to Clipboard', 'Separator', 'on', 'MenuSelectedFcn', {@app.copyPlot, ax, "vector"});
      
      ax.ContextMenu = cm;    

    end

    %%
    function setEEGTimeMarker(app, ~, ~, ax, ch, marker)
      curpt = get(ax,'CurrentPoint');
      switch marker
        case "pre"
          markeridx = 3;
        case {"rb","rp0"}
          markeridx = 4;
        case {"px","px0"}
          markeridx = 5;
        case "szend"
          markeridx = 6;
        otherwise
          return;
      end

      app.markMarkerTablePosition();
      if ch == 0        
        selrows = app.active_dat.eeg_select;
        if marker == "rp0"
          app.ui.table.markers.UserData(selrows,2) = app.ui.table.markers.UserData(selrows,3);
          app.setRpType([], [], selrows, '~');
        elseif marker == "px0"
          app.ui.table.markers.UserData(selrows,2:4) = 0;
          app.ui.table.markers.Data(selrows,4:6) = {'0.0'};
          app.setRpType([], [], selrows, '');
        else
          app.ui.table.markers.UserData(selrows,markeridx-2) = curpt(1);
        end
        app.ui.table.markers.Data(selrows,markeridx) = arrayfun(@(x) sprintf('%.1f',x), app.ui.table.markers.UserData(selrows,markeridx-2), 'UniformOutput', false);
        app.selectMarkerEditVal([], struct('Indices', [selrows(1) markeridx]));

      else
        % Select the corresponding entry in marker table for update
        app.selectMarkerEditVal([], struct('Indices', [ch markeridx]));
  
        % Update value
        if marker == "rp0"
          app.ui.num.markval.Value = app.ui.table.markers.UserData(ch,3);
          app.setRpType([], [], ch, '~');
        elseif marker == "px0"
          app.ui.num.markval.Value = 0;
          app.ui.table.markers.UserData(ch,2:4) = 0;
          app.ui.table.markers.Data{ch,4} = '0.0';
          app.ui.table.markers.Data{ch,5} = '0.0';
          app.ui.table.markers.Data{ch,6} = '0.0';
          app.setRpType([], [], ch, '.');
        else
          app.ui.num.markval.Value = curpt(1);
        end
      end
      app.resetMarkerTablePosition();

      app.updateMarkerEditVal();

    end

    %%
    function setPulsoTimeMarker(app, ~, ~, img, ch, idx, marker)
      curpt = get(img.Parent,'CurrentPoint');
      switch marker
        case "pre"
          markeridx = 3;
        case {"rb","rp0"}
          markeridx = 4;
        case {"px","px0"}
          markeridx = 5;
        case "szend"
          markeridx = 6;
        otherwise
          return;
      end

      % Select the corresponding entry in marker table for update
      app.selectMarkerEditVal([], struct('Indices', [ch markeridx]));

      % Update value
      app.markMarkerTablePosition();
      if marker == "rp0"
        app.ui.num.markval.Value = app.ui.table.markers.UserData(ch,3);
        app.setRpType([], [], ch, '~');
      elseif marker == "px0"
        app.ui.num.markval.Value = 0;
        app.ui.table.markers.UserData(ch,2:4) = 0;
        app.ui.table.markers.Data{ch,4} = '0.0';
        app.ui.table.markers.Data{ch,5} = '0.0';
        app.ui.table.markers.Data{ch,6} = '0.0';
        app.setRpType([], [], ch, '.');
      else
        xmode = string(app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value});
        if xmode == "T0-Px"
          xindex = round(curpt(1) - img.XData(1)) + 1;
          xtime  = app.active_dat.pulso{idx}.pulseOn__sec{ch}(xindex);
        else
          xtime  = curpt(1);
        end
        app.ui.num.markval.Value = xtime;
      end
      app.resetMarkerTablePosition();

      app.updateMarkerEditVal();

    end


    %%
    function setRpType(app, ~, ~, ch, type)
      app.markMarkerTablePosition();
      if isscalar(ch)
        app.ui.table.markers.Data{ch,1} = type; 
        % drawnow;
        % app.scroll2MarkerTableSelection([ch 1], numel(app.active_dat.eeg_select));
      else
        app.ui.table.markers.Data(ch,1) = {type}; 
        % drawnow;
        % app.scroll2MarkerTableSelection([ch(1) 1], numel(app.active_dat.eeg_select));
      end
      app.resetMarkerTablePosition();
      app.scroll2MarkerTableRow(ch);
      
      [~,plotch] = ismember(ch, app.active_dat.eeg_select);
      if ~isempty(plotch)
        plotch = plotch(plotch > 0);
        rbtxt = app.active_plots.markers.rbtype(plotch,:);
        [rbtxt.String] = deal([' ',type]); 
      end
      app.dirty_score = true; 
      app.ui.btn.savesz.BackgroundColor = app.ui.cmap.dirty;
    end


    function toggleRbType(app, src, evt)
      switch strtrim(src.String)
        case {'+-'}
          newtype = '++';
        case {'++'}
          newtype = '--';
        case {'--'}
          newtype = '?';
        case {'?'}
          newtype = '~';
        case {'~'}
          newtype = '.';
        otherwise
          newtype = '+-';
      end
      app.setRpType(src,evt,app.active_dat.eeg_select(src.UserData),newtype);      
    end

    %%
    function selectEEGGroup(app, src, evt)

      % Update EEG display channels selection
      eegselect = app.ui.lst.eeg_grp.String{app.ui.lst.eeg_grp.Value};
      switch eegselect
        case {'All'}
          app.dat.eeg_select = 1:size(app.dat.data,1);
          if isfield(app.dat,'rmcommonsig')
            app.dat.eeg_select = app.dat.eeg_select(1:end-1);
          end
        case {'Earliest 12'}
          mtimes = app.ui.table.markers.UserData;
          valid  = mtimes(:,4) ~= 0;
          tstart = min(mtimes(:,2:3),[],2);
          tstart(~valid) = Inf;
          [~,idx] = sort(tstart);
          app.dat.eeg_select = idx(1:min(12,numel(tstart)));
        case {'----'}
          return;
        otherwise
          eeggrp   = app.ui.lst.eeg_grp.Value - 3;
          eegsplit = app.ui.lst.eeg_grp.UserData;
          app.dat.eeg_select = eegsplit(eeggrp):eegsplit(eeggrp+1)-1;          
      end      

      % replot
      if ~isempty(evt)
        wb = waitbar(0,'Updating Plots ...', 'WindowStyle', 'modal');  
        app.plot();
        waitbar(0.5, wb);
        close(wb)
      end

      % Scroll marker table to the same location
      % app.scroll2MarkerTableSelection([app.dat.eeg_select(1) 1], numel(app.dat.eeg_select));
      app.scroll2MarkerTableRow(app.dat.eeg_select);
      
    end


    %%
    function refreshSpikes(app, src, evt)
      if isempty(app.active_dat), return; end
      if isempty(app.active_plots.img.pulso), return; end
      
      % message
      mb = msgbox('Spikes will refresh in the background.','Update Spikes','modal');
      waitfor(mb);
      app.active_plots.btn.plotspks.Enable = 'off';
      drawnow();

      app.plotSpikes(app.active_plots, app.active_dat, 1);
      app.plotSpikes(app.active_plots, app.active_dat, 2);
      app.updateSpkLims();
      
      % markers
      markers = app.ui.table.markers.UserData(app.active_dat.eeg_select,:);
      xmode   = string(app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value});      

      pulso   = app.active_dat.pulso;
      imgobj  = app.active_plots.img;
      plotobj = app.active_plots.plot;
      for channel = 1:size(markers,1)

        eegid = app.active_dat.eeg_select(channel);

        % Pulso markers
        for jj = 1:numel(pulso)

          xmark  = imgobj.pulso(channel,jj).Parent.UserData;
          xmark_ = [xmark.pre, xmark.rb, xmark.px, xmark.szend];

          % baseline subtraction
          if ~app.ui.chk.pulso_bsub.Value
            basespk = 0;
          else
            pre_idx(1) = xmark.pre;
            pre_idx(2) = xmark.endbs;
            if all(~isnan(pre_idx)) && diff(pre_idx)
              if xmode == "T0-Px"
                idx = pre_idx(1):pre_idx(2)-1;
              else
                idx = pulso{jj}.pulseOn__sec{eegid} >= pre_idx(1) & pulso{jj}.pulseOn__sec{eegid} < pre_idx(2);
              end
              basespk = mean(pulso{jj}.psnip{eegid}(:,idx),2);
            end
          end
          
          % Replot Spikes
          for xx = 1:3
            if numel(plotobj.spks(channel,xx,jj).UserData) == 2 && all(xmark_(xx+[0 1]) == plotobj.spks(channel,xx,jj).UserData(1:2))
              continue;
            end
            if xmode == "T0-Px"
              idx = xmark_(xx):(xmark_(xx+1)-1);
            else
              idx = pulso{jj}.pulseOn__sec{eegid} >= xmark_(xx) & pulso{jj}.pulseOn__sec{eegid} < xmark_(xx+1);
            end
            P   = pulso{jj}.psnip{eegid}(:,idx) - basespk;
            P   = P / pulso{jj}.mad(eegid);
            P(1,:) = nan;
            if iscell(pulso{jj}.pulseT__ms)
              tt = repmat(pulso{jj}.pulseT__ms{eegid}', 1, size(P,2));
            else
              tt = repmat(pulso{jj}.pulseT__ms', 1, size(P,2));
            end
            plotobj.spks  (channel,xx,jj).UserData = xmark_(xx+[0 1]);
            plotobj.spks  (channel,xx,jj).XData = tt(:);
            plotobj.spks  (channel,xx,jj).YData = P(:);
            plotobj.avgspk(channel,xx,jj).YData = mean(P,2);            
          end   
          
        end
        
      end

      % Mark as updated spikes
      app.active_plots.btn.plotspks.BackgroundColor = [1 1 1];
      app.active_plots.lay.eeg_hflex.Widths(3) = -2;
      app.active_plots.btn.plotspks.Enable = 'on';

    end


    %%
    % function scroll2MarkerTableSelection(app, selidx, range)
    % 
    %   jUIScrollPane = app.ui.jobj.table.markers;
    %   jUITable = jUIScrollPane.getapp.ui.jobj.table.markers.getView;
    % 
    %   % P = app.ui.jobj.table.markers.getViewPosition();      
    %   % drawnow();
    %   % app.ui.jobj.table.markers.setViewPosition(P);
    % 
    %   % fix scrolling issue
    %   if ~isempty(selidx)
    %     selidx = selidx(1,:);
    % 
    %     % disable callback
    %     cb = app.ui.table.markers.CellSelectionCallback;
    %     app.ui.table.markers.CellSelectionCallback = [];
    % 
    %     % Select cell programmatically      
    %     selrow = jUITable.getSelectedRow();
    %     if selrow ~= selidx(1)-1
    %       jUITable.changeSelection(selidx(1)-1,selidx(2)-1, false, false);
    %       drawnow;
    %     end
    %     if exist('range','var')
    %       if isscalar(range), range = selidx(1) + [0 range-1]; end
    %       jUITable.getCellRect(range(1)-1, 0, true);
    %       jUITable.getCellRect(range(2)-1, 0, true);
    %       jUITable.scrollRectToVisible(jUITable.getCellRect(range(1)-1, 0, true));
    %       jUITable.scrollRectToVisible(jUITable.getCellRect(range(2)-1, 0, true));
    %       drawnow;
    %     end
    % 
    %     app.ui.table.markers.CellSelectionCallback = cb;
    % 
    %   elseif exist('range','var') && numel(range) >= 2
    %       jUITable.getCellRect(range(1)-1, 0, true);
    %       jUITable.getCellRect(range(2)-1, 0, true);
    %       jUITable.scrollRectToVisible(jUITable.getCellRect(range(1)-1, 0, true));
    %       jUITable.scrollRectToVisible(jUITable.getCellRect(range(2)-1, 0, true));
    %       drawnow;
    % 
    %   end
    % 
    % end

    %%
    function toggleScorer(app,src,evt)
      currobj = src.CurrentObject;
      evtname = evt.EventName;
      if ~isempty(currobj) && any(currobj == app.ui.txt.scorers)
        switch evtname
          case {'WindowMouseRelease'}
            currobj.BackgroundColor = [0.9 0.9 0.9];
            app.toggleMarkers("reset");
          case {'WindowMousePress'}
            currobj.BackgroundColor = [0.9 1 0.9];
            app.toggleMarkers(currobj.UserData);
        end
      end
    end


    %%
    function replaceMarkerTable(app, src)

      if isempty(src.UserData), return; end

      ts = app.loadMarkerTiming(src.UserData);
      app.initMarkersTable(ts.chlabels, ts.pre, ts.rb, ts.px, ts.szend, ts.rb_type);

      if height(src.UserData) == 1
        if ~ismissing(src.UserData.LastModScorer) && src.UserData.LastModScorer ~= ""
          app.ui.txt.currscore.String = sprintf('Current Markers (%s)', src.UserData.LastModScorer);
        else
          app.ui.txt.currscore.String = 'Current Markers';
        end
      end
      app.updateMarkerTable();

      if src == app.ui.txt.currscore
        app.dirty_score = false;
        app.ui.btn.savesz.BackgroundColor = app.ui.cmap.ready;        
      end
      
    end


    %%
    function ts = loadMarkerTiming(app, tdat, eeg_select, tdat_only)

      if isempty(tdat)
        tdat = table();
      end

      if ~exist('eeg_select','var')
        eeg_select = 1:size(app.ui.table.markers.Data,1);
      end

      if ~exist('tdat_only','var')
        tdat_only = false;
      end

      switch app.active_plots
        case app.ui.sz1
          ts = app.loadMarkerTiming_SZ1(tdat, eeg_select, tdat_only);
        case app.ui.mz
          ts = app.loadMarkerTiming_MZEEG(tdat, eeg_select, tdat_only);
      end

    end

    function ts = loadMarkerTiming_SZ1(app, tdat, eeg_select, tdat_only)
          
      if isempty(tdat)
        tdat = table();
      end

      if ~exist('eeg_select','var')
        eeg_select = 1:size(app.ui.table.markers.Data,1);
      end

      if ~exist('tdat_only','var')
        tdat_only = false;
      end

      % use uitable values as default
      ts          = struct();
      ts.chlabels = app.ui.table.markers.Data(eeg_select,2);
      ts.nCh      = numel(ts.chlabels);
      ts.rb_type  = repmat("~",ts.nCh,1);

      if tdat_only
        ts.pre      = nan(ts.nCh,1);
        ts.rb       = nan(ts.nCh,1);
        ts.px       = nan(ts.nCh,1);
        ts.szend    = nan(ts.nCh,1);
      else
        markers     = app.ui.table.markers.UserData(eeg_select,:);
        ts.pre      = markers(:,1) + app.dat.T0__sec;
        ts.rb       = markers(:,2) + app.dat.T0__sec;
        ts.px       = markers(:,3) + app.dat.T0__sec;
        ts.szend    = markers(:,4) + app.dat.T0__sec;
      end

      % update from excel table
      table_fields = tdat.Properties.VariableNames;
      for ii = 1:ts.nCh
        chname = ts.chlabels{ii};
        if ismember([chname,'Div'], table_fields) && tdat.([chname,'Div']) > 0
          ts.rb(ii)  = tdat.([chname,'Div']);
        end
        if ismember([chname,'Parox'], table_fields) && tdat.([chname,'Parox']) > 0
          ts.px(ii) = tdat.([chname,'Parox']);
        end
        if ismember([chname,'End'], table_fields) && tdat.([chname,'End']) > 0
          ts.szend(ii) = tdat.([chname,'End']);
        end        
        if ismember(chname, table_fields)
          ts.rb_type(ii) = "+-";
        end        
        if ismember([chname,'RbType'], table_fields) && ~ismissing(tdat.([chname,'RbType']))
          ts.rb_type(ii) = tdat.([chname,'RbType']);
        end
      end

      if ismember('ClinicalOnsetAdjust__sec',table_fields) && ismember('ClinicalOnset__sec',table_fields)
        ts.t0 = tdat.ClinicalOnset__sec + tdat.ClinicalOnsetAdjust__sec;
      elseif ismember('BehaviorStart__sec',table_fields) && tdat.BehaviorStart__sec > 0
        ts.t0 = tdat.BehaviorStart__sec;
      else
        ts.t0 = nan;
      end
      if isnan(ts.t0), ts.t0 = app.dat.T0__sec; end

      ts.pre(:) = min([ts.rb;ts.px]) - 300;
      ts.pre    = ts.pre     - ts.t0;
      ts.rb     = ts.rb      - ts.t0;
      ts.px     = ts.px      - ts.t0;
      ts.szend  = ts.szend   - ts.t0;

    end

    function ts = loadMarkerTiming_MZEEG(app, tdat, eeg_select, tdat_only)    
      
      if isempty(tdat)
        tdat = table();
      end

      if ~exist('eeg_select','var')
        eeg_select = 1:size(app.ui.table.markers.Data,1);
      end

      if ~exist('tdat_only','var')
        tdat_only = false;
      end

      % use uitable values as default
      ts          = struct();
      ts.chlabels = app.ui.table.markers.Data(eeg_select,2);
      ts.nCh      = numel(ts.chlabels);
      ts.rb_type  = repmat("~",ts.nCh,1);

      if tdat_only
        ts.pre      = nan(ts.nCh,1);
        ts.rb       = nan(ts.nCh,1);
        ts.px       = nan(ts.nCh,1);
        ts.szend    = nan(ts.nCh,1);
      else
        markers     = app.ui.table.markers.UserData(eeg_select,:);
        ts.pre      = markers(:,1);
        ts.rb       = markers(:,2);
        ts.px       = markers(:,3);
        ts.szend    = markers(:,4);
      end

      if isempty(tdat), return; end

      % Calculate T0
      table_fields = tdat.Properties.VariableNames;      
      if ismember('ClinicalOnset__sec',table_fields)
        if ismember('ClinicalOnsetAdjust__sec',table_fields)
          ts.t0 = tdat.ClinicalOnset__sec + tdat.ClinicalOnsetAdjust__sec;
        else
          ts.t0 = tdat.ClinicalOnset__sec;
        end
      elseif ismember('BehaviorStart__sec',table_fields)
        ts.t0 = tdat.BehaviorStart__sec;
      else
        ts.t0 = nan(height(tdat),1);
      end
      nonvalid_t0 = isnan(ts.t0) | ts.t0 < 0;
      ts.t0(nonvalid_t0) = app.mzdat.T0__sec(nonvalid_t0);
      
      % update from excel table
      rb_    = tdat.(app.mzdat.ChannelID+"Div");
      px_    = tdat.(app.mzdat.ChannelID+"Parox");
      szend_ = tdat.(app.mzdat.ChannelID+"End");
      ts.rb_type = tdat.(app.mzdat.ChannelID+"RbType");
      
      ts.rb(rb_>0)       = rb_(rb_>0)       - ts.t0(rb_>0);
      ts.px(px_>0)       = px_(px_>0)       - ts.t0(px_>0);
      ts.szend(szend_>0) = szend_(szend_>0) - ts.t0(szend_>0);
      ts.pre = min([ts.rb,ts.px],[],2) - 300;

    end

    %%
    function toggleMarkers(app, tdat)

      if isempty(app.active_plots) || isempty(app.active_plots.img.pulso), return; end
      if ~exist('tdat','var'), tdat = table(); end

      if isstring(tdat)
        % plot uitable values
        ts = app.loadMarkerTiming(table(), app.active_dat.eeg_select);    

      else
        % plot scorer specific values
        ts = app.loadMarkerTiming(tdat, app.active_dat.eeg_select, true);
      end
      
      pulso   = app.active_dat.pulso;
      mobj    = app.active_plots.markers;
      imgobj  = app.active_plots.img;
      for channel = 1:ts.nCh

        eegid = app.active_dat.eeg_select(channel);

        % EEG markers
        mobj.segline(channel,3,1).XData = [ts.pre(channel) ts.rb(channel)];
        mobj.segline(channel,3,2).XData = [ts.rb(channel)  ts.px(channel)];
        mobj.segline(channel,3,3).XData = [ts.px(channel)  ts.szend(channel)];
          
        mobj.xline  (channel,3,1).Value = ts.rb   (channel);
        mobj.xline  (channel,3,2).Value = ts.px   (channel);
        mobj.xline  (channel,3,3).Value = ts.szend(channel);

        % Pulso markers
        xmode = string(app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value});
        for jj = 1:numel(pulso)

          xx = imgobj.pulso(channel,jj).XData;
          if isempty(xx), continue; end

          xmark = [ts.pre(channel) ts.rb(channel) ts.px(channel) ts.szend(channel)];
          if xmode == "T0-Px"
            xx    = xx - xx(1) + 1;
            xmark = interp1(pulso{jj}.pulseOn__sec{eegid}, xx, xmark, 'nearest', 1);
          end

          % Update markers
          xref  = imgobj.pulso(channel,jj).Parent.UserData.zero;
          mobj.segline(channel,jj,1).XData = [xmark(1) xmark(2)] - xref;
          mobj.segline(channel,jj,2).XData = [xmark(2) xmark(3)] - xref;
          mobj.segline(channel,jj,3).XData = [xmark(3) xmark(4)] - xref;

          mobj.xline  (channel,jj,1).Value = xmark(2) - xref;
          mobj.xline  (channel,jj,2).Value = xmark(3) - xref;
          mobj.xline  (channel,jj,3).Value = xmark(4) - xref;
          
        end
        
      end
      
    end

    %% copyPLot
    function copyPlot(app, src, evt, ax, mode)
      copygraphics(ax, 'ContentType', mode)
    end

    %% Hack to make ScrollingPanel align to the top of the space
    function updateScrollPaneSize(app, src, evt)
      if isempty(app.active_plots), return; end

      drawnow();
      plot_height = app.active_plots.lay.eeg_scroll.Height;
      app.ui.tab.main_eeg.Units = 'pixels';      
      available_height = app.ui.tab.main_eeg.Position(4) - 50;
      if plot_height > 0 && plot_height < available_height
        app.active_plots.lay.eeg_vbox.Heights(2) = plot_height;
        app.active_plots.lay.eeg_vbox.Heights(3) = -1;
      else
        app.active_plots.lay.eeg_vbox.Heights(2) = -1;
        app.active_plots.lay.eeg_vbox.Heights(3) = 0;
      end
      % app.ui.lay.eeg_vbox.Heights
    end

    %%
    function getSummary(app, src, evt)
      
      if isempty(app.excel), return; end

      sbj      = string(strtok(app.ui.lst.sum_mouse.String{app.ui.lst.sum_mouse.Value}));
      scorer   = app.ui.lst.sum_scorer.String{app.ui.lst.sum_scorer.Value};
      sum_mode = app.ui.lst.sum_mode.String{app.ui.lst.sum_mode.Value};

      % Select data source based on selected scorer
      fulldat = app.excel;
      switch scorer
        case {'Current'}
          sbjdat = app.excel;

        case {app.ui.txt.scorer.String}
          sbjdat = app.excel_currscorer;
          onset_vars = app.excel.Properties.VariableNames(startsWith(app.excel.Properties.VariableNames,["Clinical","Behavior"]));
          sbjdat = outerjoin(sbjdat(:,~ismember(sbjdat.Properties.VariableNames,onset_vars)), ...
            app.excel(:,["SeizureID",onset_vars]), ...
            'Type', 'right', 'Keys', 'SeizureID', 'MergeKeys', 1);
          sbjdat.Properties.RowNames = sbjdat.SeizureID;

        otherwise            
          sbjdat = app.excel_allscorers.(scorer);          
          onset_vars = app.excel.Properties.VariableNames(startsWith(app.excel.Properties.VariableNames,["Clinical","Behavior"]));
          sbjdat = outerjoin(sbjdat(:,~ismember(sbjdat.Properties.VariableNames,onset_vars)), ...
            app.excel(:,["SeizureID",onset_vars]), ...
            'Type', 'righ', 'Keys', 'SeizureID', 'MergeKeys', 1);
          sbjdat.Properties.RowNames = sbjdat.SeizureID;

      end

      % Basic data extraction
      if ~ismember('SubjectID',sbjdat.Properties.VariableNames)
        sbjdat.SubjectID = strtok(extractAfter(sbjdat.SeizureID,"SZ_"),'_');
      end
      sbjdat = sbjdat(sbjdat.SubjectID == sbj, :);
      rpdat  = sbjdat(:, endsWith(sbjdat.Properties.VariableNames,'RbType'));
      valid  = varfun(@(x) ~all(ismissing(x)), rpdat, "OutputFormat","uniform");
      rpdat  = rpdat(:, valid);
      rpdat.Properties.VariableNames = strrep(extractBefore(rpdat.Properties.VariableNames,'RbType'),'_','-');
      rpdat  = rpdat(:,app.sortChannels(rpdat.Properties.VariableNames,"-"));
      
      % Specific calculations
      switch sum_mode
        case {'RP Type'}
          sumdat = rpdat;
          if isempty(sumdat), sumdat.X(:) = ""; end
          app.ui.table.summary.Data = cellstr(sumdat{:,:});
          app.ui.table.summary.ColumnWidth = {30};
        case {'RP Time'}
          sumdat = sbjdat(:, endsWith(sbjdat.Properties.VariableNames,'Div'));
          sumdat.Properties.VariableNames = strrep(extractBefore(sumdat.Properties.VariableNames,'Div'),'_','-');          
          if isempty(rpdat)
            sumdat = rpdat;
            sumdat.X(:) = "";
            app.ui.table.summary.Data = cellstr(sumdat{:,:});
          else
            sumdat = sumdat(:, rpdat.Properties.VariableNames);
            if ismember('ClinicalOnset__sec',sbjdat.Properties.VariableNames)
              szon = sbjdat.ClinicalOnset__sec + sbjdat.ClinicalOnsetAdjust__sec;
            else
              szon = sbjdat.BehaviorStart__sec;
            end
            if ~isempty(rpdat)
              arry   = sumdat{:,:};
              arry   = arry - szon;
              arry(rpdat{:,:} == ".") = nan;
              sumdat{:,:} = arry;
            end
            tstr = arrayfun(@(x) sprintf('%.1f',x), sumdat{:,:}, 'UniformOutput', false);          
            app.ui.table.summary.Data = strrep(tstr,'NaN','');
          end
          app.ui.table.summary.ColumnWidth = {40};
      end
      app.ui.table.summary.UserData    = struct('sumtable',sumdat, 'sbj',sbj, 'scorer', scorer, 'mode',sum_mode);
      app.ui.table.summary.ColumnName  = multiline_colnames(sumdat.Properties.VariableNames);
      app.ui.table.summary.RowName     = sumdat.Properties.RowNames;

      %
      function colnames = multiline_colnames(colnames)
        colnames = cellfun(@(x) ['<html>',strrep(x,'-','<br>')], colnames, 'UniformOutput', false);
      end

    end

    %%
    function exportSummary(app, src, evt)
      if isempty(app.ui.table.summary.UserData), return; end
      db_xls = app.ui.btn.xls_save.UserData;
      [xlsfile, pathname] = uiputfile({'*.xls; *.xlsx'}, 'Save Excel', fileparts(db_xls));
      if xlsfile(1) == 0, return; end
      outfile = fullfile(pathname,xlsfile);

      % Update excel
      sumdata = app.ui.table.summary.UserData;
      sumdata.rowname = table(sumdata.sumtable.Properties.RowNames(:),'VariableNames', {'RowName'});
      writetable([sumdata.rowname,sumdata.sumtable], outfile, ...
        'Sheet', sprintf('%s (%s | %s)',sumdata.sbj,sumdata.scorer,sumdata.mode), ...
        'WriteMode', 'overwritesheet');
    end

    %%
    function selectPulsoXmode(app, src, evt)
      if isempty(app.active_dat), return; end

      % replot Pulso
      wb = waitbar(1/3, 'Replotting ...', 'WindowStyle', 'modal');

      app.plotPulso (app.active_plots,  app.active_dat, 1);
      app.plotPulso (app.active_plots,  app.active_dat, 2);
      app.updatePulsoLims();
      app.updateMarkers();    

      waitbar(1, wb);
      close(wb);
    end

    %%
    function reviewMainTabChange(app, src, evt)
      ESTR  = ["off","on"];
      ESTRi = ["off","inactive"];
      
      if isempty(app.active_plots), return; end

      switch evt.NewValue
        case app.ui.tab.main_eeg
          en = app.active_plots ~= app.ui.mz;
          setEnable_PulsoCfg(en)
          setEnable_MarkerTable(en)
          setEnable_plotCfg(en)

        case app.ui.tab.main_mzeeg
          en = app.active_plots ~= app.ui.sz1;
          setEnable_PulsoCfg(en)
          setEnable_MarkerTable(en)
          setEnable_plotCfg(en)
          
      end

      function setEnable_PulsoCfg(en)
        app.ui.btn.pulso.Enable     = ESTR(en+1);
        app.ui.num.locut.Enabled    = en;
        app.ui.num.hicut.Enabled    = en;
        app.ui.num.presnip.Enabled  = en;
        app.ui.num.postsnip.Enabled = en;
        app.ui.num.thresh.Enabled   = en;
        if app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value} == "T0-Px"
          app.ui.lst.commsig.Enable = ESTR(en+1);
        else
          app.ui.lst.commsig.Enable = 'off';
        end
      end

      function setEnable_MarkerTable(en)
        app.ui.table.markers.Enable  = ESTR(en+1);
        app.ui.txt.currscore.Enable  = ESTRi(en+1);
        app.ui.num.markval.Enabled   = en;
        scorers = app.ui.txt.scorers;
        [scorers.Enable]  = deal(ESTRi(en+1));
      end

      function setEnable_plotCfg(en)
        app.ui.lst.pulso_xmod.Enable  = ESTR(en+1);
        app.ui.chk.pulso_bsub.Enable  = ESTR(en+1);
        app.ui.btn.eeg_xleft.Enable   = ESTR(en+1);
        app.ui.btn.eeg_xright.Enable  = ESTR(en+1);
        app.ui.btn.eeg_ydown.Enable   = ESTR(en+1);
        app.ui.btn.eeg_yup.Enable     = ESTR(en+1);
        app.ui.btn.pulso_xin.Enable   = ESTR(en+1);
        app.ui.btn.pulso_xout.Enable  = ESTR(en+1);
        app.ui.btn.pulso_ydown.Enable = ESTR(en+1);
        app.ui.btn.pulso_yup.Enable   = ESTR(en+1);
        app.ui.btn.pulso_cin.Enable   = ESTR(en+1);
        app.ui.btn.pulso_cout.Enable  = ESTR(en+1);
        app.ui.btn.spks_xleft.Enable  = ESTR(en+1);
        app.ui.btn.spks_xright.Enable = ESTR(en+1);
        app.ui.btn.spks_ydown.Enable  = ESTR(en+1);
        app.ui.btn.spks_yup.Enable    = ESTR(en+1);
        app.ui.num.tileheight.Enabled = en;
        app.ui.num.eeg_xmin.Enabled   = en;
        app.ui.num.eeg_xmax.Enabled   = en;
        app.ui.num.eeg_ymin.Enabled   = en;
        app.ui.num.eeg_ymax.Enabled   = en;
        if app.ui.lst.pulso_xmod.String{app.ui.lst.pulso_xmod.Value} == "T0-Px"
          app.ui.num.pulso_xmin.Enabled = en;
          app.ui.num.pulso_xmax.Enabled = en;
        else
          app.ui.num.pulso_xmin.Enabled = 0;
          app.ui.num.pulso_xmax.Enabled = 0;
        end
        app.ui.num.pulso_ymin.Enabled = en;
        app.ui.num.pulso_ymax.Enabled = en;
        app.ui.num.pulso_cmin.Enabled = en;
        app.ui.num.pulso_cmax.Enabled = en;
        app.ui.num.pulso_sm.Enabled   = en;
        app.ui.num.spks_xmin.Enabled  = en;
        app.ui.num.spks_xmax.Enabled  = en;
        app.ui.num.spks_ymin.Enabled  = en;
        app.ui.num.spks_ymax.Enabled  = en;
      end
      
    end

    %%
    function setActivePlots(app, mode)
      switch mode
        case "sz1"
          app.active_plots = app.ui.sz1;
          app.active_dat   = app.dat;
          app.ui.lst.eeg_grp.Enable             = 'on';
          app.ui.lst.commsig.Enable             = 'on';
          app.ui.btn.plotspks.Enable            = 'on';
          app.ui.lst.mzchannel.Enable           = 'off';
          app.ui.btn.mzloadsz.Enable            = 'off';
          app.ui.btn.mzplotspks.Enable          = 'off';
          app.ui.tab.main_eeg.ForegroundColor   = 'k';
          app.ui.pan.eeg.ForegroundColor        = 'k';
          app.ui.pan.pulso_p.ForegroundColor    = 'k';
          app.ui.pan.pulso_n.ForegroundColor    = 'k';
          app.ui.pan.spikes_p.ForegroundColor   = 'k';
          app.ui.pan.spikes_n.ForegroundColor   = 'k';
          app.ui.tab.main_mzeeg.ForegroundColor = [0.5 0.5 0.5];
          app.ui.pan.mzeeg.ForegroundColor      = [0.5 0.5 0.5];
          app.ui.pan.mzpulso_p.ForegroundColor  = [0.5 0.5 0.5];
          app.ui.pan.mzpulso_n.ForegroundColor  = [0.5 0.5 0.5];
          app.ui.pan.mzspikes_p.ForegroundColor = [0.5 0.5 0.5];
          app.ui.pan.mzspikes_n.ForegroundColor = [0.5 0.5 0.5];
          app.reviewMainTabChange([], struct('NewValue',app.ui.tab.main_eeg))
          
        case "mz"
          app.active_plots = app.ui.mz;
          app.active_dat   = app.mzdat;
          app.ui.lst.eeg_grp.Enable             = 'off';
          app.ui.lst.commsig.Enable             = 'off';
          app.ui.btn.plotspks.Enable            = 'off';
          app.ui.lst.mzchannel.Enable           = 'on';
          app.ui.btn.mzloadsz.Enable            = 'on';
          app.ui.btn.mzplotspks.Enable          = 'on';
          app.ui.tab.main_eeg.ForegroundColor   = [0.5 0.5 0.5];
          app.ui.pan.eeg.ForegroundColor        = [0.5 0.5 0.5];
          app.ui.pan.pulso_p.ForegroundColor    = [0.5 0.5 0.5];
          app.ui.pan.pulso_n.ForegroundColor    = [0.5 0.5 0.5];
          app.ui.pan.spikes_p.ForegroundColor   = [0.5 0.5 0.5];
          app.ui.pan.spikes_n.ForegroundColor   = [0.5 0.5 0.5];
          app.ui.tab.main_mzeeg.ForegroundColor = 'k';
          app.ui.pan.mzeeg.ForegroundColor      = 'k';
          app.ui.pan.mzpulso_p.ForegroundColor  = 'k';
          app.ui.pan.mzpulso_n.ForegroundColor  = 'k';
          app.ui.pan.mzspikes_p.ForegroundColor = 'k';
          app.ui.pan.mzspikes_n.ForegroundColor = 'k';
          app.reviewMainTabChange([], struct('NewValue',app.ui.tab.main_mzeeg))

        otherwise
          app.active_plots = [];
          app.active_dat   = [];
          app.ui.tab.main_eeg.ForegroundColor   = 'k';
          app.ui.tab.main_mzeeg.ForegroundColor = 'k';
      end         
    end

    %%
    function markMarkerTablePosition(app)
      app.marker_table_position = app.ui.jobj.table.markers.getViewPosition(); 
    end

    function resetMarkerTablePosition(app)
      viewport = app.ui.jobj.table.markers;
      % drawnow();
      viewport.setViewPosition(app.marker_table_position);      
    end

    function scroll2MarkerTableRow(app, row)
      viewport = app.ui.jobj.table.markers;
      jtable   = javaObjectEDT(viewport.getView);
      drawnow();
      jtable.scrollRowToVisible(row(end)-1);
      jtable.scrollRowToVisible(row(1)-1);
    end

    function selectMarkerTableRow(app, row, col)
      viewport = app.ui.jobj.table.markers;
      jtable   = javaObjectEDT(viewport.getView);
      jtable.scrollRowToVisible(row(end)-1);
      jtable.scrollRowToVisible(row(1)-1);
      drawnow();
      jtable.changeSelection(row(1)-1,col-1, false, false);
    end
    
  end

  methods (Static)

    %%
    function Sp = loadSzDat(szdat)

      disp('Reading SzDat MAT file ...');

      FF = fieldnames(szdat);
      eegfields = "EEG"+(2:100)';
      eegfields = ["EEG"; eegfields(ismember(eegfields,FF))];
      eeg_data  = arrayfun(@(x) szdat.(x).EEG_filt, eegfields, 'UniformOutput', false);
      eeg_data  = cat(1, eeg_data{:});

      nan_indices = isnan(eeg_data);
      eeg_data(nan_indices) = 0;

      if ~ismember('DivergentPoint__sec',FF)
        szdat.DivergentPoint__sec = szdat.OnsetPatternStart__sec;
      end

      Sp = struct();
      Sp.DataType             = "szmat";
      Sp.SeizureID            = szdat.SeizureID;
      if szdat.RacineScore
        Sp.T0__sec            = szdat.BehaviorStart__sec;
      else
        Sp.T0__sec            = szdat.ParoxysmalStart__sec;
      end
      Sp.DivergentPoint__sec  = szdat.DivergentPoint__sec  - Sp.T0__sec;
      Sp.ParoxysmalStart__sec = szdat.ParoxysmalStart__sec - Sp.T0__sec;
      Sp.EndTime__sec         = szdat.EndTime__sec         - Sp.T0__sec;

      Sp.data                 = eeg_data;     
      Sp.fs                   = szdat.EEGfs__hz;    
      Sp.org_eeg_timestamps   = szdat.EEG_timestamp;
      Sp.eeg_timestamps       = Sp.org_eeg_timestamps - Sp.T0__sec;
      Sp.eeg_select           = 1:size(Sp.data,1);
      Sp.chlabel              = "Ch"+Sp.eeg_select;      
      Sp.org_data             = Sp.data;
      Sp.org_chlabel          = Sp.chlabel;
      
    end

    %%
    function Sp = loadEmorySEEGDat(seegdat)

      disp('Reading Emory SEEG MAT file ...');

      eegdat = seegdat.EEG;
      
      % Bipolar referencing
      chlabels  = string(seegdat.label);
      newlabels = {};
      neweeg    = {};
      pageid    = 0;
      pagech    = 1;
      prv = "";
      for ii = 1:numel(chlabels)
        pre = extractBefore(chlabels(ii),digitsPattern);
        if ismissing(pre)
          pageid = pageid + 1;          
          pagech = 1;
          neweeg{pageid}(pagech,:) = eegdat(ii,:);
          newlabels{pageid}(pagech) = chlabels(ii);
          pre    = chlabels(ii);
        elseif pre == prv
          neweeg{pageid}(pagech,:) = eegdat(ii,:) - eegdat(ii-1,:);
          newlabels{pageid}(pagech) = chlabels(ii) + "_" + chlabels(ii-1);
          pagech = pagech + 1;
        else
          pageid = pageid + 1;
          pagech = 1;
        end
        prv = pre;
      end
      eeggrps = cellfun(@numel, newlabels);
      eeggrps = cumsum(eeggrps);
      eeggrps = [1, eeggrps(1:end)+1];

      % Hipass
      % neweeg = cellfun(@(x) x - mean(x,2), neweeg, 'UniformOutput', false);  % common reference with the same insert
      eegdat = cat(1,neweeg{:});
      eegdat = eegdat - mean(eegdat,2,"omitnan");
      eegdat(isnan(eegdat)) = 0;  % some data has nan's
      eegdat = highpass(eegdat', 3, seegdat.EEGfs__hz)';
      eegdat = eegdat / 1e6;

      Sp = struct();
      Sp.DataType             = "seegmat";
      Sp.SeizureID            = seegdat.SeizureID;
      Sp.ClinicalOnset__sec   = seegdat.ClinicalOnset__sec;
      Sp.T0__sec              = Sp.ClinicalOnset__sec;
      Sp.DivergentPoint__sec  = seegdat.DivergentPoint__sec  - Sp.T0__sec;
      Sp.ParoxysmalStart__sec = seegdat.ParoxysmalStart__sec - Sp.T0__sec;
      Sp.EndTime__sec         = seegdat.EndTime__sec         - Sp.T0__sec;

      Sp.data               = eegdat;   
      Sp.org_data           = Sp.data;
      Sp.org_eeg_timestamps = seegdat.EEG_timestamp;
      Sp.org_chlabel        = [newlabels{:}];
      Sp.fs                 = seegdat.EEGfs__hz;  
      Sp.eeg_timestamps     = Sp.org_eeg_timestamps - Sp.T0__sec;
      Sp.chlabel            = Sp.org_chlabel;
      Sp.chlabel_grp        = newlabels;
      Sp.eeggrp_ind         = eeggrps;
      
    end

    %%
    function [sidx, chtable] = sortChannels(chlist,delim)
      chlead = extractBefore(chlist+"0",digitsPattern);
      chnum  = cellfun(@(x) cellfun(@(y) str2double(extractAfter(y,lettersPattern)), strsplit(x+delim,delim)), chlist+delim, 'UniformOutput', false);
      chnum1 = cellfun(@(x) x(1), chnum);
      chnum2 = cellfun(@(x) x(2), chnum);
      chtable = table(chlead(:), chnum1(:), chnum2(:), chlist(:), 'VariableNames', {'Lead','Ch1','Ch2','FullName'});
      [chtable, sidx] = sortrows(chtable);
    end
    
  end

end