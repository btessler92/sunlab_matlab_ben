classdef SzComparator < handle
  
  %% TODO
  %   - Refresh seizure button
  
  properties (Constant)
    VERSION = 'SzComparator v1.2.3, 2024.11.4';
    FIGSIZE = [1100 600];
    BGCOLOR = [0.94 0.94 0.94];
    AXES_STYLE      = {'ActivePositionProperty', 'position', 'FontSize', 8};     
    LABEL_STYLE     = {'FontSize', 9, 'FontWeight', 'bold', 'HorizontalAlignment', 'right'};
    ONBUTTON_STYLE  = {'FontWeight', 'bold',   'FontAngle', 'Italic', 'ForegroundColor', 'w', 'BackgroundColor', 'k'};
    OFFBUTTON_STYLE = {'FontWeight', 'normal', 'FontAngle', 'normal', 'ForegroundColor', 'k', 'BackgroundColor', 'w'};
    SZTYPELIST      = {'Unclassified','HYP','HYP-d','LVF','HYP-LVF','FSO', ...
                       'ChR2-Mild','ChR2-Intense','KA-IIS','KA-LVF-Burst',...
                       'Unclear','Unknown','No-seizure'};
  end
    
  properties (SetAccess=protected)
    ui;
    db;
    szlist = table();
    is_valid logical = false;
    error    string  = "";
  end
  
  methods
    function app = SzComparator(db, szid)
      
      % Load seizure
      if isempty(db)
        app.error = "Invalid Database"; 
        return; 
      end

      app.db = db;
      app.loadSeizure(szid);
      if isempty(app.szlist), return; end
      
      app.initUI();
      app.fillUISeizureInfo();
      app.plotSeizure();
      app.ui.fig.Visible = 'on';
      app.is_valid = true;
      
    end
    
  end
  
  methods (Access=protected)

    function closeFig(app, src, event)
%       confirmed = app.confirmCloseReq();
%       if confirmed
        closereq;
        delete(app);
%       end
    end
    
    function confirmed = confirmCloseReq(app)
      confirmed = true;
      if ~isempty(app.szlock)
        resp = questdlg( ...
          'Scoreboard changes will be lost. Continue?', 'Close', ...
          'Close Figure', 'Cancel', 'Cancel');
        if ~strcmp(resp,'Close Figure')
          confirmed = false;
          return; 
        end
        app.unlockSeizureFile();
      end
    end
    
    function en = ENABLE(app, val)
      en = {'off','on'};
      en = en{val+1};
    end
    
    function loadSeizure(app, szid)
      if isempty(szid) || isempty(app.db), return; end

      szid   = string(szid);      
      szlist = cell(size(szid));
      for zz = 1:numel(szid)
        szlist{zz} = app.loadSeizure1(szid(zz));
      end
      
      if numel(szlist) == 1
        app.szlist = struct2table(cat(1, szlist{1}, szlist{1}));
        app.szlist = app.szlist(1,:);
      else
        app.szlist = struct2table(cat(1, szlist{:}));
      end
    end
    
    function fillUISeizureInfo(app)
      for zz = 1:height(app.szlist)
        app.fillUISeizureInfo1(zz);
      end
    end
    
    function initUI(app)
      
      sunlabroot = which('sunlab.app.SzComparator');
      sunlabroot = fileparts(fileparts(sunlabroot));
      addpath(fullfile(sunlabroot,'icons'));
      
      ui = struct();
      ui.fig = figure('Name',app.VERSION, ...
        'Visible','on','NumberTitle','off','MenuBar','none','Toolbar','none',...
        'WindowKeyPressFcn', @app.processHotKey, 'CloseRequestFcn', @app.closeFig);
      ui.fig.Position(2)   = 50; %ui.fig.Position(2) + ui.fig.Position(4) - app.FIGSIZE(2);
      ui.fig.Position(3:4) = app.FIGSIZE;
      brush(ui.fig,'off')
            
      % Main layout
      warning off
      ui.lay.main      = uix.VBox    ('Parent', ui.fig,      'Padding', 10, 'Spacing', 15);
      ui.lay.maintop   = uix.VBox    ('Parent', ui.lay.main, 'Padding',  0, 'Spacing',  5);
      ui.lay.mainplots = uix.GridFlex('Parent', ui.lay.main, 'Padding',  0, 'Spacing',  5);
      ui.lay.main.Heights = [22, -1];           
      
      app.ui = ui;
      app.initUITop();
      app.initUIPlots();
      
      warning on;
    end
    
    function initUITop(app)
      
      % Top section
      ui = app.ui;
      ui.lay.toprow1 = uix.HBox('Parent', ui.lay.maintop, 'Padding',  0, 'Spacing',  5);
      ui.lay.maintop.Heights = [22];
      
      % Row 2: Tag, Type, Chan, OnTime, PTime, ETime, Delete score
%       ui.spc.toprow1  = uix.Empty  ('Parent', ui.lay.toprow1); 
%       ui.lab.show     = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'text',         'String', 'Show/Hide:', app.LABEL_STYLE{:}); 
      ui.btn.show_eeg = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'EEG',         'Value', 1, 'Callback', @app.hideshowAx, 'Tooltip', 'Show/Hide EEG',         app.ONBUTTON_STYLE{:});
      ui.btn.show_phm = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'Photometry',  'Value', 0, 'Callback', @app.hideshowAx, 'Tooltip', 'Show/Hide Photometry',  app.OFFBUTTON_STYLE{:});
      ui.btn.show_pls = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'Pulsogram',   'Value', 0, 'Callback', @app.hideshowAx, 'Tooltip', 'Show/Hide Pulsogram',   app.OFFBUTTON_STYLE{:});
      ui.btn.show_spc = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'Spectrogram', 'Value', 1, 'Callback', @app.hideshowAx, 'Tooltip', 'Show/Hide Spectrogram', app.ONBUTTON_STYLE{:});
      ui.btn.show_pow = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'PowerRanges', 'Value', 0, 'Callback', @app.hideshowAx, 'Tooltip', 'Show/Hide Power Lines', app.OFFBUTTON_STYLE{:});
      ui.btn.show_hfo = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'HFO',         'Value', 0, 'Callback', @app.hideshowAx, 'Tooltip', 'Show/Hide HFO',         app.OFFBUTTON_STYLE{:});
      ui.spc.toprow1b = uix.Empty  ('Parent', ui.lay.toprow1); 
      ui.lab.align    = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'text',         'String', 'Align:', app.LABEL_STYLE{:}); 
      ui.btn.align_ep = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'ep', 'Value', 1, 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Start of Epoch', app.ONBUTTON_STYLE{:});
      ui.btn.align_ot = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'O',  'Value', 0, 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Onset',      app.OFFBUTTON_STYLE{:});
      ui.btn.align_pt = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'P',  'Value', 0, 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Paroxysmal', app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'g');
      ui.btn.align_bt = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'B',  'Value', 0, 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Behavior',   app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'm');
      ui.btn.align_et = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'E',  'Value', 0, 'Callback', @app.alignMarkers, 'Tooltip', 'Align to End',        app.OFFBUTTON_STYLE{:});
      ui.spc.toprow1c = uix.Empty  ('Parent', ui.lay.toprow1); 
      ui.lab.scale    = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'text',         'String', 'Scale:', app.LABEL_STYLE{:}); 
      ui.btn.scale_tt = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String',  'T', 'Value', 1, 'Callback', @app.scaleBySegment, 'Tooltip', 'No scaling (time-based)',           app.ONBUTTON_STYLE{:});
      ui.btn.scale_op = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'OP', 'Value', 0, 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Onset-Paroxymal duration', app.OFFBUTTON_STYLE{:});
      ui.btn.scale_oe = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'OE', 'Value', 0, 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Onset-End duration',       app.OFFBUTTON_STYLE{:});
      ui.btn.scale_pe = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'PE', 'Value', 0, 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Paroxymal-End duration',   app.OFFBUTTON_STYLE{:});
      ui.btn.scale_be = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'BE', 'Value', 0, 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Behavior-End duration',    app.OFFBUTTON_STYLE{:});
      ui.spc.toprow1d = uix.Empty  ('Parent', ui.lay.toprow1); 
      ui.lay.toprow1.Widths = [80 80 80 80 80 80 -1 70 25 25 25 25 25 -1 70 25 25 25 25 25 -1];      
      
      app.ui = ui;
    end
    
    function initUIPlots(app)
      ui = app.ui;

      szui = cell(height(app.szlist),1);
      for zz = 1:height(app.szlist)
        szui{zz} = struct();
        
        % Info        
        szui{zz}.szleft = uix.VBox ('Parent', ui.lay.mainplots, 'Spacing', 5, 'Padding', 0); 
        szui{zz}.szrow1 = uix.HBox ('Parent', szui{zz}.szleft,  'Spacing', 2, 'Padding', 0); 
        szui{zz}.szrow2 = uix.HBox ('Parent', szui{zz}.szleft,  'Spacing', 2, 'Padding', 0); 
        szui{zz}.szview = uicontrol('Parent', szui{zz}.szrow1,  'Style', 'pushbutton', 'Tooltip', 'Open in SzViewer',     'Callback', @(~,~) app.openSzViewer(zz),  'CData', loadicon('plotpicker-semilogx.png')); 
        szui{zz}.sztag  = uicontrol('Parent', szui{zz}.szrow1,  'Style', 'popupmenu',  'String', '_DBTABLE',              'Callback', @(~,~) app.setScoreTag(zz)); 
        szui{zz}.szrs   = uicontrol('Parent', szui{zz}.szrow1,  'Style', 'Edit', 'String', 'Rs', 'Enable', 'inactive', 'FontWeight', 'bold');
        szui{zz}.szrfsh = uicontrol('Parent', szui{zz}.szrow2,  'Style', 'pushbutton', 'Tooltip', 'Refresh Seizure Data', 'Callback', @(~,~) app.reloadSeizure(zz), 'CData', loadicon('browser_refresh.png')); 
        szui{zz}.sztype = uicontrol('Parent', szui{zz}.szrow2,  'Style', 'Edit', 'String', 'SzType', 'Enable', 'inactive');
        szui{zz}.szinfo = uicontrol('Parent', szui{zz}.szleft,  'Style', 'text', 'String', app.szlist.szid(zz), ...
          'HorizontalAlignment', 'left', 'FontSize', 7); 
        
        szui{zz}.szview.ContextMenu = uicontextmenu(ui.fig);
        uimenu(szui{zz}.szview.ContextMenu, 'Text', 'View with Common Signal Removal ...', 'MenuSelectedFcn', @(~,~) app.openSzViewer(zz, 'CommonModeRemoval'));
        uimenu(szui{zz}.szview.ContextMenu, 'Text', 'View in PCA mode ...',                'MenuSelectedFcn', @(~,~) app.openSzViewer(zz, 'PCA'));

        szui{zz}.sztype.ContextMenu = uicontextmenu(ui.fig);
        uimenu(szui{zz}.sztype.ContextMenu, 'Text', 'Change Type ...', 'MenuSelectedFcn', @(~,~) app.updateSeizureType(zz));
        
        szui{zz}.szleft.Heights = [22, 18, -1];
        szui{zz}.szrow1.Widths  = [22 -1 30];
        szui{zz}.szrow2.Widths  = [22 -1];

        szui{zz}.xscale = 1;
        szui{zz}.xdirty = false;
      end
      
      % Plots
      axeeg = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axeeg']), 1:height(app.szlist));
      axphm = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axphm']), 1:height(app.szlist));
      axpls = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axpls']), 1:height(app.szlist));
      axspc = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axspc']), 1:height(app.szlist));
      axpow = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axpow']), 1:height(app.szlist));
      axhfo = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axhfo']), 1:height(app.szlist));

%         % disable interactions
%         ax = [axeeg axphm axpls axspc axpow axhfo];
%         for aa = 1:numel(ax)
%           disableDefaultInteractivity(ax(aa));
% %           ax(aa).Toolbar.Visible = 'off';
%           axtoolbar(ax(aa),'Visible','off');    % FIXME: this is taking too long
% %           axtoolbar(ax(aa),{});
%         end              
      
      ui.lay.mainplots.Heights = -ones(height(app.szlist),1);
      ui.lay.mainplots.Widths  = [110 -1 0 0 -1 0 0];
            
      ui.szplots = struct2table(cat(1, szui{:}));
      ui.szplots.axeeg = axeeg(:);
      ui.szplots.axphm = axphm(:);
      ui.szplots.axpls = axpls(:);
      ui.szplots.axspc = axspc(:);
      ui.szplots.axpow = axpow(:);
      ui.szplots.axhfo = axhfo(:);
      app.szlist.ui = ui.szplots;      
      app.ui = ui;
%       app.initUIPlotCtrl();
    end    
    
    function initUIPlotCtrl(app)
%       ui = app.ui;
%       
%       % EEG controls
%       ui.btn.raweeg    = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'CData', app.loadicon('Signal_Multiresolution_Analyzer_App_Icon_16.png'), 'Callback', @app.toggleRawEEG);
%       ui.btn.filteeg   = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'CData', app.loadicon('filter_selected_16.png'), app.TOGGLED_STYLE{:}, 'BackgroundColor', app.szplot.cmap.eeg(1,:), 'Callback', @app.toggleFiltEEG);
%       ui.btn.rmstimeeg = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', @app.toggleRmstimEEG);
%       ui.spc.btns_eeg  = uix.Empty('Parent', ui.lay.btns_eeg);
%       ui.btn.lpeeg     = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'String', 'lp', 'Tooltip', 'Activate 100Hz low-pass', 'Callback', @app.toggleEEGlpass);
%       ui.btn.hpeeg     = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'String', 'hp', 'Tooltip', 'Activate 20Hz high-pass', 'Callback', @app.toggleEEGhpass);
%       ui.spc.btns_eegb = uix.Empty('Parent', ui.lay.btns_eeg); 
%       ui.lay.btns_eeg.Heights = [22 22 22 -1 22 22 11];
%       
%       % Photometry controls
% %       ui.lay.btns_phm = uix.VBox('Parent', ui.lay.plot_phm,  'Padding',  0, 'Spacing',  5);
% 
%       % Pulsogram controls
%       ui.btn.rmstimpls = uicontrol('Parent', ui.lay.btns_pls, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', {});
%       ui.spc.btns_pls  = uix.Empty('Parent', ui.lay.btns_pls);
%       ui.btn.mspls     = uicontrol('Parent', ui.lay.btns_pls, 'Style', 'pushbutton',   'String', '50', 'BackgroundColor', 'w', 'Callback', @app.setPulsoLength, 'Tooltip', 'Toggle pulse snippet length (ms)');
%       ui.btn.refpls    = uicontrol('Parent', ui.lay.btns_pls, 'Style', 'togglebutton', 'String', '--', 'Callback', @app.drawPulsoRef, 'Tooltip', 'Show horizontal reference line');
%       ui.spc.btns_plsb = uix.Empty('Parent', ui.lay.btns_pls); 
%       ui.lay.btns_pls.Heights = [22 -1 22 22 -1];
%       ui.line.pls = [];
% 
%       % Spectrogram controls
%       ui.btn.rmstimspc = uicontrol('Parent', ui.lay.btns_spc, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', @app.toggleRmstimSpectro);
%       ui.spc.btns_spc  = uix.Empty('Parent', ui.lay.btns_spc);
%       ui.btn.hzspc     = uicontrol('Parent', ui.lay.btns_spc, 'Style', 'pushbutton',   'String', '400', 'BackgroundColor', 'w', 'Callback', @app.setSpectroHz, 'Tooltip', 'Toggle max frequency (Hz)');
%       ui.btn.refspc    = uicontrol('Parent', ui.lay.btns_spc, 'Style', 'togglebutton', 'String', '--',  'Callback', @app.drawSpectroRef, 'Tooltip', 'Show horizontal reference line');
%       ui.spc.btns_spcb = uix.Empty('Parent', ui.lay.btns_spc); 
%       ui.btn.normspc   = uicontrol('Parent', ui.lay.btns_spc, 'Style', 'togglebutton', 'String',   'N', app.TOGGLED_STYLE{:}, 'Callback', @app.toggleNormSpectro, 'Tooltip', 'Show original Spectrogram');
%       ui.spc.btns_spcc = uix.Empty('Parent', ui.lay.btns_spc); 
%       ui.lay.btns_spc.Heights = [22 -1 22 22 -1 22 1];
%       ui.line.spc = [];
%       
%       % Power lines controls
%       ui.btn.rmstimpow = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', @app.toggleRmstimPower);
%       ui.spc.btns_pow  = uix.Empty('Parent', ui.lay.btns_pow);
%       ui.btn.pow1      = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'BackgroundColor', app.szplot.cmap.frip,  'Tooltip', '250 - 500Hz', 'Callback', {@app.togglePowerLine, 'fast_ripple'});
%       ui.btn.pow2      = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'BackgroundColor', app.szplot.cmap.ripp,  'Tooltip', '80 - 200Hz',  'Callback', {@app.togglePowerLine, 'ripple'});
%       ui.btn.pow3      = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'BackgroundColor', app.szplot.cmap.beta,  'Tooltip', '10 - 60 Hz',  'Callback', {@app.togglePowerLine, 'beta'});
%       ui.btn.pow4      = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'BackgroundColor', app.szplot.cmap.theta, 'Tooltip', '3 - 10 Hz',   'Callback', {@app.togglePowerLine, 'theta'});
%       ui.spc.btns_powb = uix.Empty('Parent', ui.lay.btns_pow); 
%       ui.lay.btns_pow.Heights = [22 -1 22 22 22 22 11];
%       
%       % HFO controls
%       ui.btn.rmstimhfo = uicontrol('Parent', ui.lay.btns_hfo, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', @app.toggleRmstimHFO);
%       ui.spc.btns_hfo  = uix.Empty('Parent', ui.lay.btns_hfo);
%       ui.lay.btns_hfo.Heights = [22 -1];          
%       
%       app.ui = ui;
    end   
    
%     function markeritem = addMarkerContextMenus(app, ax)
%       cm = ax.ContextMenu;
%       markeritem(1) = uimenu(cm, 'Text', 'Set Onset',      'MenuSelectedFcn', {@app.setTimeMarker, ax, 'otime'}, 'Enable', 'off', 'Separator', 'on');
%       markeritem(2) = uimenu(cm, 'Text', 'Set Paroxysmal', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'ptime'}, 'Enable', 'off');
%       markeritem(3) = uimenu(cm, 'Text', 'Set Behavior',   'MenuSelectedFcn', {@app.setTimeMarker, ax, 'btime'}, 'Enable', 'off');
%       markeritem(4) = uimenu(cm, 'Text', 'Set End',        'MenuSelectedFcn', {@app.setTimeMarker, ax, 'etime'}, 'Enable', 'off');      
%     end
    
    function ax = initax(app, parent, leftpad, botpad, varargin)
      axpad = uix.Grid ('Parent', parent, 'Padding',  0, 'Spacing', 0);
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
      ax    = axes     ('Parent', axpad,  app.AXES_STYLE{:}, varargin{:});
      axpad.Widths  = [leftpad -1];
      axpad.Heights = [-1 botpad];      
    end    
    

    function phsrc = addPhotometryContextMenus(app, ax, szidx)
      cm = ax.ContextMenu;
      phsrc(1) = uimenu(cm, 'Text', 'GCa (blue)',    'Enable', 'on', 'Separator', 'on');
      phsrc(2) = uimenu(cm, 'Text', 'GCa2 (green)',  'Enable', 'on');
      phsrc(3) = uimenu(cm, 'Text', 'RCa (orange)',  'Enable', 'on');
      phsrc(4) = uimenu(cm, 'Text', 'RCa2 (yellow)', 'Enable', 'on');      
      
      label = {'gcamp','gcamp2','rcamp','rcamp2'};
      for ii = 1:numel(phsrc)
        uimenu(phsrc(ii), 'Text', 'Scale ++',       'MenuSelectedFcn', {@app.scalePhotometry,    szidx, label{ii}, 2});
        uimenu(phsrc(ii), 'Text', 'Scale --',       'MenuSelectedFcn', {@app.scalePhotometry,    szidx, label{ii}, 1/2});
        uimenu(phsrc(ii), 'Text', 'Reset Scale',    'MenuSelectedFcn', {@app.scalePhotometry,    szidx, label{ii}, 0});
        uimenu(phsrc(ii), 'Text', 'Hide/show plot', 'MenuSelectedFcn', {@app.hideshowPhotometry, szidx, label{ii}}, 'Checked','on', 'Separator', 'on');
      end
      
    end

    function hideshowPhotometry(app, src, event, szidx, label)
      if src.Checked
        app.szlist.szplot(szidx).hidePhotometry(app.szlist.ui.axphm(szidx), label);
      else
        app.szlist.szplot(szidx).showPhotometry(app.szlist.ui.axphm(szidx), label);
      end
      src.Checked = ~src.Checked;
    end
    
    function scalePhotometry(app, src, event, szidx, label, scale)
      app.szlist.szplot(szidx).scaleSinglePhotom(app.szlist.ui.axphm(szidx), scale, label);
    end
    
    function plotSeizure(app)
      try      
        for zz = 1:height(app.szlist)
          app.plotSeizure1(zz);
        end        
        app.alignSegment();         
      catch E
        E.getReport()
        errordlg({'Problem plotting seizure.','Note the Matlab command prompt print-out and get Spencer.'}, ...
          'Error','modal');        
      end            
    end
    
    function updateAlignment(app, src, event)

      tag   = split(src.Parent.Tag,'-');
      szidx = str2double(tag{1});
      ax    = app.szlist.ui.(tag{2});
      
      % ignore callback from manually setting xlim
      if app.szlist.ui.xdirty(szidx)
        app.szlist.ui.xdirty(szidx) = false;
        return;
      end
            
      oldlim = event.OldLimits;
      newlim = event.NewLimits;
      xscale = diff(newlim) / diff(oldlim);
      xshift = (oldlim(1) - newlim(1)) / app.szlist.ui.xscale(szidx);
      
      for zz = 1:numel(ax)
        if zz ~= szidx
          oldx = ax(zz).XLim;
          newx = (oldx - xshift * app.szlist.ui.xscale(zz));
          newx = (newx - newx(1)) * xscale + newx(1);
          app.szlist.ui.xdirty(zz) = true;
          ax(zz).XLim = newx;
        end
      end
      
    end
    
    function processHotKey(app, src, event)
      tag = [];
      if isprop(app.ui.fig.CurrentObject,'Tag')
        tag = app.ui.fig.CurrentObject.Tag;
        tagobj = app.ui.fig.CurrentObject;
      end
      if isempty(tag) && ~isempty(app.ui.fig.CurrentObject) && ...
         isprop(app.ui.fig.CurrentObject,'Parent') && ...
         isprop(app.ui.fig.CurrentObject.Parent,'Tag')
        tag = app.ui.fig.CurrentObject.Parent.Tag;
        tagobj = app.ui.fig.CurrentObject.Parent;
      end
      if isempty(tag), return; end
      valid_tag = true;
      
      szidx = str2double(strtok(tag,'-'));
      if ~isnan(szidx) && szidx >= 1 && szidx <= height(app.szlist)
        haskey = app.szlist.szplot(szidx).processHotKey(tagobj, event);
      end
      
    end
         
%     % Value changed function: SzRmStimEEGButton
%     function toggleRmstimEEG(app, src, event)
%       if app.ui.btn.rmstimeeg.Value
%         app.ui.btn.rmstimeeg.Tooltip = 'Hide RmStim EEG';
%         app.ui.btn.rmstimeeg.BackgroundColor = app.szplot.cmap.rmstim;
%         app.szplot.showEEG(app.ui.ax.eeg, 'rmstimeeg', ...
%           app.ui.btn.hpeeg.Value * 20, ...
%           app.ui.btn.lpeeg.Value * 100);
%       else
%         app.szplot.hideEEG(app.ui.ax.eeg, 'rmstimeeg');
%         app.ui.btn.rmstimeeg.Tooltip = 'Show RmStim EEG';
%         app.ui.btn.rmstimeeg.BackgroundColor = app.BGCOLOR;        
%       end            
%     end
% 
%     % Value changed function: SzRmStimSpectroButton
%     function toggleRmstimSpectro(app, src, event)
%       if app.ui.btn.rmstimspc.Value
%         app.szplot.showSpectro(app.ui.ax.spc, 'rmstim', app.ui.btn.normspc.Value);
%         app.ui.btn.rmstimspc.CData   = app.loadicon('th_gray.png');
%         app.ui.btn.rmstimspc.Tooltip = 'Show Filtered EEG Spectrogram';
%       else
%         app.szplot.showSpectro(app.ui.ax.spc, 'base', app.ui.btn.normspc.Value);
%         app.ui.btn.rmstimspc.CData   = app.loadicon('th.png');
%         app.ui.btn.rmstimspc.Tooltip = 'Show RmStim Spectrogram';
%       end     
% 
%     end
% 
%     % Value changed function: SzRmStimPowerButton
%     function toggleRmstimPower(app, src, event)
%       if app.ui.btn.rmstimpow.Value
%         app.szplot.hidePowerLines(app.ui.ax.pow,'base');
%         app.szplot.showPowerLines(app.ui.ax.pow,'rmstim');
%         app.ui.btn.rmstimpow.CData   = app.loadicon('th_gray.png');
%         app.ui.btn.rmstimpow.Tooltip = 'Hide Filtered EEG Power Lines';
%       else
%         app.szplot.hidePowerLines(app.ui.ax.pow,'rmstim');
%         app.szplot.showPowerLines(app.ui.ax.pow,'base');
%         app.ui.btn.rmstimpow.CData   = app.loadicon('th.png');
%         app.ui.btn.rmstimpow.Tooltip = 'Show RmStim Power Lines';
%       end      
%     end
% 
%     % Value changed function: SzRmStimHFOButton
%     function toggleRmstimHFO(app, src, event)
%       if app.ui.btn.rmstimhfo.Value
%         app.szplot.showHFOHist(app.ui.ax.hfo, 'rmstimhist');
%         app.ui.btn.rmstimhfo.CData   = app.loadicon('th_gray.png');
%         app.ui.btn.rmstimhfo.Tooltip = 'Hide RmStim HFOs';
%       else
%         app.szplot.hideHFOHist(app.ui.ax.hfo, 'rmstimhist');
%         app.ui.btn.rmstimhfo.CData   = app.loadicon('th.png');
%         app.ui.btn.rmstimhfo.Tooltip = 'Show RmStim HFOs';
%       end      
%     end
% 
%     % Value changed function: SzEEGHighpassButton
%     function toggleEEGhpass(app, src, event)
%       if app.ui.btn.hpeeg.Value
%         set(app.ui.btn.hpeeg, app.TOGGLED_STYLE{:});
%         app.ui.btn.hpeeg.Tooltip = 'Disable 20Hz high-pass';
%       else
%         set(app.ui.btn.hpeeg, app.UNTOGGLED_STYLE{:});
%         app.ui.btn.hpeeg.Tooltip = 'Activate 20Hz high-pass';
%       end            
%       app.toggleFiltEEG();
%       app.toggleRmstimEEG();      
%     end
% 
%     % Value changed function: SzEEGLowpassButton
%     function toggleEEGlpass(app, src, event)
%       if app.ui.btn.lpeeg.Value
%         set(app.ui.btn.lpeeg, app.TOGGLED_STYLE{:});
%         app.ui.btn.lpeeg.Tooltip = 'Disable 100Hz low-pass';
%       else
%         set(app.ui.btn.lpeeg, app.UNTOGGLED_STYLE{:});
%         app.ui.btn.lpeeg.Tooltip = 'Activate 100Hz low-pass';
%       end            
%       app.toggleFiltEEG();
%       app.toggleRmstimEEG();      
%     end        
% 
%     % Value changed function: SzNormSpectroButton
%     function toggleNormSpectro(app, src, event)
%       if app.ui.btn.normspc.Value
%         set(app.ui.btn.normspc, app.TOGGLED_STYLE{:});
%         app.ui.btn.normspc.Tooltip = 'Show original Spectrogram';
%       else
%         set(app.ui.btn.normspc, app.UNTOGGLED_STYLE{:});
%         app.ui.btn.normspc.Tooltip = 'Show normalized Spectrogram';
%       end            
%       app.toggleRmstimSpectro();
%     end
% 
%     function togglePowerLine(app, src, event, label)
%       value = src.Value;
%       app.szplot.setPowerLineWidth(app.ui.ax.pow, 0.5 + 3*value, label, value);      
%     end
    
function updatePowerRanges(app, ax, szplot, szdat, starttime)
      if isfieldT(szdat,'Burst') %|| ismember('Burst',szdat.Properties.VariableNames)
        bidx = find(szdat.Burst.onset < starttime,1,'last');
        if ~isempty(bidx)
          starttime = szdat.Burst.onset(bidx)-5;
        end
      end
      szplot.anchorPowerRanges(ax, starttime);
    end    
    
% %     function saveScore(app, src, event)
% %       
% %       % Save score
% %       tagname = app.ui.lst.scoretag.String{app.ui.lst.scoretag.Value};
% % 
% %       resp = inputdlg('Save as ScoreBoard Tag:', 'Save', 1, {tagname});
% %       if isempty(resp) || isempty(resp{1}), return; end
% % 
% %       pbar = waitbar(0.5, 'Saving ScoreBoard update ...', 'WindowStyle', 'modal');
% %       
% %       score = struct();
% %       score.SeizureID              = string(app.szdat.SeizureID);
% %       score.Tag                    = string(upper(resp{1}));
% %       score.OnsetChan              = app.ui.lst.chan.Value - 1;
% %       score.SeizureType            = string(app.ui.lst.sztype.SelectedItem);
% %       score.RacineScore            = app.ui.lst.rscore.Value - 3;
% %       score.DivergentPoint__sec = app.ui.num.otime.Value;
% %       score.ParoxysmalStart__sec   = app.ui.num.ptime.Value;
% %       score.BehaviorStart__sec     = app.ui.num.btime.Value;
% %       score.EndTime__sec           = app.ui.num.etime.Value;
% %       score.ModifiedDate           = datetime();
% %       score.SzNotes                = string(app.ui.txt.sznotes.String);
% %       score = struct2table(score);
% % 
% %       isok = app.lockSeizureFile(app.szdat.SeizureID);
% %       if ~isok, return; end
% %       try
% %         % if the _DBTABLE is the only existing entry and RacineScore is -1
% %         % then also override it with the new score
% %         if height(app.szdat.szviewerapp.ScoreBoard)     == 1           && ...
% %            app.szdat.szviewerapp.ScoreBoard.Tag         == "_DBTABLE"  && ...
% %            app.szdat.szviewerapp.ScoreBoard.RacineScore == -1          && ...
% %            score.Tag         ~= "_DBTABLE" && ...
% %            score.RacineScore ~= -1
% %           score = [score; score];
% %           score.Tag(1) = "_DBTABLE";
% %         end
% %         app.szdat = app.db.addScore(app.szdat, score);                
% %       catch Error
% %         Error.getReport()
% %         errordlg('Error occurred when saving ScoreBoard. What do I do?? Maybe Spencer knows ...','Save Score');
% %         close(pbar);
% %         return;
% %       end              
% %       
% %       % Finalize
% %       app.ui.lst.scoretag.String = cellstr(app.szdat.szviewerapp.ScoreBoard.Tag);
% %       app.setScoreTag(score.Tag(end));      % %       app.setScoreTable();
% %       
% %       app.ui.btn.szlock.UserData = [];
% %       app.ui.btn.szlock.Value    = 0;
% %       app.toggleScoreBoardLock();
% %       
% %       notify(app, 'SeizureUpdate');
% %       
% %       close(pbar);      
% %     end
    
% %     function setTimeMarker(app, src, event, ax, marker)
% %       curpt = get(ax,'CurrentPoint');
% %       app.ui.num.(marker).Value = curpt(1);
% %     end
    
% %     function setSpectroHz(app, src, event)
% %       val = str2double(app.ui.btn.hzspc.String);
% %       switch val
% %         case 400
% %           % switch to 80
% %           maxhz = 80;
% %         otherwise
% %           % switch to 400
% %           maxhz = 400;          
% %       end
% %       app.ui.btn.hzspc.String = num2str(maxhz);
% % 
% %       % Replot Spectrogram
% %       xl = xlim(app.ui.ax.spc);
% %       app.plotSpectro(maxhz);      
% %       enableDefaultInteractivity(app.ui.ax.spc);
% %       axtoolbar(app.ui.ax.spc,'default');
% %       app.ui.ax.spc.Interactions = [panInteraction zoomInteraction dataTipInteraction];       
% %       xlim(app.ui.ax.spc, xl);      
% %       app.updateTimeMarker();
% %     end
    
    function scfg = plotSpectro(app, ax, szplot, maxhz)
      chans = 1:min(4,szplot.data.nChan);
      scfg = struct('chan',chans,'spwin__s',4/3,'spovl__pc',7/8*100,'movwin__s',1,'getnew',false, 'hotkeys', 'hgvc[]');
      scfg.maxhz  = maxhz;
      scfg.wfilt2 = [3,2];
      H = szplot.plotSpectro(ax, scfg);
%       if szplot.is_multichan
%         yl = ylim(ax);
%         if numel(H.ch_offset) > 2
%           yl(1) = H.ch_offset(end-2);
%         else
%           yl(1) = H.ch_offset(end-1);
%         end
%         ylim(ax,yl);          
%       end
    end
    
% %     function setPulsoLength(app, src, event)    
% %       val = str2double(app.ui.btn.mspls.String);
% %       switch val
% %         case 50
% %           % switch to 25
% %           sniplen = 25;
% %         otherwise
% %           % switch to 50
% %           sniplen = 50;
% %       end
% %       app.ui.btn.mspls.String = num2str(sniplen);
% %       
% %       % Replot pulsogram
% %       xl = xlim(app.ui.ax.pls);
% %       app.plotPulso(sniplen);      
% %       enableDefaultInteractivity(app.ui.ax.pls);
% %       axtoolbar(app.ui.ax.pls,'default');
% %       app.ui.ax.pls.Interactions = [panInteraction zoomInteraction dataTipInteraction];       
% %       xlim(app.ui.ax.pls, xl);    
% %       app.updateTimeMarker();
% %     end
    
    function [cfg, pulsogram] = plotPulso(app, ax, szplot, sniplen)            
      cfg = struct('chan',0, 'sniplen__ms', sniplen, 'smooth__sec', 0.5, 'hotkeys', 'hgvc[]');

      % Plot pulsogram
      if szplot.has_pulse
        cfg.chan = 1:min(4,szplot.data.nChan);
        [H, pulsogram] = szplot.plotPulso(ax, cfg);
%         if szplot.is_multichan
%           yl = ylim(ax);
%           if numel(H.ch_offset) > 2
%             yl(1) = H.ch_offset(end-2);
%           else
%             yl(1) = H.ch_offset(end-1);
%           end
%           ylim(ax,yl);          
%         end
      else
        cla(ax);
      end
    end
   
% %     function drawPulsoRef(app, src, evt)      
% %       % Update value label
% %       if src == app.ui.line.pls
% %         if ~isempty(app.ui.ax.pls.UserData)
% %           yy   = app.ui.line.pls.Position;
% %           yyms = find(app.ui.ax.pls.UserData.ch_offset <= yy(1,2), 1, 'last');
% %           yyms = app.ui.ax.pls.UserData.ch_offset(yyms);
% %           app.ui.btn.refpls.UserData = round(yy(1,2)-yyms);
% %           app.ui.btn.refpls.String   = num2str(app.ui.btn.refpls.UserData);
% %         end        
% %         
% %       % Draw new line
% %       elseif src == app.ui.mui.refpls
% %         if ~isempty(app.ui.line.pls)
% %           delete(app.ui.line.pls);
% %         end
% %         if ~isempty(app.ui.ax.pls.UserData)
% %           curpt = get(app.ui.ax.pls,'CurrentPoint');
% %           yy    = [curpt(1,2) curpt(1,2)];
% %           xl    = app.ui.ax.pls.UserData.pulsoplot.XData([1 end]);
% %           app.ui.line.pls = drawline(app.ui.ax.pls, ...
% %             'Position', [xl(:), yy(:)], 'LineWidth', 1, 'Color', [0.5 0.5 0.5], ...
% %             'InteractionsAllowed', 'translate');
% %           addlistener(app.ui.line.pls,'ROIMoved',@app.drawPulsoRef);
% %           app.ui.btn.refpls.Value  = 1;
% %           yyms = find(app.ui.ax.pls.UserData.ch_offset <= yy(1), 1, 'last');
% %           yyms = app.ui.ax.pls.UserData.ch_offset(yyms);
% %           app.ui.btn.refpls.UserData = round(yy(1)-yyms);
% %           app.ui.btn.refpls.String   = num2str(app.ui.btn.refpls.UserData);
% %         end
% %       
% %       % Toggle line visibility
% %       elseif src == app.ui.btn.refpls
% %         if ~isempty(app.ui.line.pls)
% %           if app.ui.btn.refpls.Value
% %             app.ui.line.pls.Visible = 'on';
% %             app.ui.btn.refpls.String = num2str(app.ui.btn.refpls.UserData);
% %           else
% %             app.ui.line.pls.Visible  = 'off';
% %             app.ui.btn.refpls.String = '--';
% %           end
% %         end
% %       end     
% %     end
    
% %     function drawSpectroRef(app, src, evt)
% %       
% %       % Update value label
% %       if src == app.ui.line.spc
% %         if ~isempty(app.ui.ax.spc.UserData)
% %           yy   = app.ui.line.spc.Position;
% %           yyms = find(app.ui.ax.spc.UserData.ch_offset <= yy(1,2), 1, 'last');
% %           yyms = app.ui.ax.spc.UserData.ch_offset(yyms);
% %           app.ui.btn.refspc.UserData = round(yy(1,2)-yyms);
% %           app.ui.btn.refspc.String   = num2str(app.ui.btn.refspc.UserData);
% %         end        
% %         
% %       % Draw new line
% %       elseif src == app.ui.mui.refspc
% %         if ~isempty(app.ui.line.spc)
% %           delete(app.ui.line.spc);
% %         end
% %         if ~isempty(app.ui.ax.spc.UserData)
% %           curpt = get(app.ui.ax.spc,'CurrentPoint');
% %           yy    = [curpt(1,2) curpt(1,2)];
% %           xl    = app.ui.ax.spc.UserData.spectroplot.XData([1 end]);
% %           app.ui.line.spc = drawline(app.ui.ax.spc, ...
% %             'Position', [xl(:), yy(:)], 'LineWidth', 1, 'Color', [0.5 0.5 0.5], ...
% %             'InteractionsAllowed', 'translate');
% %           addlistener(app.ui.line.spc,'ROIMoved',@app.drawSpectroRef);
% %           app.ui.btn.refspc.Value  = 1;
% %           yyms = find(app.ui.ax.spc.UserData.ch_offset <= yy(1), 1, 'last');
% %           yyms = app.ui.ax.spc.UserData.ch_offset(yyms);
% %           app.ui.btn.refspc.UserData = round(yy(1)-yyms);
% %           app.ui.btn.refspc.String   = num2str(app.ui.btn.refspc.UserData);
% %         end
% %       
% %       % Toggle line visibility
% %       elseif src == app.ui.btn.refspc
% %         if ~isempty(app.ui.line.spc)
% %           if app.ui.btn.refspc.Value
% %             app.ui.line.spc.Visible = 'on';
% %             app.ui.btn.refspc.String = num2str(app.ui.btn.refspc.UserData);
% %           else
% %             app.ui.line.spc.Visible  = 'off';
% %             app.ui.btn.refspc.String = '--';
% %           end
% %         end
% %       end
% %     end
    
    function alignMarkers(app, src, evt, marker)
      if exist('marker','var')
        switch marker
          case {'ParoxysmalStart__sec'}
            src = app.ui.btn.align_pt;
          case {'BehaviorStart__sec'}
            src = app.ui.btn.align_bt;
          case {'EndTime__sec'}
            src = app.ui.btn.align_et;
          case {'Epoch'}
            src = app.ui.btn.align_ep;
          otherwise
%           case {'DivergentPoint__sec'}
            src = app.ui.btn.align_ot;
        end
      end
      
      allsrc = [app.ui.btn.align_ep, app.ui.btn.align_ot, app.ui.btn.align_pt, app.ui.btn.align_bt, app.ui.btn.align_et];
      offsrc = setdiff(allsrc, src);
      for ss = 1:numel(offsrc)
        if offsrc(ss) == app.ui.btn.align_pt
          set(offsrc(ss), 'Value', 0, app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'g');
        elseif offsrc(ss) == app.ui.btn.align_bt
          set(offsrc(ss), 'Value', 0, app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'm');
        else
          set(offsrc(ss), 'Value', 0, app.OFFBUTTON_STYLE{:});
        end
      end
      if src == app.ui.btn.align_pt
        set(src, 'Value', 1, app.ONBUTTON_STYLE{:}, 'ForegroundColor', 'g');
      elseif src == app.ui.btn.align_bt
        set(src, 'Value', 1, app.ONBUTTON_STYLE{:}, 'ForegroundColor', 'm');
      else
        set(src, 'Value', 1, app.ONBUTTON_STYLE{:});
      end
      
      app.alignSegment();
    end

    function scaleBySegment(app, src, evt, segment)
      if exist('segment','var')
        if strcmp(segment{1}, 'ParoxysmalStart__sec')
          src = app.ui.btn.scale_pe;
        elseif strcmp(segment{1}, 'BehaviorStart__sec')
          src = app.ui.btn.scale_be;
        elseif strcmp(segment{2}, 'ParoxysmalStart__sec')
          src = app.ui.btn.scale_op;
        elseif strcmp(segment{2}, 'EndTime__sec')
          src = app.ui.btn.scale_oe;
        else
          src = app.ui.btn.scale_tt;
        end
      end

      allseg = [app.ui.btn.scale_tt, app.ui.btn.scale_op, app.ui.btn.scale_pe, app.ui.btn.scale_oe, app.ui.btn.scale_be];
      offseg = setdiff(allseg, src);
      for ss = 1:numel(offseg)
        set(offseg, 'Value', 0, app.OFFBUTTON_STYLE{:});
      end
      set(src, 'Value', 1, app.ONBUTTON_STYLE{:});
      
      app.alignSegment();
    end

    function alignSegment(app)

      % Find time marker
      TIME_MARKERS = {'EpochStart__sec', 'DivergentPoint__sec', 'ParoxysmalStart__sec', 'BehaviorStart__sec', 'EndTime__sec'};
      allmrk       = [app.ui.btn.align_ep, app.ui.btn.align_ot, app.ui.btn.align_pt, app.ui.btn.align_bt, app.ui.btn.align_et];
      marker       = TIME_MARKERS{logical([allmrk.Value])};
      
      % Find segment
      SEGMENTS     = {'Time', 'DivergentPoint__sec', 'ParoxysmalStart__sec', 'DivergentPoint__sec', 'BehaviorStart__sec'; 
                          '', 'ParoxysmalStart__sec',   'EndTime__sec',         'EndTime__sec',           'EndTime__sec'};
      allseg       = [app.ui.btn.scale_tt, app.ui.btn.scale_op, app.ui.btn.scale_pe, app.ui.btn.scale_oe, app.ui.btn.scale_be];
      seg          = SEGMENTS(:,logical([allseg.Value]));
      
      SEGWINDOW(:,:,1) = [-10 -1.0 -0.2 -0.2 -0.2;
                           50  2.0  1.2  1.2  1.2];
      SEGWINDOW(:,:,2) = [-10 -1.0 -0.2 -0.2 -0.2;
                           50  2.0  1.2  1.2  1.2];
      SEGWINDOW(:,:,3) = [-15 -2.0 -0.3 -0.3 -0.3;
                           45  1.0  1.1  1.1  1.1];
      SEGWINDOW(:,:,4) = [-15 -2.0 -0.3 -0.3 -0.3;
                           45  1.0  1.1  1.1  1.1];
      SEGWINDOW(:,:,5) = [-50 -2.5 -1.2 -1.2 -1.2;
                           10  0.5  0.2  0.2  0.2];
      win = SEGWINDOW(:, logical([allseg.Value]), logical([allmrk.Value]));
      
      % Scale axis
      for zz = 1:height(app.szlist)
        szdat = app.szlist.szdat{zz};
        xmark = szdat.(marker);
        if isnan(xmark)
          xmark = szdat.DivergentPoint__sec;
        elseif xmark == 0 && strcmp(marker,'EpochStart__sec')
          if isfield(szdat,'Burst')
            xmark = szdat.Burst.onset(1);
          else
            xmark = szdat.DivergentPoint__sec;
          end
        end
        
        if strcmp(seg{1},'Time')
          xseg = 1;
        else
          xseg = szdat.(seg{2}) - szdat.(seg{1});
          if isnan(xseg) || xseg <= 0
            if isnan(szdat.(seg{1}))
              xseg = szdat.(seg{2}) - szdat.DivergentPoint__sec;
%             elseif isnan(szdat.(seg{2}))
%               xseg = szdat.EndTime__sec - szdat.(seg{1});
            else
              xseg = 2;
            end
          end
        end
                
        szui = app.szlist.ui(zz,:);
        xl   = xseg * win + xmark;
        app.szlist.ui.xscale(zz) = xseg;        
        app.szlist.ui.xdirty(zz) = true;
        szui.axeeg.XLim = xl;
        szui.axeeg.XAxis.LimitsChangedFcn = @app.updateAlignment;
      end
      
    end
    
    function hideshowAx(app, src, evt)
      colidx = 0;
      switch src
        case {app.ui.btn.show_eeg, 'EEG'}
          colidx = 2;
          src    = app.ui.btn.show_eeg;
        case {app.ui.btn.show_phm, 'Photometry'}
          colidx = 3;
          src    = app.ui.btn.show_phm;
        case {app.ui.btn.show_pls, 'Pulsogram'}
          colidx = 4;
          src    = app.ui.btn.show_pls;
        case {app.ui.btn.show_spc, 'Spectrogram'}
          colidx = 5;
          src    = app.ui.btn.show_spc;
        case {app.ui.btn.show_pow, 'PowerRanges'}
          colidx = 6;
          src    = app.ui.btn.show_pow;
        case {app.ui.btn.show_hfo, 'HFO'}
          colidx = 7;
          src    = app.ui.btn.show_hfo;
      end
      if colidx
        if isnumeric(evt)
          src.Value = evt;
        end          
        app.ui.lay.mainplots.Widths(colidx) = -1 * src.Value;
        if src.Value
          set(src, app.ONBUTTON_STYLE{:});
        else
          set(src, app.OFFBUTTON_STYLE{:});
        end
      end
    end
    
    function openSzViewer(app, szidx, varargin)
      szview = sunlab.app.SzViewer6(app.db, app.szlist.szdat{szidx}, varargin{:});
      if ~szview.is_valid
        errordlg(['Failed to open Seizure viewer: ',char(szview.error)], 'Error');
      end
      addlistener(szview, 'SeizureUpdate', @(s,e) app.updateSeizure(s,e,szidx));
    end    
    
    function updateSeizure(app, src, event, szidx)
      % FIXME: deal with deleted seizures properly
      
      % Update seizure data
%       szdat = table2struct(src.szdat);
      app.szlist.szdat{szidx} = src.szdat;
      
      % Update seizure info
      app.fillUISeizureInfo1(szidx);
      
      % Update marker position
      szplot = app.szlist.szplot(szidx);
      szplot.updateMarker('starttime',  src.szdat.DivergentPoint__sec);
      szplot.updateMarker('paroxysmal', src.szdat.ParoxysmalStart__sec);
      szplot.updateMarker('behavior',   src.szdat.BehaviorStart__sec);
      szplot.updateMarker('endtime',    src.szdat.EndTime__sec);
      
      % Update power ranges
      app.updatePowerRanges(app.szlist.ui.axpow(szidx), ...
        szplot, src.szdat, src.szdat.DivergentPoint__sec);
    end
    
    function updateSeizureType(app, szidx)
      sztype  = app.szlist.ui.sztype(szidx).String;
      tagidx  = app.szlist.ui.sztag(szidx).Value;
      tagname = app.szlist.ui.sztag(szidx).String{tagidx};
      
      % Prompt for new seizure type, tag name
      answer = inputdlg({'Save in Score Tag:','Seizure Type:','Replace "_DBTABLE" with Seizure Onset Type (1=Yes):'}, ...
        'Seizure Onset Type', 1, {tagname,sztype,'1'});
      if isempty(answer) || isempty(answer{1}), return, end
      
      szdat = app.szlist.szdat{szidx};
      if ~ismember(answer{1}, szdat.szviewerapp.ScoreBoard.Tag) || strcmp(answer{1},'_DBTABLE')
        errordlg({'Invalid Scorer Tag.';
          'Must be one already in the database, and cannot be _DBTABLE.';
          'Open SzViewer to add new Scorer.'});
        return;
      end
      
      % Update scoreboard
      score = struct();
      score.SeizureID = szdat.SeizureID;
      score.UserID    = string(answer{1});
      score.StoreName = "SzOnsetType";
      score.StoreType = "text";
      score.StoreText = string(answer{2});
      score.StoreValue = 0;
      score.StoreTime__sec = 0;
      score.ModifiedDate = datetime();
      score.DBTABLE      = ~isempty(answer{3}) && answer{3}(1) == '1';
      score = struct2table(score);
%       score = szdat.szviewerapp.ScoreBoard(answer{1},{'SeizureID','Tag','SeizureType','ModifiedDate'});      
%       score.SeizureType  = string(answer{2});   
%       score.ModifiedDate = datetime();
      overwrite_sztable  = ~isempty(answer{3}) && answer{3}(1) == '1';
      
      backup = false;
      app.szlist.szdat{szidx} = app.db.addSzDatScore(app.szlist.szdat{szidx}, score, overwrite_sztable, backup); 
      % FIXME: szdat not saved
      
%       app.db.updateSzDb(app.szlist.szdat{szidx});
      app.fillUISeizureInfo1(szidx);
    end
    
    function reloadSeizure(app, szidx)
      % Reload seizure data
      sz = loadSeizure1(app, app.szlist.szid(szidx));
      sz = struct2table(sz);
      FF = intersect(sz.Properties.VariableNames, app.szlist.Properties.VariableNames);
      app.szlist(szidx, FF) = sz(1,FF);
      
      % Update seizure info
      app.fillUISeizureInfo1(szidx);
      
      % Replot 
      app.plotSeizure1(szidx);
      
      % Let user manually re-align
    end
    
    function sz = loadSeizure1(app, szid)
      sz = struct();
      sz.szid  = szid;
      sz.szdat = app.db.loadSeizure(szid, false);
      if isempty(sz.szdat)
        errordlg(sprintf('%s file cannot be found. See Spencer.',szid),'Load Seizure');
        sz = [];
        return;
      end
      sz.szplot = sunlab.seizurego.SzPlotter(sz.szdat);
%       sz.szlock = "";
      sz.szdat  = {sz.szdat};
    end
    
    function fillUISeizureInfo1(app, szidx)
      szdat      = app.szlist.szdat{szidx};
      szinfo     = split(szdat.SeizureID,'_');
      dbinfo     = app.db.grandsztable(szdat.SeizureID,:);
      infostr    = {};
      infostr{end+1} = sprintf('%s  [%s]', dbinfo.Mouse, dbinfo.ExpGroup);
      infostr{end+1} = sprintf('%s  [%s]', szinfo{end-1}, dbinfo.StimProtocol);
      if isfieldT(szdat,'Epoch')
        infostr{end+1} = ['[Ep',num2str(szdat.Epoch),'] ',szinfo{end}];
      else
        infostr{end+1} = szinfo{end};
      end
      app.szlist.ui.szinfo(szidx).String = infostr;
      app.szlist.ui.szrs(szidx).String   = ['R',num2str(szdat.RacineScore)];           
      app.szlist.ui.sztype(szidx).String = szdat.SzOnsetType;      
            
      % Set up scorer tag drop-down
      app.szlist.ui.sztag(szidx).String = ["_DBTABLE"; unique(szdat.szviewerapp.ScoreBoard2.UserID)];
      app.szlist.ui.sztag(szidx).Value  = 1;              
    end
    
    function plotSeizure1(app, szidx)

      szplot = app.szlist.szplot(szidx);
      szdat  = app.szlist.szdat{szidx};
      szui   = app.szlist.ui(szidx,:);
      chans  = 1:min(4,szplot.data.nChan);

      szplot.plotEEG(szui.axeeg, struct('chan',chans,'hotkeys','hgvc[]'));
      % szplot.hideEEG(szui.axeeg, 'raweeg');

      if any(szplot.has_gcamp) || any(szplot.has_rcamp)
        szplot.plotPhotometry(szui.axphm, "all", struct('hotkeys','hgvc[]'));
        app.ui.mnu.phm.phsrc = app.addPhotometryContextMenus(szui.axphm, szidx);   
        app.hideshowAx('Photometry', 1);
      end
      
%       if szplot.has_gcamp
%         szplot.plotPhotometry(szui.axphm, 'GCaMP', struct('hotkeys','hgvc[]'));
%         app.hideshowAx('Photometry', 1);
%       elseif szplot.has_rcamp
%         szplot.plotPhotometry(szui.axphm, 'RCaMP', struct('hotkeys','hgvc[]'));
%         app.hideshowAx('Photometry', 1);
%       end

      % plot pulsogram
      pcfg = app.plotPulso(szui.axpls, szplot, 50);
      if szplot.has_pulse
        app.hideshowAx('Pulsogram', 1);
      else
        app.hideshowAx('Pulsogram', 0);
      end

      % plot spectrogram
      scfg = app.plotSpectro(szui.axspc, szplot, 200);

      % plot power signal
      powcfg = struct();
      powcfg.spectralcfg = scfg;
      powcfg.pulsocfg    = pcfg;

      powcfg.hotkeys     = 'hgvc[]';
      powcfg.settings    = cell(8,1);
      powcfg.settings{1} = struct('mode',"total_coastline",     'type',"coastline", 'movwin__s',1, 'use_onset',1, 'onset__ms',10);
      powcfg.settings{2} = struct('mode',"immediate_coastline", 'type',"coastline", 'movwin__s',1, 'use_onset',1, 'onset__ms',10);
      powcfg.settings{3} = struct('mode',"secondary_coastline", 'type',"coastline", 'movwin__s',1, 'use_onset',1, 'onset__ms',10);
      powcfg.settings{4} = struct('mode',"total_spectral_power",'type',"spectral",  'movwin__s',1, 'stimlocked',0);
      powcfg.settings{5} = struct('mode',"total_spectral_power",'type',"spectral",  'movwin__s',1, 'stimlocked',1,'units',"%total");
      powcfg.settings{6} = struct('mode',"theta",               'type',"spectral",  'movwin__s',1, 'stimlocked',-1);
      powcfg.settings{7} = struct('mode',"betagamma",           'type',"spectral",  'movwin__s',1, 'stimlocked',-1);
      powcfg.settings{8} = struct('mode',"hfo_combined",        'type',"spectral",  'movwin__s',1, 'stimlocked',-1);
      
      % szplot.plotPowerRanges(szui.axpow, powcfg);
      % app.updatePowerRanges(szui.axpow, szplot, szdat, szdat.DivergentPoint__sec);
      app.hideshowAx('PowerRanges', 0);

      % Plot HFO
      hcfg = struct('binsz__s', 0.5, 'seizurerange__s', szdat.cfg.seizurerange__sec);
      szplot.plotHFOHist(szui.axhfo, hcfg);

      % line up axis
      ax = [szui.axeeg szui.axphm szui.axpls szui.axspc szui.axpow szui.axhfo];
      for aa = 1:numel(ax)
        enableDefaultInteractivity(ax(aa));
        ax(aa).Interactions = [panInteraction zoomInteraction];       
        axtoolbar(ax(aa),'Visible','off');
      end
      linkaxes(ax,'x');
      xlim(szui.axeeg, szdat.DivergentPoint__sec + [-20 60]);      
      drawnow(); % this makes sure linkaxes finishes execution before global aligment callbacks
    end
    
    function setScoreTag(app, szidx)
      szdat   = app.szlist.szdat{szidx};
      tagidx  = app.szlist.ui.sztag(szidx).Value;
      tagname = app.szlist.ui.sztag(szidx).String(tagidx);
      
      SCORE_FIELDS = {'RacineScore','SzOnsetType','DivergentPoint__sec','ParoxysmalStart__sec','BehaviorStart__sec','EndTime__sec'};
      score = szdat(:,SCORE_FIELDS);
      if ~strcmp(tagname,'_DBTABLE')
        score_ = szdat.szviewerapp.ScoreBoard2(szdat.szviewerapp.ScoreBoard2.UserID == tagname,:);
        score_.Properties.RowNames = score_.ScoreName;
        for ii = 1:numel(SCORE_FIELDS)
          if ismember(SCORE_FIELDS{ii}, score_.ScoreName)
            switch score_.ScoreType(SCORE_FIELDS{ii})
              case "text"
                score.(SCORE_FIELDS{ii}) = score_.ScoreText(SCORE_FIELDS{ii}');
              case "value"
                score.(SCORE_FIELDS{ii}) = score_.ScoreValue(SCORE_FIELDS{ii}');
              case "timing"
                score.(SCORE_FIELDS{ii}) = score_.ScoreTime__sec(SCORE_FIELDS{ii}');
            end
          end
        end
      end
      
      % update RS and seizure type
      app.szlist.ui.szrs(szidx).String   = ['R',num2str(score.RacineScore)];           
      app.szlist.ui.sztype(szidx).String = score.SzOnsetType;            
      
      % update time markers
      app.szlist.szplot(szidx).updateMarker('starttime',  score.DivergentPoint__sec);
      app.szlist.szplot(szidx).updateMarker('paroxysmal', score.ParoxysmalStart__sec);
      app.szlist.szplot(szidx).updateMarker('behavior',   score.BehaviorStart__sec);
      app.szlist.szplot(szidx).updateMarker('endtime',    score.EndTime__sec);
    end
    
  end
  
  
end