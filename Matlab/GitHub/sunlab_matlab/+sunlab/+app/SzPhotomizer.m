classdef SzPhotomizer < handle

  % FIXME:
  % - Add linelength etc EEG schemes
  % - Better filter interface
  % - Choose averaging resolution
  % - Export average
  % - Multipoint segmentation

  properties (Constant)
    VERSION = 'SzPhotomizer v1.6.2, 2025.6.30';
    FIGSIZE = [1200 600];
    BGCOLOR = [0.94 0.94 0.94];
    AXES_STYLE      = {'ActivePositionProperty', 'position', 'FontSize', 8};     
    LABEL_STYLE     = {'FontSize', 9, 'FontWeight', 'bold', 'HorizontalAlignment', 'right'};
    ONBUTTON_STYLE  = {'FontWeight', 'bold',   'FontAngle', 'Italic', 'ForegroundColor', 'w', 'BackgroundColor', 'k'};
    OFFBUTTON_STYLE = {'FontWeight', 'normal', 'FontAngle', 'normal', 'ForegroundColor', 'k', 'BackgroundColor', 'w'};
    
    EEG_FIELDS    = {'EEG','EEG2','EEG3','EEG4','EEG5','EEG6','EEG7','EEG8','EEG9','EEG10','EEG11','EEG12','EEG13'};
    PHOTOM_FIELDS = {'PHOTOM_GCa','PHOTOM_RCa','PHOTOM_GCa2','PHOTOM_RCa2','PHOTOM_IGa','PHOTOM_IGa2','PHOTOM_IRa','PHOTOM_IRa2'};    
    ROUTINES      = {'mean','max','min','point','std','Tmax','Tmin'};
  end
    
  properties (SetAccess=protected)
    ui;
    db;
    szlist   = table();
    plotdata = struct();
    cmap     = struct();
    proc     = struct();
    is_valid logical = false;
    error    string  = "";
    selected_sz
    selected_summary
  end
  
  methods
    function app = SzPhotomizer(db, szid)
      
      if nargin < 1        
        db = [];
      end
      if nargin < 2
        szid = "";
      end

      app.db = db;
      app.szlist.SzID     = szid(:);
      app.szlist.Epoch(:) = nan;
      app.szlist.RS(:)    = nan;

      app.setDefaultCMAP();
      app.initUI();
      app.fillUISeizureInfo();

      % Load seizure
      if isempty(db)
        app.error = "Invalid Database"; 
        return; 
      end
                 
      app.is_valid = true;
      
    end
    
  end
  
  methods (Access=protected)

    function closeFig(app, src, event)
      closereq;
      delete(app);
    end
    
    function en = ENABLE(app, val)
      en = {'off','on'};
      en = en{val+1};
    end
    
    function removeSeizures(app, src, evt)
      
      % Get seizure IDs
      ind  = app.selected_sz;
      szid = app.ui.tbl.szlist.Data(ind,3);
      if isempty(szid), return; end

      % User Confirmation
      quest = sprintf('Remove following seizures: %s', strjoin(szid,', '));
      resp = questdlg(quest,'Remove Seizures','Remove','Cancel','Cancel');
      if ~strcmp(resp,'Remove'), return; end

      % remove from internal data
      app.selected_sz                   = [];
      app.szlist(ind,:)                 = [];
      app.ui.tbl.szlist.Data(ind,:)     = [];
      app.ui.tbl.szlist.UserData(ind,:) = [];

      % Update seizure numbering
      app.updateSzColors()

      % update plots
      app.plotPhotometry();

    end

    function loadData(app, ~, ~)
      if isempty(app.szlist), return; end
      
      % Popup PropPane
      phconfig  = app.ui.tbl.phconfig.Data;
      phconfig  = cell2table(phconfig(:,2)','VariableNames',phconfig(:,1));
      eegconfig = app.ui.tbl.eegconfig.Data;
      eegconfig = cell2table(eegconfig(:,2)','VariableNames',eegconfig(:,1));

      pstruct = struct();
      pstruct.Scorer             = "_DBTABLE";
      pstruct.Photometry_Setting = struct();
      pstruct.EEG_Setting        = struct();

      pstruct.Photometry_Setting.Load_Data            = strcmp(app.ui.tbl.phconfig.Enable,'on');
      pstruct.Photometry_Setting.Smoothing__s         = phconfig.('Smoothing (s)');
      pstruct.Photometry_Setting.Baseline_subtraction = ['none','standard','robust',phconfig.('Baseline subtraction')];
      pstruct.Photometry_Setting.Baseline_start__s    = phconfig.('Baseline start (s)');
      pstruct.Photometry_Setting.Baseline_end__s      = phconfig.('Baseline end (s)');

      pstruct.EEG_Setting.Load_Data             = strcmp(app.ui.tbl.eegconfig.Enable,'on');
      pstruct.EEG_Setting.Mode                  = ['power','coastline','dc', eegconfig.('Mode')];
      pstruct.EEG_Setting.Common_Sigmal_Removal = eegconfig.('Common Signal Removal');
      pstruct.EEG_Setting.Lowpass__Hz           = eegconfig.('Lowpass (Hz)');
      pstruct.EEG_Setting.Highpass__Hz          = eegconfig.('Highpass (Hz)');
      pstruct.EEG_Setting.Smoothing__s          = eegconfig.('Smoothing (s)');
      pstruct.EEG_Setting.Baseline_mode         = ['none','standard','robust',eegconfig.('Baseline mode')];
      pstruct.EEG_Setting.Baseline_start__s     = eegconfig.('Baseline start (s)');
      pstruct.EEG_Setting.Baseline_end__s       = eegconfig.('Baseline end (s)');
      
      P = PropPane(pstruct, 'Load Data', [300,200,300,400]);
      
      if ~P.isok, return; end
      
      % Read processing config
      proccfg = struct();
      proccfg.scorer     = string(P.Params.Scorer);
      proccfg.photometry = struct( ...
        'load',               P.Params.Photometry_Setting.Load_Data, ...
        'smooth_gau_sd__sec', P.Params.Photometry_Setting.Smoothing__s, ...
        'basline_mode',       string(P.Params.Photometry_Setting.Baseline_subtraction), ...
        'base_win__sec',      [P.Params.Photometry_Setting.Baseline_start__s P.Params.Photometry_Setting.Baseline_end__s] ...
      );
      proccfg.eeg = struct( ...
        'load',                P.Params.EEG_Setting.Load_Data, ...
        'mode',                string(P.Params.EEG_Setting.Mode), ...
        'commonsignalremoval', P.Params.EEG_Setting.Common_Sigmal_Removal, ...
        'bandpass__hz',        [P.Params.EEG_Setting.Lowpass__Hz, P.Params.EEG_Setting.Highpass__Hz], ...
        'smooth_gau_sd__sec',  P.Params.EEG_Setting.Smoothing__s, ...
        'basline_mode',        string(P.Params.EEG_Setting.Baseline_mode), ...
        'base_win__sec',       [P.Params.EEG_Setting.Baseline_start__s P.Params.EEG_Setting.Baseline_end__s]...
      );
            
      szid = app.szlist.SzID;
      isok = app.loadSeizure(szid, proccfg);
      if ~isok, return; end
            
      % Update config settings
      phconfig.('Smoothing (s)')        = proccfg.photometry.smooth_gau_sd__sec;
      phconfig.('Baseline subtraction') = cellstr(proccfg.photometry.basline_mode);
      phconfig.('Baseline start (s)')   = proccfg.photometry.base_win__sec(1);
      phconfig.('Baseline end (s)')     = proccfg.photometry.base_win__sec(2);
      app.ui.tbl.phconfig.Data(:,2)     = table2cell(phconfig)';
      if proccfg.photometry.load
        app.ui.tbl.phconfig.Enable = 'on';
      else
        app.ui.tbl.phconfig.Enable = 'off';
      end

      eegconfig.('Mode')                  = cellstr(proccfg.eeg.mode);
      eegconfig.('Common Signal Removal') = proccfg.eeg.commonsignalremoval;
      eegconfig.('Lowpass (Hz)')          = proccfg.eeg.bandpass__hz(1);
      eegconfig.('Highpass (Hz)')         = proccfg.eeg.bandpass__hz(2);
      eegconfig.('Smoothing (s)')         = proccfg.eeg.smooth_gau_sd__sec;
      eegconfig.('Baseline mode')         = cellstr(proccfg.eeg.basline_mode);
      eegconfig.('Baseline start (s)')    = proccfg.eeg.base_win__sec(1);
      eegconfig.('Baseline end (s)')      = proccfg.eeg.base_win__sec(2);
      app.ui.tbl.eegconfig.Data(:,2)      = table2cell(eegconfig)';
      if proccfg.eeg.load
        app.ui.tbl.eegconfig.Enable = 'on';
      else
        app.ui.tbl.eegconfig.Enable = 'off';
      end
      
      % Enable all UI
      app.ui.btn.align_ep.Enable = 'on';  
      app.ui.btn.align_ot.Enable = 'on';
      app.ui.btn.align_pt.Enable = 'on';
      app.ui.btn.align_bt.Enable = 'on';
      app.ui.btn.align_et.Enable = 'on';
      app.ui.btn.align_ft.Enable = 'on';
      app.ui.btn.scale_tt.Enable = 'on';
      app.ui.btn.scale_op.Enable = 'on';
      app.ui.btn.scale_oe.Enable = 'on';
      app.ui.btn.scale_pe.Enable = 'on';
      app.ui.btn.scale_be.Enable = 'on';
      app.ui.btn.scale_ft.Enable = 'on';
      app.ui.btn.multiP.Enable   = 'on';
      
      app.ui.btn.ph_icmk .Enable = 'on';
      app.ui.btn.ph_ipv  .Enable = 'on';
      app.ui.btn.ph_ccmk .Enable = 'on';
      app.ui.btn.ph_cpv  .Enable = 'on';
      app.ui.btn.ph_iir  .Enable = 'on';
      app.ui.btn.ph_ccr  .Enable = 'on';
      app.ui.btn.ph_sicmk.Enable = 'on';
      app.ui.btn.ph_sipv .Enable = 'on';
      app.ui.btn.ph_sccmk.Enable = 'on';
      app.ui.btn.ph_scpv .Enable = 'on';
      app.ui.btn.eeg     .Enable = 'on';
      app.ui.btn.eeg2    .Enable = 'on';
      app.ui.btn.eeg3    .Enable = 'on';
      app.ui.btn.eeg4    .Enable = 'on';
      app.ui.btn.eeg5    .Enable = 'on';
      app.ui.btn.eeg6    .Enable = 'on';
      app.ui.btn.eeg7    .Enable = 'on';
      app.ui.btn.eeg8    .Enable = 'on';
      app.ui.btn.eeg9    .Enable = 'on';
      app.ui.btn.eeg10   .Enable = 'on';
      app.ui.btn.eeg11   .Enable = 'on';
      app.ui.btn.eeg12   .Enable = 'on';

      app.ui.btn.export .Enable = 'on';
      app.ui.btn.refresh.Enable = 'on';
      app.ui.btn.addwin .Enable = 'on';
      app.ui.btn.delwin .Enable = 'on';
      
      app.ui.lst.axidv  .Enable = 'on';
      app.ui.lst.szcolor.Enable = 'on';
      app.ui.tbl.szlist .Enable = 'on';
      app.ui.tbl.summary.Enable = 'on';
      
      % MATLAB BUG: Set up foreground color properly: toggle it
      onalign = app.ui.btns.align(arrayfun(@(x) x.Value == 1, app.ui.btns.align));
      onscale = app.ui.btns.scale(arrayfun(@(x) x.Value == 1, app.ui.btns.scale));
      ftmp = onalign.ForegroundColor;
      onalign.ForegroundColor = [0 0 0];
      onalign.ForegroundColor = ftmp;
      ftmp = onscale.ForegroundColor;
      onscale.ForegroundColor = [0 0 0];
      onscale.ForegroundColor = ftmp;

    end
    
    function isok = loadSeizure(app, szid, cfg)
      isok = false;
      if isempty(szid) || isempty(app.db), return; end

      wb = waitbar(0, 'Loading Seizure Data ...', 'WindowStyle', 'modal');
      
      szid   = sort(string(szid));      
      szlist = cell(size(szid));
      for zz = 1:numel(szid)        
        szlist{zz} = app.loadSeizure1(szid(zz), cfg);
        
        if ~isvalid(wb), return; end
        waitbar(zz/numel(szid), wb);
      end
      app.szlist = struct2table(cat(1, szlist{:}));
      app.proc   = cfg;
      
      % Update sztable and plot
      waitbar(1, wb, 'Plotting data ...');
      app.setDefaultCMAP();
      app.fillUISeizureInfo();

      app.ui.ax.axidv.YLimMode  = 'auto';
      app.ui.ax.axheat.CLimMode = 'auto';
      app.plotPhotometry();
      close(wb);
      isok = true;
      
    end
    
    
    function fillUISeizureInfo(app)
      app.setSzColors();
      sztable = app.szlist(:,{'SzID','Epoch','RS','cmap'});      
      sztable.Plot    = true(height(sztable),1);
      sztable.line(:) = nan;
      sztable.color   = app.getSzColorHTML(sztable.cmap);
      
      % Extract photometry sources
      sztable.iCMK(:)  = "";
      sztable.iPV(:)   = "";
      sztable.cCMK(:)  = "";
      sztable.cPV(:)   = "";
      PHSRC = ["GCa","RCa","GCa2","RCa2"];
      if ismember('dbrow', app.szlist.Properties.VariableNames)
        for pp = 1:numel(PHSRC)
          pmask = app.szlist.dbrow.(PHSRC(pp)) == "iCMK";
          sztable.iCMK(pmask) = (PHSRC(pp));
          pmask = app.szlist.dbrow.(PHSRC(pp)) == "iPV";
          sztable.iPV(pmask)  = (PHSRC(pp));
          pmask = app.szlist.dbrow.(PHSRC(pp)) == "cCMK";
          sztable.cCMK(pmask) = (PHSRC(pp));
          pmask = app.szlist.dbrow.(PHSRC(pp)) == "cPV";
          sztable.cPV(pmask)  = (PHSRC(pp));
        end
      end
      sztable = sztable(:,{'color','Plot','SzID','Epoch','RS','iCMK','iPV','cCMK','cPV'});
      warning off
      sztable = convertvars(sztable,@isstring,'char');
      warning on
      app.ui.tbl.szlist.Data        = table2cell(sztable);
      app.ui.tbl.szlist.UserData    = sztable;
      app.ui.tbl.szlist.ColumnName  = [' ',' ','SzID','Ep',sztable.Properties.VariableNames(5:end)];
      app.ui.tbl.szlist.ColumnWidth = {30, 30, 115, 30, 30, 55, 55, 55, 55};
      app.ui.tbl.szlist.RowName     = {};
      
      app.ui.tbl.szlist.ColumnName{6} = sprintf('<html><table width=50 bgcolor=%02x%02x%02x><tr><td><center>iCMK</center></td></tr></table></html>', ...
        round(255*app.cmap.iCMK(1)), round(255*app.cmap.iCMK(2)), round(255*app.cmap.iCMK(3)));
      app.ui.tbl.szlist.ColumnName{7} = sprintf('<html><table width=50 bgcolor=%02x%02x%02x><tr><td><center>iPV</center></td></tr></table></html>', ...
        round(255*app.cmap.iPV(1)), round(255*app.cmap.iPV(2)), round(255*app.cmap.iPV(3)));
      app.ui.tbl.szlist.ColumnName{8} = sprintf('<html><table width=50 bgcolor=%02x%02x%02x><tr><td><center>cCMK</center></td></tr></table></html>', ...
        round(255*app.cmap.cCMK(1)), round(255*app.cmap.cCMK(2)), round(255*app.cmap.cCMK(3)));
      app.ui.tbl.szlist.ColumnName{9} = sprintf('<html><table width=50 bgcolor=%02x%02x%02x><tr><td><center>cPV</center></td></tr></table></html>', ...
        round(255*app.cmap.cPV(1)), round(255*app.cmap.cPV(2)), round(255*app.cmap.cPV(3)));
      
      phsrc = [{' '},cellstr(PHSRC)];
      app.ui.tbl.szlist.ColumnEditable = [false, true, false, false, false, true, true, true, true];
      app.ui.tbl.szlist.ColumnFormat   = {'char', 'logical', 'char', 'numeric', 'numeric', phsrc, phsrc, phsrc, phsrc};      
      
%       % column auto size
%       jScroll = findjobj(app.ui.tbl.szlist);
%       jTable = jScroll.getViewport.getView;
%       jTable.setAutoResizeMode(jTable.AUTO_RESIZE_SUBSEQUENT_COLUMNS);      
    end
    
    function initUI(app)
      
      sunlabroot = which('sunlab.app.SzPhotomizer');
      sunlabroot = fileparts(fileparts(sunlabroot));
      addpath(fullfile(sunlabroot,'icons'));
      
      ui = struct();
      ui.fig = figure('Name',app.VERSION, ...
        'NumberTitle','off','MenuBar','none','Toolbar','none',...
        'WindowKeyPressFcn', @app.processHotKey, 'CloseRequestFcn', @app.closeFig);
      ui.fig.Position(2)   = 50;
      ui.fig.Position(3:4) = app.FIGSIZE;
      brush(ui.fig,'off')
            
      % Main layout
      warning off
      ui.lay.main        = uix.HBoxFlex ('Parent', ui.fig,      'Padding', 10, 'Spacing', 15);
      ui.lay.mainleft    = uix.VBox     ('Parent', ui.lay.main, 'Padding',  0, 'Spacing',  5);
      ui.lay.mainright   = uix.VBox     ('Parent', ui.lay.main, 'Padding',  0, 'Spacing', 15);
      ui.lay.plotstop    = uix.HBox     ('Parent', ui.lay.mainright, 'Padding',  0, 'Spacing', 3);
      ui.lay.mainplots   = uix.HBox     ('Parent', ui.lay.mainright, 'Padding',  0, 'Spacing', 35);
      ui.lay.mainplots1  = uix.GridFlex ('Parent', ui.lay.mainplots, 'Padding',  0, 'Spacing', 10);
      ui.lay.plotCtrls   = uix.VBox     ('Parent', ui.lay.mainplots, 'Padding',  0, 'Spacing', 5);
      ui.lay.main.Widths = [480, -1];           
      ui.lay.mainright.Heights = [22, -1];           
      ui.lay.mainplots.Widths  = [-1, 60];           
      
      app.ui = ui;
      app.initUILeft();
      app.initUIPlotsTop();
      app.initUIPlots();
      app.initUIPlotCtrl();
      
      warning on;
    end
    
    function initUILeft(app)
      
      % Main layout
      ui = app.ui;
      ui.lay.sztoprow = uix.HBox ('Parent', ui.lay.mainleft, 'Padding', 0, 'Spacing', 5);
      ui.tbl.szlist   = uitable  ('Parent', ui.lay.mainleft, 'Enable', 'off', 'CellEditCallback', @app.processSzTable, 'CellSelectionCallback', @app.storeSelectedSz);
      ui.lay.config   = uitabgroup(ui.lay.mainleft);
      % ui.lay.config   = uix.HBox ('Parent', ui.lay.mainleft, 'Padding', 0, 'Spacing', 7);
      ui.lay.mainleft.Heights = [22, -1, 300];
      
      ui.tbl.szlist.ContextMenu = uicontextmenu(app.ui.fig);
      uimenu(ui.tbl.szlist.ContextMenu, 'Text', 'Remove highlighted seizure(s)', 'MenuSelectedFcn', @app.removeSeizures);
      
      % Top line
      ui.txt.sztxt   = uicontrol('Parent',ui.lay.sztoprow,'Style','edit', 'String','Seizure Table',...
          'Enable','inactive', 'BackgroundColor','k', 'ForegroundColor','w', 'FontWeight', 'bold');
      ui.txt.szcolor = uicontrol('Parent',ui.lay.sztoprow,'Style','text', 'String','Color code: ', 'HorizontalAlignment','right');
      ui.lst.szcolor = uicontrol('Parent',ui.lay.sztoprow,'Style','popupmenu', 'String', {'7 Color Lines','Racine Score','Chronological'}, ...
        'Value', 2, 'Enable', 'off', 'Callback', @(~,~) app.updateSzColors());
      ui.spc.sztxtb  = uix.Empty('Parent',ui.lay.sztoprow);
      ui.btn.sztxt   = uicontrol('Parent',ui.lay.sztoprow,'Style','pushbutton','BackgroundColor','y', ...
          'CData', loadicon('plotpicker-semilogx.png'), 'Callback', @(~,~) app.openSzViewer(), 'Tooltip', 'Open selected seizure in SzViewer4');     
      ui.lay.sztoprow.Widths = [230 70 100 -1 25];
      
      % Settings
      ui.tab.loaddata = uitab(ui.lay.config,'Title','Load Data');
      ui.tab.plotset  = uitab(ui.lay.config,'Title','Plot Settings');
      ui.tab.summary  = uitab(ui.lay.config,'Title','Summary Calculations');
      ui.tab.multiP   = uitab(ui.lay.config,'Title','MultiPoint Setup');

      ui.lay.multiP   = uix.HBox('Parent',ui.tab.multiP,'Padding',15)
      ui.tbl.multiP   = uitable('Parent',ui.lay.multiP,'Enable','off');

      app.ui = ui;

      app.initUILoadData();
      app.initUIPlotSet();
      app.initUISummary();

    end
    
    function initUILoadData(app)
      
      ui = app.ui;

      ui.lay.loaddata  = uix.VBox('Parent', ui.tab.loaddata, 'Spacing', 10, 'Padding', 10);      
      ui.lay.loaddata2 = uix.HBox('Parent', ui.lay.loaddata, 'Spacing', 10);      
      ui.lay.loadbtns  = uix.HBox('Parent', ui.lay.loaddata);
      ui.lay.loaddata.Heights = [-1 32];

      ui.pan.phconfig  = uix.Panel('Parent', ui.lay.loaddata2, 'title', 'Photometry Pre-Processing');
      ui.pan.eegconfig = uix.Panel('Parent', ui.lay.loaddata2, 'title', 'EEG Pre-Processing');
      ui.lay.loaddata2.Widths = [-1 -1];
      
      ui.btn.loaddata  = uicontrol('Parent', ui.lay.loadbtns, 'style', 'pushbutton', 'String', 'Load Data', ...
        'BackgroundColor', [0.7 1 0.7], 'Callback', @app.loadData);

      ui.lay.phconfig  = uix.Grid('Parent', ui.pan.phconfig, 'Padding', 10, 'Spacing', 5);
      ui.lay.eegconfig = uix.Grid('Parent', ui.pan.eegconfig, 'Padding', 10, 'Spacing', 5);
      
      % Photometry processing
      ui.tbl.phconfig  = uitable('Parent',ui.lay.phconfig);
      ui.tbl.phconfig.RowName     = {};
      ui.tbl.phconfig.ColumnName  = {'Setting','Value'};
      ui.tbl.phconfig.ColumnWidth = {120,'auto'};
      ui.tbl.phconfig.Data        = { ...
        'Smoothing (s)',        2;
        'Baseline subtraction', 'standard';
        'Baseline start (s)',   -35;
        'Baseline end (s)',     -5;
        };

      % EEG processing
      ui.tbl.eegconfig  = uitable('Parent',ui.lay.eegconfig,'Enable','off');
      ui.tbl.eegconfig.RowName     = {};
      ui.tbl.eegconfig.ColumnName  = {'Setting','Value'};
      ui.tbl.eegconfig.ColumnWidth = {120,'auto'};
      ui.tbl.eegconfig.Data        = { ...
        'Mode',                  'coastline';
        'Common Signal Removal', false;
        'Lowpass (Hz)',          12;
        'Highpass (Hz)',         120;
        'Smoothing (s)',         2;
        'Baseline mode',         'standard';
        'Baseline start (s)',    -35;
        'Baseline end (s)',      -5;
        };
      
      app.ui = ui;
      
    end
    
    function initUIPlots(app)
      
      ui = app.ui;
      
      % Average Plot
      ui.lay.plot1    = uix.VBox('Parent', ui.lay.mainplots1);      
      ui.lay.avgtitle = uix.HBox('Parent', ui.lay.plot1);
      ui.ax.axavg     = app.initax(ui.lay.plot1, 45,  5, 30);
      ui.lay.plot1.Heights = [22 -1];
      
      % Individual plots
      ui.lay.plot2    = uix.VBox('Parent', ui.lay.mainplots1);      
      ui.lay.idvtitle = uix.HBox ('Parent', ui.lay.plot2);      
      ui.ax.axidv     = app.initax(ui.lay.plot2, 45,  5,  15);
      ui.lay.plot2.Heights = [22 -1];
      
      ui.ax.axheat    = app.initax(ui.lay.mainplots1, 45,  5, 30);
      
      % Bar plots
      ui.lay.plot3    = uix.VBox('Parent', ui.lay.mainplots1);      
      ui.lay.sumtitle = uix.HBox('Parent', ui.lay.plot3);
      ui.ax.axbar     = app.initax(ui.lay.plot3, 40,  5, 30);
      ui.lay.plot3.Heights = [22 -1];      
      
      % Swarm plots and config
      ui.lay.plot4    = uix.VBox('Parent', ui.lay.mainplots1);      
      ui.spc.plot4    = uix.Empty('Parent', ui.lay.plot4);
      ui.ax.axswarm   = app.initax(ui.lay.plot4, 40,  5, 15);
      ui.lay.plot4.Heights    = [22,-1];      

      % Export Button
      ui.lay.export   = uix.HBox ('Parent', ui.lay.mainplots1);      
      ui.spc.export   = uix.Empty('Parent', ui.lay.export);
      ui.lay.export1  = uix.VBox ('Parent', ui.lay.export, 'Padding', 15);      
      ui.btn.export   = uicontrol('Parent', ui.lay.export1, 'Style', 'pushbutton', ...
        'String', 'Export Data to Excel', 'Enable', 'off', 'Callback', @app.export2excel);
      ui.lay.export.Widths = [40 -1];
      
      ui.lay.mainplots1.Widths  = [-3 -2];           
      ui.lay.mainplots1.Heights = [-6 -5 -2];           
      
      % Configure axes
      ylabel(ui.ax.axavg,'%\DeltaF/F  |  EEG');
      ylabel(ui.ax.axidv,'%\DeltaF/F  |  EEG');
      ylabel(ui.ax.axbar,'(%, dB, s)');
      ylabel(ui.ax.axswarm,'(%, dB, s)');
      ax = [ui.ax.axavg, ui.ax.axidv, ui.ax.axheat, ui.ax.axbar, ui.ax.axswarm];
      for aa = 1:numel(ax)
        enableDefaultInteractivity(ax(aa));
        axtoolbar(ax(aa),'default');
        ax(aa).Interactions = [panInteraction zoomInteraction dataTipInteraction];       
      end                  
             
      % Title bars
      ui.spc.plot1 = uix.Empty('Parent',ui.lay.avgtitle);
      ui.txt.axavg = uicontrol('Parent',ui.lay.avgtitle,'style','edit','String','Average Response','Enable','Inactive');
      ui.lay.avgtitle.Widths = [45 -1];
      
      ui.spc.plot2 = uix.Empty('Parent',ui.lay.idvtitle);
      ui.txt.axidv = uicontrol('Parent',ui.lay.idvtitle,'style','edit','String','Individual Response','Enable','Inactive');
      ui.lst.axidv = uicontrol('Parent',ui.lay.idvtitle, 'Style', 'popupmenu', 'Value', 4, 'Enable', 'off', ...
        'String', {'iCMK','iPV','cCMK','cPV','iiR','ccR','EEG1','EEG2','EEG3','EEG4','EEG5','EEG6','EEG7','EEG8','EEG9','EEG10','EEG11','EEG12','isb_iCMK','isb_iPV','isb_cCMK','isb_cPV'});
      ui.lst.axidv.Callback  = @app.updateIndividualPlots; 
      ui.lay.idvtitle.Widths = [45 -1 60];
      
      ui.spc.plot3 = uix.Empty('Parent',ui.lay.sumtitle);
      ui.txt.axsum = uicontrol('Parent',ui.lay.sumtitle,'style','edit','String','Summary Plots','Enable','Inactive');
      ui.lay.sumtitle.Widths = [40 -1];
      
      app.ui = ui;
      app.initUIPlotLines();
    end
    
    
    function initUIPlotsTop(app)
            
      ui = app.ui;

      % Refresh
      ui.btn.refresh = uicontrol ('Parent', ui.lay.plotstop, 'Style', 'pushbutton', 'Enable', 'off', 'BackgroundColor','w', ... 
          'CData', loadicon('browser_refresh.png'), 'Tooltip', 'Refresh charts', 'Callback', @(~,~) app.plotPhotometry); 
      ui.btn.gridlines = uicontrol ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'CData', loadicon('tool_grid.png'), 'Value', 0, 'Callback', @app.enableGridlines, 'Tooltip', 'Toggle gridlines on/off');
      ui.spc.toprow1d = uix.Empty  ('Parent', ui.lay.plotstop);      
      
      % Alignment selection
      ui.lab.align      = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'text',         'String', 'Quick Align:', app.LABEL_STYLE{:}); 
        ui.btn.align_ep = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'ep', 'Value', 0, 'Enable', 'off', 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Epoch',      app.OFFBUTTON_STYLE{:});
        ui.btn.align_ot = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'O',  'Value', 1, 'Enable', 'off', 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Onset',      app.ONBUTTON_STYLE{:} );
        ui.btn.align_pt = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'P',  'Value', 0, 'Enable', 'off', 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Paroxysmal', app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'g');
        ui.btn.align_bt = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'B',  'Value', 0, 'Enable', 'off', 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Behavior',   app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'm');
        ui.btn.align_et = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'E',  'Value', 0, 'Enable', 'off', 'Callback', @app.alignMarkers, 'Tooltip', 'Align to End',        app.OFFBUTTON_STYLE{:});
        ui.btn.align_ft = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'F',  'Value', 0, 'Enable', 'off', 'Callback', @app.alignMarkers, 'Tooltip', 'Align to Foxtail',    app.OFFBUTTON_STYLE{:});
      
      ui.lab.scale      = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'text',         'String', 'Scale:', app.LABEL_STYLE{:}); 
        ui.btn.scale_tt = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String',  'T', 'Value', 1, 'Enable', 'off', 'Callback', @app.scaleBySegment, 'Tooltip', 'No scaling (time-based)',            app.ONBUTTON_STYLE{:});
        ui.btn.scale_op = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'OP', 'Value', 0, 'Enable', 'off', 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Onset-Paroxysmal duration', app.OFFBUTTON_STYLE{:});
        ui.btn.scale_oe = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'OE', 'Value', 0, 'Enable', 'off', 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Onset-End duration',        app.OFFBUTTON_STYLE{:});
        ui.btn.scale_pe = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'PE', 'Value', 0, 'Enable', 'off', 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Paroxysmal-End duration',   app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'g');
        ui.btn.scale_be = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'BE', 'Value', 0, 'Enable', 'off', 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Behavior-End duration',     app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'm');
        ui.btn.scale_ft = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String', 'FT', 'Value', 0, 'Enable', 'off', 'Callback', @app.scaleBySegment, 'Tooltip', 'Scale to Foxtail duration',          app.OFFBUTTON_STYLE{:});
      
      ui.spc.toprow11   = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'text',         'String', '|', app.LABEL_STYLE{:}, 'HorizontalAlignment', 'center'); 

      ui.btn.multiP     = uicontrol  ('Parent', ui.lay.plotstop, 'Style', 'togglebutton', 'String',  'Multi Point Scaling', 'Value', 0, 'Enable', 'off', 'Callback', @app.setupMultiPoint, 'Tooltip', 'Configure Multipoint scaling', app.OFFBUTTON_STYLE{:});

      ui.btns.align     = [ui.btn.align_ep, ui.btn.align_ot, ui.btn.align_pt, ui.btn.align_bt, ui.btn.align_et, ui.btn.align_ft];
      ui.btns.scale     = [ui.btn.scale_tt, ui.btn.scale_op, ui.btn.scale_oe, ui.btn.scale_pe, ui.btn.scale_be, ui.btn.scale_ft];
      
      ui.lay.plotstop.Widths = [25 25 -1 80 25 25 25 25 25 25 45 25 25 25 25 25 25 50 130];      
      
      app.ui = ui;
    end
    
    
    function initUIPlotCtrl(app)
      
      ui = app.ui;
      
      % Average response controls
      ui.btn.ph_icmk  = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'iCMK', 'Value', 1, 'Enable', 'off', 'BackgroundColor', app.cmap.iCMK, 'Callback', @app.toggleAVG);
      ui.btn.ph_ipv   = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'iPV',  'Value', 1, 'Enable', 'off', 'BackgroundColor', app.cmap.iPV,  'Callback', @app.toggleAVG);
      ui.btn.ph_ccmk  = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'cCMK', 'Value', 1, 'Enable', 'off', 'BackgroundColor', app.cmap.cCMK, 'Callback', @app.toggleAVG);
      ui.btn.ph_cpv   = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'cPV',  'Value', 1, 'Enable', 'off', 'BackgroundColor', app.cmap.cPV,  'Callback', @app.toggleAVG);
      ui.btn.ph_iir   = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'iCMK/iPV', 'Value', 0, 'Enable', 'off', 'BackgroundColor', app.cmap.iiR, 'Callback', @app.toggleAVG);
      ui.btn.ph_ccr   = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'cCMK/cPV', 'Value', 0, 'Enable', 'off', 'BackgroundColor', app.cmap.ccR, 'Callback', @app.toggleAVG);
      ui.spc.avgspc1  = uix.Empty('Parent', ui.lay.plotCtrls);
      ui.btn.ph_sicmk = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'isb_iCMK', 'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.siCMK, 'Callback', @app.toggleAVG);
      ui.btn.ph_sipv  = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'isb_iPV',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.siPV,  'Callback', @app.toggleAVG);
      ui.btn.ph_sccmk = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'isb_cCMK', 'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.scCMK, 'Callback', @app.toggleAVG);
      ui.btn.ph_scpv  = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'isb_cPV',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.scPV,  'Callback', @app.toggleAVG);
      ui.spc.avgspc1  = uix.Empty('Parent', ui.lay.plotCtrls);
      ui.btn.eeg      = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG1',  'Value', 1, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG,  'Callback', @app.toggleAVG);
      ui.btn.eeg2     = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG2',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG2, 'Callback', @app.toggleAVG);
      ui.btn.eeg3     = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG3',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG3, 'Callback', @app.toggleAVG);
      ui.btn.eeg4     = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG4',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG4, 'Callback', @app.toggleAVG);
      ui.btn.eeg5     = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG5',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG5, 'Callback', @app.toggleAVG);
      ui.btn.eeg6     = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG6',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG6, 'Callback', @app.toggleAVG);
      ui.btn.eeg7     = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG7',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG7, 'Callback', @app.toggleAVG);
      ui.btn.eeg8     = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG8',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG8, 'Callback', @app.toggleAVG);
      ui.btn.eeg9     = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG9',  'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG9, 'Callback', @app.toggleAVG);
      ui.btn.eeg10    = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG10', 'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG10,'Callback', @app.toggleAVG);
      ui.btn.eeg11    = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG11', 'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG11,'Callback', @app.toggleAVG);
      ui.btn.eeg12    = uicontrol('Parent', ui.lay.plotCtrls, 'Style', 'togglebutton', 'String', 'EEG12', 'Value', 0, 'Enable', 'off', 'ForegroundColor', 'w', 'BackgroundColor', app.cmap.EEG12,'Callback', @app.toggleAVG);
      ui.spc.avgspc2  = uix.Empty('Parent', ui.lay.plotCtrls); 
      ui.lay.plotCtrls.Heights = [22 22 22 22 22 22 10 22 22 22 22 10 22 22 22 22 22 22 22 22 22 22 22 22 -1];
            
      ui.btn.plotvis = [ui.btn.ph_icmk, ui.btn.ph_ipv, ui.btn.ph_ccmk, ui.btn.ph_cpv, ui.btn.ph_iir, ui.btn.ph_ccr, ...
        ui.btn.ph_sicmk, ui.btn.ph_sipv, ui.btn.ph_sccmk, ui.btn.ph_scpv, ...
        ui.btn.eeg, ui.btn.eeg2, ui.btn.eeg3, ui.btn.eeg4, ui.btn.eeg5, ui.btn.eeg6, ...
        ui.btn.eeg7, ui.btn.eeg8, ui.btn.eeg9, ui.btn.eeg10, ui.btn.eeg11, ui.btn.eeg12];
      
      app.ui = ui;
    end   
    
    function initUIPlotSet(app)

      ui = app.ui;

      ui.lay.plotset  = uix.HBox ('Parent', ui.tab.plotset,  'Padding', 10, 'Spacing', 10);
      ui.pan.avgplot  = uix.Panel('Parent', ui.lay.plotset,  'title', 'Average Response');
      ui.lay.plotset2 = uix.VBox ('Parent', ui.lay.plotset,  'Padding', 0,  'Spacing', 10);
      ui.pan.idvplot  = uix.Panel('Parent', ui.lay.plotset2, 'title', 'Individual Responses');
      ui.pan.cmmplot  = uix.Panel('Parent', ui.lay.plotset2, 'title', 'Common Settings');
      uix.Empty('Parent', ui.lay.plotset2);
      ui.lay.plotset.Widths   = [-1 -1];
      ui.lay.plotset2.Heights = [85 105 -1];

      % Average response 
      ui.lay.avgplot   = uix.Grid ('Parent', ui.pan.avgplot, 'Padding', 10, 'Spacing', 5);
      ui.lbl.avgout    = uicontrol('Parent', ui.lay.avgplot, 'style', 'text', 'String', 'Outlier (sd):',     'HorizontalAlignment', 'right');
      ui.lbl.xbinsize  = uicontrol('Parent', ui.lay.avgplot, 'style', 'text', 'String', 'X bin size:',       'HorizontalAlignment', 'right');
      ui.lbl.xbinalign = uicontrol('Parent', ui.lay.avgplot, 'style', 'text', 'String', 'X bin align:',      'HorizontalAlignment', 'right');
      ui.lbl.yphscale  = uicontrol('Parent', ui.lay.avgplot, 'style', 'text', 'String', 'Photom y-scaler:',  'HorizontalAlignment', 'right');
      ui.lbl.yisbscale = uicontrol('Parent', ui.lay.avgplot, 'style', 'text', 'String', 'Isosb. y-scaler:',  'HorizontalAlignment', 'right');
      ui.lbl.yeegscale = uicontrol('Parent', ui.lay.avgplot, 'style', 'text', 'String', 'EEG y-scaler:',     'HorizontalAlignment', 'right');
      ui.lbl.yspacing  = uicontrol('Parent', ui.lay.avgplot, 'style', 'text', 'String', 'Y spacing:',        'HorizontalAlignment', 'right');
      ui.lbl.semshade  = uicontrol('Parent', ui.lay.avgplot, 'style', 'text', 'String', 'SEM shade:',        'HorizontalAlignment', 'right');

      ui.num.avgout    = uicomponent('Parent', ui.lay.avgplot, 'style', 'JSpinner');
      ui.num.xbinsize  = uicomponent('Parent', ui.lay.avgplot, 'style', 'JSpinner');
      ui.num.xbinalign = uicomponent('Parent', ui.lay.avgplot, 'Style', 'JSpinner');
      ui.num.yphscale  = uicomponent('Parent', ui.lay.avgplot, 'style', 'JSpinner');
      ui.num.yisbscale = uicomponent('Parent', ui.lay.avgplot, 'style', 'JSpinner');
      ui.num.yeegscale = uicomponent('Parent', ui.lay.avgplot, 'Style', 'JSpinner');
      ui.num.yspacing  = uicomponent('Parent', ui.lay.avgplot, 'Style', 'JSpinner');
      ui.chk.semshade  = uicontrol  ('Parent', ui.lay.avgplot, 'style', 'checkbox', 'String', '', 'Value', 1, 'Callback', @app.toggleSEMShade);

      % Individual responses
      ui.lay.idvplot   = uix.Grid ('Parent', ui.pan.idvplot, 'Padding', 10, 'Spacing', 5);
      ui.lbl.clim1     = uicontrol('Parent', ui.lay.idvplot, 'style', 'text', 'String', 'Heatmap lo:',      'HorizontalAlignment', 'right');
      ui.lbl.clim2     = uicontrol('Parent', ui.lay.idvplot, 'style', 'text', 'String', 'Heatmap hi:',      'HorizontalAlignment', 'right');
      ui.num.clim1     = uicomponent('Parent', ui.lay.idvplot, 'style', 'JSpinner');
      ui.num.clim2     = uicomponent('Parent', ui.lay.idvplot, 'Style', 'JSpinner');
      
      % Common settings
      ui.lay.cmmplot   = uix.Grid ('Parent', ui.pan.cmmplot, 'Padding', 10, 'Spacing', 5);
      ui.lbl.xlim1     = uicontrol('Parent', ui.lay.cmmplot, 'style', 'text', 'String', 'X left limit:',    'HorizontalAlignment', 'right');
      ui.lbl.xlim2     = uicontrol('Parent', ui.lay.cmmplot, 'style', 'text', 'String', 'X right limit:',   'HorizontalAlignment', 'right');
      ui.lbl.evtlines  = uicontrol('Parent', ui.lay.cmmplot, 'style', 'text', 'String', 'Alignment lines:',  'HorizontalAlignment', 'right');
      ui.num.xlim1     = uicomponent('Parent', ui.lay.cmmplot, 'style', 'JSpinner');
      ui.num.xlim2     = uicomponent('Parent', ui.lay.cmmplot, 'Style', 'JSpinner');
      ui.chk.evtlines  = uicontrol  ('Parent', ui.lay.cmmplot, 'style', 'checkbox', 'String', '', 'Value', 0, 'Callback', @app.toggleEvtLines);
      
      app.formatJSpinner(ui.num.avgout,      3,    0, Inf, 1,   '0', {@app.updateOutlierSD});
      app.formatJSpinner(ui.num.xbinsize,    1,    0, Inf, 1, '0.0', {@app.plotAvgLines});
      app.formatJSpinner(ui.num.xbinalign,   0, -Inf, Inf, 1, '0.0', {@app.plotAvgLines});
      app.formatJSpinner(ui.num.xlim1,    -100, -Inf, Inf, 5,   '0', {@app.updateXLims});
      app.formatJSpinner(ui.num.xlim2,     200, -Inf, Inf, 5,   '0', {@app.updateXLims});
      app.formatJSpinner(ui.num.clim1,       0, -Inf, Inf, 1,   '0', {@app.updateCLims});
      app.formatJSpinner(ui.num.clim2,       1, -Inf, Inf, 1,   '0', {@app.updateCLims});
      app.formatJSpinner(ui.num.yphscale,    1,    0, Inf, 1, '0.0', {@app.plotAvgLines});
      app.formatJSpinner(ui.num.yisbscale,   1,    0, Inf, 1, '0.0', {@app.plotAvgLines});
      app.formatJSpinner(ui.num.yeegscale,   1,    0, Inf, 1, '0.0', {@app.plotAvgLines});
      app.formatJSpinner(ui.num.yspacing,    0,    0, Inf, 5, '0.0', {@app.plotAvgLines});
            
      ui.lay.avgplot.Heights = 22*ones(7,1);
      ui.lay.avgplot.Widths  = [85 -1];

      ui.lay.idvplot.Heights = 22*ones(2,1);
      ui.lay.idvplot.Widths  = [85 -1];

      ui.lay.cmmplot.Heights = 22*ones(3,1);
      ui.lay.cmmplot.Widths  = [85 -1];

      app.ui = ui;
    end
    
    function initUISummary(app)

      ui = app.ui;

      % ui.lay.summary  = uix.HBox ('Parent', ui.tab.summary, 'Padding', 10, 'Spacing', 10);
      % ui.pan.sumplots = uix.Panel('Parent', ui.lay.summary, 'title', 'Summary Plots');
      % ui.lay.summary.Widths = -1;

      % Summary calculations
      ui.lay.summary  = uix.VBox('Parent', ui.tab.summary, 'Padding', 10, 'Spacing', 10);
      ui.tbl.summary  = uitable ('Parent', ui.lay.summary, 'Enable', 'off', ...
        'CellSelectionCallback', @app.selectSummaryTable, ...
        'CellEditCallback',      @app.updateSummary);
      ui.lay.sumbutts = uix.HBox('Parent', ui.lay.summary);
      ui.lay.summary.Heights = [-1 25];      

      % Configuration table
      ui.tbl.summary.ColumnName     = {'Label','Routine','Start','End','base','norm'};
      ui.tbl.summary.ColumnWidth    = {50,50,40,40,38,38};
      ui.tbl.summary.ColumnFormat   = {'char',app.ROUTINES,'numeric','numeric','logical','logical'};
      ui.tbl.summary.ColumnEditable = true;
      ui.tbl.summary.RowName        = {};
      ui.tbl.summary.Data           = {    ...
        'Pre',  'mean', -20,  0, false, false; ...
        'Stim', 'mean',   0, 30, false, false; ...
        'Post', 'mean',  30, 50, false, false; ...
      };        
      
      % Buttons
      ui.btn.delwin   = uicontrol('Parent', ui.lay.sumbutts, 'style', 'pushbutton', 'String', '-', 'Enable', 'off', 'Callback', @app.deleteSummaryRow, 'Tooltip', 'Delete selected row');
      ui.spc.sumbutts = uix.Empty('Parent', ui.lay.sumbutts);
      ui.btn.addwin   = uicontrol('Parent', ui.lay.sumbutts, 'style', 'pushbutton', 'String', '+', 'Enable', 'off', 'Callback', @app.addSummaryRow, 'Tooltip', 'Add new row');
      ui.lay.sumbutts.Widths = [25 -1 25];
      
      app.ui = ui;
    end

    function initUIPlotLines(app)
      
      ui = app.ui;

      % Average data
      xx = -100:20:200;
      hold(ui.ax.axavg,'on');
      ui.plt.eeg12    = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+15, rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG12});
      ui.plt.eeg11    = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+14, rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG11});
      ui.plt.eeg10    = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+13, rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG10});
      ui.plt.eeg9     = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+12, rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG9});
      ui.plt.eeg8     = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+11, rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG8});
      ui.plt.eeg7     = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+10, rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG7});
      ui.plt.eeg6     = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+9,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG6});
      ui.plt.eeg5     = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+8,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG5});
      ui.plt.eeg4     = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+7,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG4});
      ui.plt.eeg3     = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+6,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG3});
      ui.plt.eeg2     = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+5,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG2});
      ui.plt.eeg      = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+4,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.EEG});
      ui.plt.ph_sicmk = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx)),    rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.siCMK});
      ui.plt.ph_sipv  = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+1,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.siPV});
      ui.plt.ph_sccmk = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+2,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.scCMK});
      ui.plt.ph_scpv  = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+3,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.scPV});
      ui.plt.ph_icmk  = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx)),    rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.iCMK});
      ui.plt.ph_ipv   = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+1,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.iPV});
      ui.plt.ph_ccmk  = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+2,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.cCMK});
      ui.plt.ph_cpv   = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+3,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.cPV});
      ui.plt.ph_iir   = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+3,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.iiR});
      ui.plt.ph_ccr   = sunlab.utils.shadedErrorBar(ui.ax.axavg, xx, rand(size(xx))+3,  rand(size(xx))/3, 'lineprops', {'LineWidth', 2, 'Color', app.cmap.ccR});
      hold(ui.ax.axavg,'off');
      
      % Heat map
      ui.plt.heatmap = imagesc(ui.ax.axheat, rand(10,100),[0 1]);
      colormap(ui.ax.axheat,jet);    
      ylabel(ui.ax.axheat, 'Sz#');
%       addlistener(ui.ax.axheat.YRuler, 'MarkedClean', @app.relabelHeatmapSz);
      
      % Summary bar
      xx = 1:3;
      hold(ui.ax.axbar,'on');
      ui.bar.icmk    = bar(ui.ax.axbar, 1+xx,  rand(1,3), 'FaceColor', app.cmap.iCMK);
      ui.bar.ipv     = bar(ui.ax.axbar, 2+xx,  rand(1,3), 'FaceColor', app.cmap.iPV);
      ui.bar.ccmk    = bar(ui.ax.axbar, 3+xx,  rand(1,3), 'FaceColor', app.cmap.cCMK);
      ui.bar.cpv     = bar(ui.ax.axbar, 4+xx,  rand(1,3), 'FaceColor', app.cmap.cPV);
      ui.bar.iir     = bar(ui.ax.axbar, 3+xx,  rand(1,3), 'FaceColor', app.cmap.iiR);
      ui.bar.ccr     = bar(ui.ax.axbar, 4+xx,  rand(1,3), 'FaceColor', app.cmap.ccR);
      ui.bar.sicmk   = bar(ui.ax.axbar, 1+xx,  rand(1,3), 'FaceColor', app.cmap.siCMK);
      ui.bar.sipv    = bar(ui.ax.axbar, 2+xx,  rand(1,3), 'FaceColor', app.cmap.siPV);
      ui.bar.sccmk   = bar(ui.ax.axbar, 3+xx,  rand(1,3), 'FaceColor', app.cmap.scCMK);
      ui.bar.scpv    = bar(ui.ax.axbar, 4+xx,  rand(1,3), 'FaceColor', app.cmap.scPV);
      ui.bar.eeg     = bar(ui.ax.axbar, 5+xx,  rand(1,3), 'FaceColor', app.cmap.EEG);
      ui.bar.eeg2    = bar(ui.ax.axbar, 6+xx,  rand(1,3), 'FaceColor', app.cmap.EEG2);
      ui.bar.eeg3    = bar(ui.ax.axbar, 7+xx,  rand(1,3), 'FaceColor', app.cmap.EEG3);
      ui.bar.eeg4    = bar(ui.ax.axbar, 8+xx,  rand(1,3), 'FaceColor', app.cmap.EEG4);
      ui.bar.eeg5    = bar(ui.ax.axbar, 9+xx,  rand(1,3), 'FaceColor', app.cmap.EEG5);
      ui.bar.eeg6    = bar(ui.ax.axbar, 10+xx, rand(1,3), 'FaceColor', app.cmap.EEG6);
      ui.bar.eeg7    = bar(ui.ax.axbar, 11+xx, rand(1,3), 'FaceColor', app.cmap.EEG7);
      ui.bar.eeg8    = bar(ui.ax.axbar, 12+xx, rand(1,3), 'FaceColor', app.cmap.EEG8);
      ui.bar.eeg9    = bar(ui.ax.axbar, 13+xx, rand(1,3), 'FaceColor', app.cmap.EEG9);
      ui.bar.eeg10   = bar(ui.ax.axbar, 14+xx, rand(1,3), 'FaceColor', app.cmap.EEG10);
      ui.bar.eeg11   = bar(ui.ax.axbar, 15+xx, rand(1,3), 'FaceColor', app.cmap.EEG11);
      ui.bar.eeg12   = bar(ui.ax.axbar, 16+xx, rand(1,3), 'FaceColor', app.cmap.EEG12);      
      ui.barse.icmk    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.ipv     = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.ccmk    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.cpv     = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.iir     = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.ccr     = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.sicmk   = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.sipv    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.sccmk   = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.scpv    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg     = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg2    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg3    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg4    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg5    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg6    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg7    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg8    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg9    = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg10   = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg11   = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      ui.barse.eeg12   = errorbar(ui.ax.axbar, nan(1,3), nan(1,3), nan(1,3), 'k', 'Marker', 'none', 'LineStyle', 'none', 'CapSize', 0);
      hold(ui.ax.axbar,'off');
      
      hold(ui.ax.axswarm,'on')
      ui.plt.swarm{1} = swarmchart(ui.ax.axswarm, 1*ones(1,10), randn(1,10), 25, 'XJitterWidth', 0.3);
      ui.plt.swarm{2} = swarmchart(ui.ax.axswarm, 2*ones(1,10), randn(1,10), 25, 'XJitterWidth', 0.3);
      ui.plt.swarm{3} = swarmchart(ui.ax.axswarm, 3*ones(1,10), randn(1,10), 25, 'XJitterWidth', 0.3);
      hold(ui.ax.axswarm,'off')
      
      app.ui = ui;
    end
        
    function ax = initax(app, parent, leftpad, toppad, botpad, varargin)
      axpad = uix.Grid ('Parent', parent, 'Padding',  0, 'Spacing', 0);
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
      ax    = axes     ('Parent', axpad,  app.AXES_STYLE{:}, varargin{:});
      axpad.Widths  = [leftpad -1];
      axpad.Heights = [toppad, -1 botpad];      
    end    

    function plotPhotometry(app)

      % Prepare re-usable data
      [align,scale,tbase] = app.prepPlotData();
      app.prepDataSummary();
      app.ui.num.xlim1.Value = tbase(1);
      app.ui.num.xlim2.Value = tbase(end);
      
      % Plot averages
      set(app.ui.ax.axavg, 'YLimMode', 'auto');
      app.plotAvgLines();      
      
      % Plot individual lines
      app.plotIndividualLines();
      
      % Plot summary
      app.plotSummary();
      app.plotSummary1();
      
      % Tidy up
      if isnumeric(scale)
        xlabel(app.ui.ax.axavg,'time (s)');
        xlabel(app.ui.ax.axheat,'time (s)');
      else
        xlabel(app.ui.ax.axavg,'scaled (%)');
        xlabel(app.ui.ax.axheat,'scaled (%)');
      end     
      
      linkaxes([app.ui.ax.axavg, app.ui.ax.axidv, app.ui.ax.axheat], 'x');
      im = findobj(app.ui.ax.axheat.Children,'Type','image');      
      xlim(app.ui.ax.axavg, im.XData([1 end]));
    end   
    
    function toggleSEMShade(app, src, evt)
      fnames = fieldnames(app.ui.plt);
      fnames = fnames(startsWith(fnames,{'ph_','eeg'}));
      shades = cellfun(@(x) app.ui.plt.(x).patch,   fnames);
      if src.Value
        mainL  = cellfun(@(x) app.ui.plt.(x).mainLine.Visible, fnames, 'UniformOutput', false);
        [shades.Visible] = deal(mainL{:});
      else
        [shades.Visible] = deal('off');
      end
    end

    function toggleEvtLines(app, src, evt)

      % clear existing lines
      if isfield(app.ui,'evtlines') && isfield(app.ui.evtlines,'axavg')
        delete(app.ui.evtlines.axavg)
        delete(app.ui.evtlines.axidv)
        delete(app.ui.evtlines.axheat);
        app.ui.evtlines.axavg  = [];
        app.ui.evtlines.axidv  = [];
        app.ui.evtlines.axheat = [];
      end

      % draw new lines
      if src.Value == 1
  
        % Multi point alignment
        if app.ui.btn.multiP.Value && ~isempty(app.ui.btn.multiP.UserData)
          xpos = cell2mat(app.ui.tbl.multiP.Data(:,1));
  
        else        
          scale = app.getXScale();
          if iscell(scale)
            xpos = [0 100];
          else
            xpos = 0;
          end
        end      
        
        if ~isempty(xpos)
          app.ui.evtlines.axavg  = xline(app.ui.ax.axavg, xpos);
          app.ui.evtlines.axidv  = xline(app.ui.ax.axidv, xpos);
          app.ui.evtlines.axheat = xline(app.ui.ax.axheat,xpos);
        end
      end


    end

    function updateXLims(app, src, evt)
      xlim(app.ui.ax.axavg, [app.ui.num.xlim1.Value app.ui.num.xlim2.Value]);
    end

    function updateCLims(app, src, evt)
      clim(app.ui.ax.axheat, [app.ui.num.clim1.Value app.ui.num.clim2.Value]);
    end

    function plotAvgLines(app, src, evt)

      ch_offset = app.ui.num.yspacing.Value;

      app.plotAvgEEG1('EEG12', 12*ch_offset);
      app.plotAvgEEG1('EEG11', 11*ch_offset);
      app.plotAvgEEG1('EEG10', 10*ch_offset);
      app.plotAvgEEG1('EEG9',  9*ch_offset);
      app.plotAvgEEG1('EEG8',  8*ch_offset);
      app.plotAvgEEG1('EEG7',  7*ch_offset);
      app.plotAvgEEG1('EEG6',  6*ch_offset);
      app.plotAvgEEG1('EEG5',  5*ch_offset);
      app.plotAvgEEG1('EEG4',  4*ch_offset);
      app.plotAvgEEG1('EEG3',  3*ch_offset);
      app.plotAvgEEG1('EEG2',  2*ch_offset);
      app.plotAvgEEG1('EEG',   1*ch_offset);
      app.plotAvgPhotometry1('iCMK',  0*ch_offset);
      app.plotAvgPhotometry1('iPV',  -1*ch_offset);
      app.plotAvgPhotometry1('cCMK', -2*ch_offset);
      app.plotAvgPhotometry1('cPV',  -3*ch_offset);
      app.plotAvgPhotometry1('iiR',  -4*ch_offset);
      app.plotAvgPhotometry1('ccR',  -5*ch_offset);
      app.plotAvgPhotometry1('siCMK',  0*ch_offset);
      app.plotAvgPhotometry1('siPV',  -1*ch_offset);
      app.plotAvgPhotometry1('scCMK', -2*ch_offset);
      app.plotAvgPhotometry1('scPV',  -3*ch_offset);
      xlim(app.ui.ax.axavg, [app.ui.num.xlim1.Value app.ui.num.xlim2.Value])
      if ~isfield(app.proc,'eeg')
        eegmode = 'EEG';
      else
        eegmode = app.proc.eeg.mode;
      end
      ylabel(app.ui.ax.axavg, sprintf('\\DeltaF/F x%.f  |  %s x%.f', ...
        app.ui.num.yphscale.Value, eegmode, app.ui.num.yeegscale.Value))
    end
    
    function [align,scale,newTS] = prepPlotData(app)
      
      % Multi point alignment
      if app.ui.btn.multiP.Value && ~isempty(app.ui.btn.multiP.UserData)
        
        % FIXME: align multiP_cfg.sztable to app.szlist SeizureID

        multiP_cfg = app.ui.btn.multiP.UserData;
        newSegTime = multiP_cfg.sztable.newSegTime;
        orgSegTime = multiP_cfg.sztable.orgSegTime;

        tmin = min(newSegTime(:));
        tmax = max(newSegTime(:));
        if tmin <= 0 && tmax >= 0
          tbase1 = 0:-multiP_cfg.xres:tmin;
          tbase2 = 0:multiP_cfg.xres:tmax;
          newTS  = [fliplr(tbase1(2:end)) tbase2];
        elseif tmin >= 0 && tmax >= 0
          newTS  = 0:multiP_cfg.xres:tmax;
          newTS(newTS < tmin) = [];
        elseif tmin <= 0 && tmax <= 0
          newTS  = 0:-multiP_cfg.xres:tmin;
          newTS(newTS > tmax) = [];
          newTS  = fliplr(newTS);
        end

        app.mpalignSzPhotometryData(orgSegTime, newSegTime, newTS);
        app.mpalignSzEEGData       (orgSegTime, newSegTime, newTS);
        align = multiP_cfg;
        scale = 'multip';        

      % Singale point alignment
      % FIXME: maybe convert to the same multipoint scheme
      else

        align = app.getXAlignment();
        [scale,newTS] = app.getXScale();
        if strcmp(align, 'EndTime__sec')
          if isnumeric(scale)
            newTS = fliplr(-newTS)+40;
          else
            newTS = fliplr(-newTS)+100;
          end        
        end       
        if strcmp(align, 'FT_START_MIN__sec')
          if isnumeric(scale)
            newTS = fliplr(-newTS)+40;
          else
            newTS = fliplr(-newTS)+200;
          end        
        end       
        newTS = newTS(:);
        app.alignSzPhotometryData(align, scale, newTS);
        app.alignSzEEGData(align, scale, newTS);

      end

      % Align photometry data
      app.prepPhotometryData('iCMK',newTS);
      app.prepPhotometryData('iPV', newTS);
      app.prepPhotometryData('cCMK',newTS);
      app.prepPhotometryData('cPV', newTS);
      app.prepPhotometryRatio('iCMK', 'iPV', 'iiR', newTS);
      app.prepPhotometryRatio('cCMK', 'cPV', 'ccR', newTS);
      
      % Align EEG power
      app.prepEEGData('EEG',  newTS);
      app.prepEEGData('EEG2', newTS);
      app.prepEEGData('EEG3', newTS);
      app.prepEEGData('EEG4', newTS);
      app.prepEEGData('EEG5', newTS);
      app.prepEEGData('EEG6', newTS);
      app.prepEEGData('EEG7', newTS);
      app.prepEEGData('EEG8', newTS);
      app.prepEEGData('EEG9', newTS);
      app.prepEEGData('EEG10', newTS);
      app.prepEEGData('EEG11', newTS);
      app.prepEEGData('EEG12', newTS);
      
    end
    
    function mpalignSzPhotometryData(app, orgSegTime, newSegTime, newTS)
      % [sadat, saTS] = multipoint_scale_align(data, orgTS, orgSegTime, newSegTime, newTS, cfg);

      for ii = 1:height(app.szlist)
        if isempty(app.szlist.Photom{ii}.Time)
          app.szlist.Photom{ii}.AlignedData = struct();
          continue;
        end
        phdat = app.szlist.Photom{ii}.Data;
        orgTS = app.szlist.Photom{ii}.Time;

        phdat = sunlab.eeg.multipoint_scale_align(phdat, orgTS, orgSegTime(ii,:), newSegTime(ii,:), newTS);
        phdat = num2cell(phdat,1);
        app.szlist.Photom{ii}.AlignedData = cell2struct(phdat, app.szlist.Photom{ii}.ChannelID, 2);

      end
    end    

    function alignSzPhotometryData(app, align, scale, tbase)
      for ii = 1:height(app.szlist)
        if isempty(app.szlist.Photom{ii}.Time)
          app.szlist.Photom{ii}.AlignedData = struct();
          continue;
        end
        if isnumeric(scale)
          xscale = scale;
        elseif any(~isfield(app.szlist.szdat{ii},scale)) || isnan(app.szlist.szdat{ii}.(scale{1})) || isnan(app.szlist.szdat{ii}.(scale{2}))
          xscale = nan;
        else
          xscale = app.szlist.szdat{ii}.(scale{2}) - app.szlist.szdat{ii}.(scale{1});
          xscale = max(1,xscale) / 100;  % set minmum of 1 sec
        end
        if ~isfield(app.szlist.szdat{ii},align) || isnan(app.szlist.szdat{ii}.(align)) || isnan(xscale)
          phdat  = nan(numel(tbase),size(app.szlist.Photom{ii}.Data,2));
        else
          tsalign = app.szlist.Photom{ii}.Time - app.szlist.szdat{ii}.(align);
          tsalign = tsalign / xscale;
          phdat   = app.szlist.Photom{ii}.Data;
          phdat   = matlab.internal.math.interp1(tsalign,phdat,'nearest','nearest',tbase);
        end
        phdat   = num2cell(phdat,1);
        app.szlist.Photom{ii}.AlignedData = cell2struct(phdat, app.szlist.Photom{ii}.ChannelID, 2);
      end
    end    
    
    function prepPhotometryData(app, ph_channel, tbase)
      phidx    = contains(app.ui.tbl.szlist.ColumnName,ph_channel);
      phtable  = nan(numel(tbase),height(app.szlist));
      isbtable = nan(numel(tbase),height(app.szlist));
      for ii = 1:height(app.szlist)        
        phmap  = app.ui.tbl.szlist.Data{ii,phidx};
        isbmap = "";
        switch phmap
          case "GCa"
            isbmap = 'IGa';
          case "GCa2"
            isbmap = 'IGa2';
          case "RCa"
            isbmap = 'IRa';
          case "RCa2"
            isbmap = 'IRa2';
        end
        if ~isempty(strtrim(phmap))
          phtable(:,ii)  = app.szlist.Photom{ii}.AlignedData.(['PHOTOM_',phmap]);
          if isbmap ~= ""
            isbtable(:,ii) = app.szlist.Photom{ii}.AlignedData.(['PHOTOM_',isbmap]);
          end
        end
      end
      app.plotdata.(ph_channel)     = struct('tsalign', tbase, 'data', phtable,  'szid', app.szlist.SzID);
      app.plotdata.("s"+ph_channel) = struct('tsalign', tbase, 'data', isbtable, 'szid', app.szlist.SzID);
    end

    function prepPhotometryRatio(app, ph1, ph2, phlabel, tbase)
      phidx1 = contains(app.ui.tbl.szlist.ColumnName,ph1);
      phidx2 = contains(app.ui.tbl.szlist.ColumnName,ph2);
      phtable = nan(numel(tbase),height(app.szlist));
      for ii = 1:height(app.szlist)        
        phmap1 = app.ui.tbl.szlist.Data{ii,phidx1};
        phmap2 = app.ui.tbl.szlist.Data{ii,phidx2};
        if ~isempty(strtrim(phmap1)) && ~isempty(strtrim(phmap2))
          adata1 = app.szlist.Photom{ii}.AlignedData.(['PHOTOM_',phmap1]);
          adata2 = app.szlist.Photom{ii}.AlignedData.(['PHOTOM_',phmap2]);
          phtable(:,ii) = (adata1 + 1) ./ (adata2 + 1) - 1;
        end
      end
      app.plotdata.(phlabel) = struct('tsalign', tbase, 'data', phtable, 'szid', app.szlist.SzID);
    end
    
    function prepDataSummary(app)
      
      % Calculate summary data
      windata = app.ui.tbl.summary.Data;
      src = fieldnames(app.plotdata);
      for ss = 1:numel(src)
        dat_ = app.plotdata.(src{ss});
        dat_.summary    = cell(1,size(windata,1));
        dat_.apply_base = true(1,size(windata,1));
        dat_.apply_norm = true(1,size(windata,1));
        dat_.plot_scale = 100*ones(1,size(windata,1));
        for ww = 1:size(windata,1)
          tstart = dat_.tsalign >= windata{ww,3};
          tmask  = tstart & dat_.tsalign <= windata{ww,4};
          tstart = find(tstart,1);
          dat_.summary{ww} = nan(1,size(dat_.data,2));
          switch windata{ww,2}
            case {'mean'}
              dat_.summary{ww} = mean(dat_.data(tmask,:),1);
            case {'max'}
              if any(tmask)
                dat_.summary{ww} = max(dat_.data(tmask,:),[],1);
              end
            case {'min'}
              if any(tmask)
                dat_.summary{ww} = min(dat_.data(tmask,:),[],1);
              end
            case {'point'}
              if ~isempty(tstart)
                dat_.summary{ww} = dat_.data(tstart,:);
              end
            case {'std'}
              dat_.summary{ww}    = std(dat_.data(tmask,:),[],1);
              dat_.apply_base(ww) = false;
            case {'Tmax'}
              if any(tmask)
                [~,tidx] = max(dat_.data(tmask,:),[],1);
                ts = dat_.tsalign(tmask);
                dat_.summary{ww} = ts(tidx);
                dat_.summary{ww} = dat_.summary{ww}(:)';
              end
              dat_.apply_base(ww) = false;
              dat_.apply_norm(ww) = false;
              dat_.plot_scale(ww) = 1;
            case {'Tmin'}
              if any(tmask)
                [~,tidx] = min(dat_.data(tmask,:),[],1);
                ts = dat_.tsalign(tmask);
                dat_.summary{ww} = ts(tidx);
                dat_.summary{ww} = dat_.summary{ww}(:)';
              end
              dat_.apply_base(ww) = false;
              dat_.apply_norm(ww) = false;
              dat_.plot_scale(ww) = 1;
          end
        end
        app.plotdata.(src{ss}) = dat_;
      end
      
      % Update baseline and normalizing scalers
      app.setBaseNorm();
      
      % Update plot handles
      app.prepSummaryPlots();
      
    end
    
    function prepSummaryPlots(app)
      
      ui = app.ui;
      
      nSummary = size(app.ui.tbl.summary.Data,1);
      
      % Summary bar
      xx = 1:nSummary;
      xx = xx - mean(xx);
      xx = xx / max([1 xx]);
      xx = xx * 0.2;
      src  = fieldnames(ui.bar);
      for ss = 1:numel(src)
        set(ui.bar.(src{ss}), 'XData', ss + xx, 'YData', rand(1,nSummary));
      end
      
      cla(ui.ax.axswarm)
      hold(ui.ax.axswarm,'on')
      ui.plt.swarm = cell(1,nSummary);
      for ii = 1:nSummary
        ui.plt.swarm{ii} = swarmchart(ui.ax.axswarm, ii*ones(1,10), randn(1,10), 25, 'XJitterWidth', 0.3);
      end
      hold(ui.ax.axswarm,'off')
      
      app.ui = ui;
    end
    
    function plotIndividualLines(app)
      xlabel_ = app.ui.ax.axheat.XLabel.String;
      ch = app.ui.lst.axidv.String{app.ui.lst.axidv.Value};
      if strcmp(ch,'EEG1')
        ch = 'EEG';
      end

      % Retain user manipulated y-range
      keepy = false;
      if strcmp(app.ui.ax.axidv.YLimMode,'manual')
        keepy = true;
        yl = app.ui.ax.axidv.YLim;
      end

      if startsWith(ch,'EEG')
        app.plotIndividualEEG1(ch);     
      elseif startsWith(ch,'isb_')
        ch_ = ['s',ch(5:end)];
        app.plotIndividualPhotometry1(ch_);
      else
        app.plotIndividualPhotometry1(ch);     
      end
      app.ui.ax.axheat.XLabel.String = xlabel_;
      app.ui.ax.axidv.XGrid = app.ui.btn.gridlines.Value;
      app.ui.ax.axidv.YGrid = app.ui.btn.gridlines.Value;   
      app.ui.ax.axidv.Box   = 'off';   
      if keepy
        app.ui.ax.axidv.YLim  = yl;
      end
      
      % re-enable interactions
      enableDefaultInteractivity(app.ui.ax.axidv);
      axtoolbar(app.ui.ax.axidv,'default');
      app.ui.ax.axidv.Interactions  = [panInteraction zoomInteraction dataTipInteraction];       
      app.ui.ax.axheat.Interactions = [panInteraction zoomInteraction dataTipInteraction];    

      % upate event lines
      app.toggleEvtLines(app.ui.chk.evtlines);
    end
        
    function plotIndividualPhotometry1(app, channel) 
      mergedph = app.plotdata.(channel);
      dat = app.getBaseNormData(channel);
      
      % FIXME: getBaseNorm() called twice, separately for Indv and Avg plots 
      %        --> reduce redundancy

      % Line plot
      onoff   = {'off','on'};
      sel     = cat(1,app.ui.tbl.szlist.Data{:,2});
      linevis = onoff(sel'+1);
      lines   = plot(app.ui.ax.axidv, mergedph.tsalign, 100*dat);
      [lines.Visible] = deal(linevis{:});
      app.ui.tbl.szlist.UserData.line = lines;
      colororder(app.ui.ax.axidv, app.szlist.cmap);
      set(app.ui.ax.axidv, 'FontSize', 8);
      ylabel(app.ui.ax.axidv,'\DeltaF/F (%)');
      
      % outlier lines
      outsd = app.ui.num.avgout.Value;
      m     = mean(dat(:,sel),2,'omitnan');
      sd    = std(dat(:,sel),[],2,'omitnan');      
      hold(app.ui.ax.axidv,'on')
      outlines = plot(app.ui.ax.axidv, mergedph.tsalign, 100*(sd*outsd*[-1 1] + m), 'Color', [1 0.9 0.9], 'LineWidth', 1.5);
      uistack(outlines,'bottom');
      hold(app.ui.ax.axidv,'off')
      xlim(app.ui.ax.axidv, [app.ui.num.xlim1.Value app.ui.num.xlim2.Value]);
      
      % Heat map
      app.ui.plt.heatmap.UserData = {mergedph.tsalign, 100*dat'};
      app.updateHeatMap();      
    end

    function plotIndividualEEG1(app, channel)            
       
      mergedph = app.plotdata.(channel);
      dat = app.getBaseNormData(channel);
            
      % Line plot
      onoff   = {'off','on'};
      sel     = cat(1,app.ui.tbl.szlist.Data{:,2});
      linevis = onoff(sel'+1);
      lines   = plot(app.ui.ax.axidv, mergedph.tsalign, dat);
      [lines.Visible] = deal(linevis{:});
      app.ui.tbl.szlist.UserData.line  = lines;

      % outlier lines
      outsd = app.ui.num.avgout.Value;
      m     = mean(dat(:,sel),2,'omitnan');
      sd    = std(dat(:,sel),[],2,'omitnan');      
      hold(app.ui.ax.axidv,'on')
      outlines = plot(app.ui.ax.axidv, mergedph.tsalign, sd*outsd*[-1 1] + m, 'Color', [1 0.9 0.9], 'LineWidth', 1.5);
      uistack(outlines,'bottom');
      hold(app.ui.ax.axidv,'off')
      xlim(app.ui.ax.axidv, [app.ui.num.xlim1.Value app.ui.num.xlim2.Value]);

      colororder(app.ui.ax.axidv, app.szlist.cmap);
      set(app.ui.ax.axidv, 'FontSize', 8);
      switch app.proc.eeg.mode
        case "power"
          ylabel(app.ui.ax.axidv,'Power (dB)');
        case "coastline"
          ylabel(app.ui.ax.axidv,'Coastline (dB)');
        case "dc"
          ylabel(app.ui.ax.axidv,'DC (mV)');
        otherwise
          ylabel(app.ui.ax.axidv,'unknown units');
      end
      
      % Heat map
      app.ui.plt.heatmap.UserData = {mergedph.tsalign, dat'};
      app.updateHeatMap();
    end
    
    function updateHeatMap(app)
      cchange = false;
      if strcmp(app.ui.ax.axheat.CLimMode,'manual')
        cchange = 1;
        cl = app.ui.ax.axheat.CLim;
      end

      szmask = cat(1,app.ui.tbl.szlist.Data{:,2}); 
      dat = app.ui.plt.heatmap.UserData;
      yy  = 1:size(dat{2},1);
      app.ui.plt.heatmap.UserData{3} = yy(szmask);
      app.ui.plt.heatmap.CData = dat{2}(szmask,:);
      app.ui.plt.heatmap.XData = dat{1};
      if sum(szmask) ~= 0
        set(app.ui.ax.axheat,'YLim',[0.5 sum(szmask)+0.5],'YTick',1:sum(szmask),'YTickLabel',yy(szmask));
      end
      if cchange
        app.ui.ax.axheat.CLim = cl;
      else
        cl = app.ui.ax.axheat.CLim;
        app.ui.num.clim1.Value = cl(1);
        app.ui.num.clim2.Value = cl(2);
      end

      % Re-enable toolbar
      axtoolbar(app.ui.ax.axheat,'default');
      
    end
    
    function plotAvgPhotometry1(app, ph_channel, offset)
      if ~exist('offset','var'), offset = 0; end

      mergedph = app.plotdata.(ph_channel);      
      szmask   = cat(1,app.ui.tbl.szlist.Data{:,2});
      phdat    = app.getBaseNormData(ph_channel);      
      phdat    = phdat(:,szmask);
      
      [phdat,tt] = app.getXBins(phdat, mergedph.tsalign);
      phdat = phdat * app.ui.num.yphscale.Value;
      if ph_channel(1) == 's'
        phdat = phdat * app.ui.num.yisbscale.Value;
      end
      
      % Remove outliers
      outsd  = app.ui.num.avgout.Value;
      zphdat = normalize(phdat,2);
      phdat(abs(zphdat)>outsd) = nan;
      phdat  = fillmissing(phdat,'makima','MaxGap',30,'EndValues','none');

      m  = mean(phdat,2,'omitnan');
      se = std(phdat,[],2,'omitnan') ./ sqrt(sum(~isnan(phdat),2));
      m  = 100*m + offset;
      se = 100*se;
      
      % Update existing plot
      H  = app.ui.plt.(['ph_',lower(ph_channel)]);
      H.mainLine.XData = tt;
      H.mainLine.YData = m;
      H.edge(1).XData  = tt;
      H.edge(2).XData  = tt;
      H.edge(1).YData  = m-se;
      H.edge(2).YData  = m+se;

      % skips nan for patches
      nanmask = isnan(m+se);
      H.patch.XData = [tt(~nanmask); flipud(tt(~nanmask))];
      H.patch.YData = [m(~nanmask)-se(~nanmask); flipud(m(~nanmask)+se(~nanmask))];

      btn = app.ui.btn.(['ph_',lower(ph_channel)]);
      if all(isnan(m))
        btn.Value = 0;
      end
      visible = btn.Value;
      set(H.all,'Visible',visible);
      app.ui.btn.(['ph_',lower(ph_channel)]).UserData = H;
    end    
    
    function plotSummary(app)
      
      % Seizure and plot selections
      szmask = cat(1,app.ui.tbl.szlist.Data{:,2});
      plmask = logical([app.ui.btn.plotvis.Value]);      
      src    = fieldnames(app.plotdata);
      
      % Plot bar graph
      xx = 1;
      xstr = {};
      for ss = 1:numel(src)
        bh = app.ui.bar.(lower(src{ss}));
        
        if ~plmask(ss)
          bh.Visible = 0;
          app.ui.barse.(lower(src{ss})).Visible = 0;
          continue;        
        end        
        
        dat        = app.plotdata.(src{ss}).summary;
        apply_base = app.plotdata.(src{ss}).apply_base';
        apply_norm = app.plotdata.(src{ss}).apply_norm';
        plot_scale = app.plotdata.(src{ss}).plot_scale;
        baseline   = app.plotdata.(src{ss}).base(szmask) .* apply_base;
        normscaler = repmat(app.plotdata.(src{ss}).norm(szmask),numel(apply_norm),1);
        normscaler(~apply_norm,:) = 1;
        
        baseline   = num2cell(baseline,2)';
        normscaler = num2cell(normscaler,2)';
        if startsWith(src{ss},'EEG')
          datcell = cellfun(@(x,b,n)     (x(szmask) - b) ./ n, dat, baseline, normscaler, 'UniformOutput', false);
        else
          datcell = cellfun(@(x,b,n,k) k*(x(szmask) - b) ./ n, dat, baseline, normscaler, num2cell(plot_scale), 'UniformOutput', false);
        end
        
        m  = nan(size(datcell));
        se = nan(size(datcell));
        outsd = app.ui.num.avgout.Value;
        for ii = 1:numel(datcell)

          % Discard outliers
          dat_  = datcell{ii};
          zdat_ = normalize(dat_);
          dat_(abs(zdat_) > outsd) = nan;

          sd = std(dat_,'omitnan');
          n  = sum(~isnan(dat_));
          
          m(ii)  = mean(dat_,'omitnan');
          se(ii) = sd ./ sqrt(n);

        end
        % % m   = cellfun(@(x) mean(x,'omitnan'), datcell);
        % % sd  = cellfun(@(x) std (x,'omitnan'), datcell);
        % % n   = cellfun(@(x) sum(~isnan(x)),    datcell);
        % % se  = sd ./ sqrt(n);

        % Update bars
        bh.XData = bh.XData - mean(bh.XData) + xx;
        bh.YData = m;
        bh.Visible = 1;
        
        % Update errorbars
        app.ui.barse.(lower(src{ss})).XData = bh.XData;
        app.ui.barse.(lower(src{ss})).YData = m;
        app.ui.barse.(lower(src{ss})).YNegativeDelta = se;
        app.ui.barse.(lower(src{ss})).YPositiveDelta = se;
        app.ui.barse.(lower(src{ss})).Visible = 1;
        
        if src{ss}(1) == 's'
          xstr{xx} = [src{ss}(2:end),'_i'];
        else
          xstr{xx} = src{ss};        
        end
        xx = xx + 1;
      end
      set(app.ui.ax.axbar, 'XTick', 1:(xx-1), 'XTickLabel', xstr, 'XLim', [0.3 xx-0.3]);
      
    end
    
    function plotSummary1(app)
      
      ch = app.ui.lst.axidv.String{app.ui.lst.axidv.Value};
      if strcmp(ch,'EEG1')
        ch = 'EEG';
      elseif startsWith(ch,'isb_')
        ch = ['s',ch(5:end)];
      end
      
      % Seizure and plot selections
      szmask     = cat(1,app.ui.tbl.szlist.Data{:,2});
      dat        = app.plotdata.(ch).summary;
      apply_base = app.plotdata.(ch).apply_base';
      apply_norm = app.plotdata.(ch).apply_norm';
      plot_scale = app.plotdata.(ch).plot_scale;
      baseline   = app.plotdata.(ch).base(szmask) .* apply_base;
      normscaler = repmat(app.plotdata.(ch).norm(szmask),numel(apply_norm),1);
      normscaler(~apply_norm,:) = 1;

      baseline   = num2cell(baseline,2);
      normscaler = num2cell(normscaler,2);
      
      % Plot swarm chart
      outsd = app.ui.num.avgout.Value;
      xstr  = cell(1,numel(dat));
      for ss = 1:numel(dat)
        dat_ = dat{ss}(szmask);
        if startsWith(ch,'EEG')
          dat_ = (dat_ - baseline{ss}) ./ normscaler{ss};
        else
          dat_ = (dat_ - baseline{ss}) ./ normscaler{ss};
          dat_ = plot_scale(ss).*dat_;
        end
        app.ui.plt.swarm{ss}.XData = ones(size(dat_)) * ss;
        app.ui.plt.swarm{ss}.YData = dat_;
        app.ui.plt.swarm{ss}.CData = app.szlist.cmap(szmask,:);
        xstr{ss} = app.ui.tbl.summary.Data{ss,1};        

        % outlier
        zdat_ = normalize(dat_);
        sz    = 25*ones(size(zdat_));
        sz(abs(zdat_) > outsd) = 10;
        app.ui.plt.swarm{ss}.SizeData = sz;
      end
      
      set(app.ui.ax.axswarm, 'XTick', 1:numel(dat), 'XTickLabel', xstr, 'XLim', [0.3 numel(dat)+0.7]);
      
    end    
    
    function setBaseNorm(app)
      baseidx = find([app.ui.tbl.summary.Data{:,5}]);
      normidx = find([app.ui.tbl.summary.Data{:,6}]);
      
      src = fieldnames(app.plotdata);
      for ss = 1:numel(src)
      
        if startsWith(src{ss},'EEG')
          if isempty(baseidx)
            base = zeros(1,size(app.ui.tbl.szlist.Data,1));
          else
            base = app.plotdata.(src{ss}).summary{baseidx};
          end
          if isempty(normidx)
            norm = ones(1,size(app.ui.tbl.szlist.Data,1));
          else
            norm = app.plotdata.(src{ss}).summary{normidx};
            if app.plotdata.(src{ss}).apply_base(normidx)
              norm = (norm - base)/100;
            end
          end
          
        else
          if isempty(baseidx)
            base = zeros(1,size(app.ui.tbl.szlist.Data,1));
          else
            base = app.plotdata.(src{ss}).summary{baseidx};
          end
          if isempty(normidx)
            norm = ones(1,size(app.ui.tbl.szlist.Data,1));
          else
            norm = app.plotdata.(src{ss}).summary{normidx};
            if app.plotdata.(src{ss}).apply_base(normidx)
              norm = norm - base;
            end
          end
        end
        
        app.plotdata.(src{ss}).base = base;
        app.plotdata.(src{ss}).norm = norm;
      end
    end
    
    function dat = getBaseNormData(app, ch, dat_)
      if ~exist('dat_','var')
        dat = app.plotdata.(ch).data;
      else
        dat = dat_;
      end
      if isfield(app.plotdata.(ch),'base')
        dat = dat - app.plotdata.(ch).base;      
      end
      if isfield(app.plotdata.(ch),'norm')
        dat = dat ./ app.plotdata.(ch).norm;      
      end
    end
    
    function [bdat,btt] = getXBins(app, dat, tt)
      binsz = app.ui.num.xbinsize.Value;
      if binsz <= 0  % no binning
        bdat = dat;
        btt  = tt(:);
        return
      end

      bin0  = app.ui.num.xbinalign.Value;
      xlim1 = app.ui.num.xlim1.Value;
      xlim2 = app.ui.num.xlim2.Value;      
      bins1 = bin0:-binsz:xlim1;
      bins2 = bin0:binsz:xlim2;
      bins  = [fliplr(bins1(2:end)) bins2];
      btt   = bins(1:end-1)' + binsz/2;
      bdat  = nan(numel(bins)-1,size(dat,2));
      for ii = 1:numel(bins)-1
        tmask = tt >= bins(ii) & tt < bins(ii+1);
        bdat(ii,:) = mean(dat(tmask,:),1);
      end
    end
    
        
    function alignSzEEGData(app, align, scale, tbase)
      for ii = 1:height(app.szlist)
        if isnumeric(scale)
          xscale = scale;
        elseif any(~isfield(app.szlist.szdat{ii},scale)) || isnan(app.szlist.szdat{ii}.(scale{1})) || isnan(app.szlist.szdat{ii}.(scale{2}))
          xscale = nan;
        else
          xscale = app.szlist.szdat{ii}.(scale{2}) - app.szlist.szdat{ii}.(scale{1});
          xscale = max(1,xscale) / 100;  % set minmum of 1 sec
        end       
        
        if ~isfield(app.szlist.szdat{ii},align) || isnan(app.szlist.szdat{ii}.(align)) || isnan(xscale) || isempty(app.szlist.EEG{ii}.Data)
          eegdat  = nan(numel(tbase),size(app.szlist.EEG{ii}.Data,2));
        else
          tsalign = app.szlist.EEG{ii}.Time - app.szlist.szdat{ii}.(align);
          tsalign = tsalign / xscale;        
          eegdat  = app.szlist.EEG{ii}.Data;
          eegdat  = matlab.internal.math.interp1(tsalign,eegdat,'nearest','nearest',tbase);
        end
        if ~isempty(eegdat)
          eegdat  = num2cell(eegdat,1);
          app.szlist.EEG{ii}.AlignedData = cell2struct(eegdat,app.szlist.EEG{ii}.ChannelID,2);
        else
          app.szlist.EEG{ii}.AlignedData = struct();
        end
      end
    end

    function mpalignSzEEGData(app, orgSegTime, newSegTime, newTS)

      for ii = 1:height(app.szlist)
        if isempty(app.szlist.EEG{ii}.Time)
          app.szlist.EEG{ii}.AlignedData = struct();
          continue;
        end
        eegdat = app.szlist.EEG{ii}.Data;
        orgTS  = app.szlist.EEG{ii}.Time;

        eegdat = sunlab.eeg.multipoint_scale_align(eegdat, orgTS, orgSegTime(ii,:), newSegTime(ii,:), newTS);
        eegdat = num2cell(eegdat,1);
        app.szlist.EEG{ii}.AlignedData = cell2struct(eegdat, app.szlist.EEG{ii}.ChannelID, 2);
      end

    end
    
    function prepEEGData(app, eeg_channel, tbase)
      eegtable = nan(numel(tbase),height(app.szlist));
      for ii = 1:height(app.szlist)
        if isfield(app.szlist.EEG{ii}.AlignedData, eeg_channel)
          eegtable(:,ii) = app.szlist.EEG{ii}.AlignedData.(eeg_channel);
        end
      end
      if isfield(app.proc,'eeg')
        switch app.proc.eeg.mode
          case {'power','coastline'}
            eegtable = 10*log10(eegtable);
        end
      end
      app.plotdata.(eeg_channel) = struct('tsalign', tbase, 'data', eegtable, 'szid', app.szlist.SzID);
    end
   
    
    function plotAvgEEG1(app, eeg_channel, offset)
      if ~exist('offset','var'), offset = 0; end

      mergedeeg = app.plotdata.(eeg_channel);      
      szmask   = cat(1,app.ui.tbl.szlist.Data{:,2});
      eegdat   = app.getBaseNormData(eeg_channel);      
      eegdat   = eegdat(:,szmask);
      
      [eegdat,tt] = app.getXBins(eegdat, mergedeeg.tsalign);
      eegdat      = eegdat * app.ui.num.yeegscale.Value;

      % Remove outliers
      outsd   = app.ui.num.avgout.Value;
      zeegdat = normalize(eegdat,2);
      eegdat(abs(zeegdat)>outsd) = nan;      
      eegdat  = fillmissing(eegdat,'makima','MaxGap',30,'EndValues','none');

      m  = mean(eegdat,2,'omitnan') + offset;
      se = std(eegdat,[],2,'omitnan') ./ sqrt(sum(~isnan(eegdat),2));
      se = [m + se, m - se];

      % Update existing plot
      H = app.ui.plt.(lower(eeg_channel));
      H.mainLine.XData = tt;
      H.mainLine.YData = m;
      H.edge(1).XData  = tt;
      H.edge(2).XData  = tt;
      H.edge(1).YData  = se(:,1);
      H.edge(2).YData  = se(:,2);

      % skips nan for patches
      nanmask = isnan(m+se(:,1));
      H.patch.XData = [tt(~nanmask); flipud(tt(~nanmask))];
      H.patch.YData = [se(~nanmask,1); flipud(se(~nanmask,2))];
      
      btn = app.ui.btn.(lower(eeg_channel));
      if all(isnan(m))
        btn.Value = 0;
      end
      visible = btn.Value;
      set(H.all,'Visible',visible);
      app.ui.btn.(lower(eeg_channel)).UserData = H;
    end  
    
    
    function processSzTable(app, src, evt)
      if evt.Indices(2) == 2
        app.processSeizureSelectionUpdate(evt);
      else
        app.processPhotometryMappingUpdate(evt);
      end
    end

    function processSeizureSelectionUpdate(app, evt)
      szidx = evt.Indices(1);
      app.ui.tbl.szlist.UserData.line(szidx).Visible = evt.NewData;
      app.updateHeatMap();
      app.updateOutlierSD();
      % app.plotAvgLines();
      % app.plotSummary();
      % app.plotSummary1();
    end
    
    function processPhotometryMappingUpdate(app, evt)
      szidx = evt.Indices(1);
      % Check photometry source data actually exist
      if evt.NewData ~= ' '
        if ~ismember(['PHOTOM_',evt.NewData], app.szlist.Photom{szidx}.ChannelID)
          errordlg('Selected photometry signal does not exist.','Error', 'modal');
          app.ui.tbl.szlist.Data{evt.Indices(1),evt.Indices(2)} = ' ';
          return;
        end
      end
      % Update only the necessary photometry signal
      phsrc = app.ui.tbl.szlist.UserData.Properties.VariableNames{evt.Indices(2)};
      tbase = app.ui.plt.(['ph_',lower(phsrc)]).mainLine.XData;
      app.prepPhotometryData(phsrc, tbase(:));
      app.plotAvgPhotometry1(phsrc);
    end
    
    function processHotKey(app, src, event)
%       tag = [];
%       if isprop(app.ui.fig.CurrentObject,'Tag')
%         tag = app.ui.fig.CurrentObject.Tag;
%         tagobj = app.ui.fig.CurrentObject;
%       end
%       if isempty(tag) && ~isempty(app.ui.fig.CurrentObject) && ...
%          isprop(app.ui.fig.CurrentObject,'Parent') && ...
%          isprop(app.ui.fig.CurrentObject.Parent,'Tag')
%         tag = app.ui.fig.CurrentObject.Parent.Tag;
%         tagobj = app.ui.fig.CurrentObject.Parent;
%       end
%       if isempty(tag), return; end
%       valid_tag = true;
%       
%       szidx = str2double(strtok(tag,'-'));
%       if ~isnan(szidx) && szidx >= 1 && szidx <= height(app.szlist)
%         haskey = app.szlist.szplot(szidx).processHotKey(tagobj, event);
%       end
%       
    end
             
    function marker = getXAlignment(app)
      if     app.ui.btn.align_ot.Value
        marker = 'DivergentPoint__sec';
      elseif app.ui.btn.align_pt.Value
        marker = 'ParoxysmalStart__sec';
      elseif app.ui.btn.align_bt.Value
        marker = 'BehaviorStart__sec';
      elseif app.ui.btn.align_et.Value
        marker = 'EndTime__sec';
      elseif app.ui.btn.align_ft.Value
        marker = 'FT_START_MIN__sec';
      else % app.ui.btn.align_ep.Value
        marker = 'EpochStart__sec';
      end
    end

    function [scale, tbase] = getXScale(app)
      if     app.ui.btn.scale_op.Value
        scale = {'DivergentPoint__sec','ParoxysmalStart__sec'};
        tbase = -200:1100;
      elseif app.ui.btn.scale_pe.Value
        scale = {'ParoxysmalStart__sec','EndTime__sec'};
        tbase = -50:600;
      elseif app.ui.btn.scale_oe.Value
        scale = {'DivergentPoint__sec','EndTime__sec'};
        tbase = -50:500;
      elseif app.ui.btn.scale_be.Value
        scale = {'BehaviorStart__sec','EndTime__sec'};
        tbase = -50:600;
      elseif app.ui.btn.scale_ft.Value
        scale = {'FT_START_MIN__sec','FT_END_MAX__sec'};
        tbase = -100:900;
      else % app.ui.btn.align_tt.Value
        scale = 1;
        tbase = -30:0.1:115;
      end
    end
    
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
          case {'FoxTail'}
            src = app.ui.btn.align_ft;
          otherwise
%           case {'DivergentPoint__sec'}
            src = app.ui.btn.align_ot;
        end
      end
      
      offsrc = setdiff(app.ui.btns.align, src);
      for ss = 1:numel(offsrc)
        if offsrc(ss) == app.ui.btn.align_pt
          set(offsrc(ss), 'Value', 0, app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'g');
        elseif offsrc(ss) == app.ui.btn.align_bt
          set(offsrc(ss), 'Value', 0, app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'm');
        else
          set(offsrc(ss), 'Value', 0, app.OFFBUTTON_STYLE{:});
        end
      end
      if ~isempty(src)
        if src == app.ui.btn.align_pt
          set(src, 'Value', 1, app.ONBUTTON_STYLE{:}, 'ForegroundColor', 'g');
        elseif src == app.ui.btn.align_bt
          set(src, 'Value', 1, app.ONBUTTON_STYLE{:}, 'ForegroundColor', 'm');
        else
          set(src, 'Value', 1, app.ONBUTTON_STYLE{:});
        end
        set(app.ui.btn.multiP, 'Value', 0, app.OFFBUTTON_STYLE{:});
        app.ui.tbl.multiP.Enable = 'off';
      
        app.plotPhotometry();
      end
    end

    function scaleBySegment(app, src, evt, segment)
      if exist('segment','var')
        if strcmp(segment{1}, 'ParoxysmalStart__sec')
          src = app.ui.btn.scale_pe;
        elseif strcmp(segment{2}, 'ParoxysmalStart__sec')
          src = app.ui.btn.scale_op;
        elseif strcmp(segment{1}, 'BehaviorStart__sec')
          src = app.ui.btn.scale_be;
        elseif strcmp(segment{2}, 'EndTime__sec')
          src = app.ui.btn.scale_oe;
        elseif strcmp(segment{2}, 'FoxTail')
          src = app.ui.btn.scale_ft;
        else
          src = app.ui.btn.scale_tt;
        end
      end

      offseg = setdiff(app.ui.btns.scale, src);
      for ss = 1:numel(offseg)
        if offseg(ss) == app.ui.btn.scale_pe
          set(offseg(ss), 'Value', 0, app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'g');
        elseif offseg(ss) == app.ui.btn.scale_be
          set(offseg(ss), 'Value', 0, app.OFFBUTTON_STYLE{:}, 'BackgroundColor', 'm');
        else
          set(offseg(ss), 'Value', 0, app.OFFBUTTON_STYLE{:});
        end
      end

      if ~isempty(src)
        if src == app.ui.btn.scale_pe
          set(src, 'Value', 1, app.ONBUTTON_STYLE{:}, 'ForegroundColor', 'g');
        elseif src == app.ui.btn.scale_be
          set(src, 'Value', 1, app.ONBUTTON_STYLE{:}, 'ForegroundColor', 'm');
        else
          set(src, 'Value', 1, app.ONBUTTON_STYLE{:});
        end
        set(app.ui.btn.multiP, 'Value', 0, app.OFFBUTTON_STYLE{:});
        app.ui.tbl.multiP.Enable = 'off';
        
        app.plotPhotometry();
      end
    end
    
    function enableGridlines(app, src, ~)
      app.ui.ax.axavg.XGrid = src.Value;
      app.ui.ax.axavg.YGrid = src.Value;
      app.ui.ax.axidv.XGrid = src.Value;
      app.ui.ax.axidv.YGrid = src.Value;
      app.ui.ax.axbar.YGrid = src.Value;
      app.ui.ax.axswarm.YGrid = src.Value;
    end    
    
    function sz = loadSeizure1(app, szid, cfg)
      sz = struct();
      sz.SzID  = szid;
      sz.szdat = app.db.loadSeizure(szid, false, cfg.scorer);
      if isempty(sz.szdat)
        errordlg(sprintf('%s file cannot be found. See Spencer.',szid),'Load Seizure');
        sz = [];
        return;
      end
      if istable(sz.szdat)
        sz.szdat = table2struct(sz.szdat);
      end
      
      % tidy up
      sz.Epoch  = sz.szdat.Epoch;
      sz.RS     = sz.szdat.RacineScore;
      sz.dbrow  = app.db.grandsztable(szid,:);

      % remove common signal & load seizure data
      if cfg.eeg.commonsignalremoval && cfg.eeg.load
        sz.szdat = sunlab.seizurego.SzPlotter.process_CommonModeRemoval(sz.szdat);
      end
      sz.EEG  = {app.loadSeizureEEGDat(sz.szdat, cfg.eeg)};

      % load photometry data
      PHSRC = {'PHOTOM_GCa','PHOTOM_RCa','PHOTOM_GCa2','PHOTOM_RCa2'};
      PHMAP = {'GCa','RCa','GCa2','RCa2'};
      sz.Photom = {app.loadSeizurePhotometryDat(sz.szdat, cfg.photometry)};                      
      if cfg.photometry.load
        % Recordings with no photometry
        hasphsrc = isfield(sz.szdat,PHSRC);
        if ~any(hasphsrc)
          warning('%s has no photometry sources\n', sz.szdat.SeizureID);
          sz.dbrow{:,PHMAP} = "";
        elseif any(~hasphsrc) && any(sz.dbrow{:,PHMAP(~hasphsrc)} ~= "")
  %         warning('%s has extra photometry source mapping\n', sz.szdat.SeizureID);
          sz.dbrow{:,PHMAP(~hasphsrc)} = "";
        end
      else
        sz.dbrow{:,PHMAP} = "";
      end

      % Foxtail
      fnames  = fieldnames(sz.szdat);
      fvals   = struct2cell(sz.szdat);
      ftstart = cell2mat(fvals(startsWith(fnames,'FT_START_')));
      ftend   = cell2mat(fvals(startsWith(fnames,'FT_END_')));
      ftstart(ftstart == 0) = [];
      ftend  (ftend   == 0) = [];
      ftstart = min(ftstart);
      ftend   = max(ftend);
      if isempty(ftstart), ftstart = nan; end
      if isempty(ftend),   ftend   = nan; end
      sz.szdat.FT_START_MIN__sec = ftstart;
      sz.szdat.FT_END_MAX__sec   = ftend;

      % Clear szdat data to save memory
      FF = fieldnames(sz.szdat);
      FF = FF((startsWith(FF,'EEG') & ~contains(FF,'_')) | ismember(FF,PHSRC) | startsWith(FF,'PHOTOM_I'));
      sz.szdat = rmfield(sz.szdat, FF);
      sz.szdat = {sz.szdat};
    end
    
    function eegdat = loadSeizureEEGDat(app, szdat, cfg)

      if ~cfg.load
        eegdat = struct('Time', [], 'Data', []);
        eegdat.ChannelID = {};
        return;
      end

      eegfilt = @(x,f,fs) bandpass(x,f,fs);
      eegavg = @(x,f) smoothdata(x,'gaussian',round(cfg.smooth_gau_sd__sec*f));
      eegch  = app.EEG_FIELDS(1:szdat.nChan);
      eegdat = cell(1,numel(eegch));
      tt     = szdat.EEG_timestamp;
      for ii = 1:numel(eegch)
        switch cfg.mode
          case {'power'}
            eegdat{ii} = szdat.(eegch{ii}).EEG_filt';
            eegdat{ii} = eegfilt(eegdat{ii}, cfg.bandpass__hz, szdat.EEGfs__hz);
            eegdat{ii} = hilbert(eegdat{ii});
            eegdat{ii} = abs(eegdat{ii}) .^ 2;
            eegdat{ii} = eegavg(eegdat{ii}, szdat.EEGfs__hz);

          case {'coastline'}
            eegdat{ii} = szdat.(eegch{ii}).EEG_filt';         
            eegdat{ii} = eegfilt(eegdat{ii}, cfg.bandpass__hz, szdat.EEGfs__hz);
            eegdat{ii} = abs(diff(eegdat{ii}));
            eegdat{ii} = eegavg(eegdat{ii}, szdat.EEGfs__hz);
            eegdat{ii}(eegdat{ii} < eps('single')/8) = nan;
            tt = szdat.EEG_timestamp(2:end);
            
          case {'dc'}
            try
              [eegdat{ii}, dc_fs] = app.getEEGDC(szdat.(eegch{ii}).EEG_raw',szdat.EEGfs__hz);
              eegdat{ii} = eegdat{ii}';
              ts = (0:numel(eegdat{ii})-1) / dc_fs;
              tt = ts + szdat.EEG_timestamp(1);              
            catch
              eegdat{ii} = nan*szdat.(eegch{ii}).EEG_raw';
            end

          otherwise
            eegdat{ii} = nan*szdat.(eegch{ii}).EEG_filt';
        end
      end
      eegdat = cat(2,eegdat{:});
      
      % subtract baseline
      if szdat.EpochStart__sec > 0
        tmask = tt >= szdat.EpochStart__sec        + cfg.base_win__sec(1) & tt < szdat.EpochStart__sec        + cfg.base_win__sec(2);
      else
        tmask = tt >= szdat.DivergentPoint__sec    + cfg.base_win__sec(1) & tt < szdat.DivergentPoint__sec    + cfg.base_win__sec(2);
      end
      eegdat0 = eegdat(tmask,:);
      
      if cfg.basline_mode == "robust"  % 50% lower quantile
        eegdat0 = mink(eegdat0,round(sum(tmask)/2),1);
      end
      if cfg.basline_mode == "standard" || cfg.basline_mode == "robust"
        eegdat0 = mean(eegdat0,1,'omitnan');
        eegdat  = eegdat ./ eegdat0;
      end
            
      eegdat = struct('Time', tt(:), 'Data', eegdat);
      eegdat.ChannelID = eegch;
    end
    
    function phdat = loadSeizurePhotometryDat(app, szdat, cfg)

      if ~cfg.load
        phdat = struct();
        phdat.Time = [];
        phdat.Data = [];
        phdat.ChannelID = {};
        return;
      end
      
%       phfilt  = @(x,f) lowpass(x,0.5,f,'ImpulseResponse','iir');
      phfilt  = @(x,f) smoothdata(x,'gaussian',round(cfg.smooth_gau_sd__sec*f));
      FF = fieldnames(szdat);
      phch = app.PHOTOM_FIELDS(ismember(app.PHOTOM_FIELDS, FF));
      if isempty(phch)
        phdat = struct();
        phdat.Time = [];
        phdat.Data = [];
        phdat.ChannelID = {};
        return;
      end
      phdat = cellfun(@(x) phfilt(szdat.(x).PHOTOM_dF', szdat.PHOTOMfs__hz), phch, 'UniformOutput', false);      
      phdat = cat(2,phdat{:});
      
      % subtruct baseline
      tt = szdat.PHOTOM_timestamp;
      if szdat.EpochStart__sec > 0
        tmask = tt >= szdat.EpochStart__sec        + cfg.base_win__sec(1) & tt < szdat.EpochStart__sec        + cfg.base_win__sec(2);
      else
        tmask = tt >= szdat.DivergentPoint__sec    + cfg.base_win__sec(1) & tt < szdat.DivergentPoint__sec    + cfg.base_win__sec(2);
      end
      phdat0 = phdat(tmask,:);
      if cfg.basline_mode == "robust"   %(50% lower quantile)
        phdat0 = mink(phdat0,round(sum(tmask)/2),1);
      end      
      if cfg.basline_mode == "standard" || cfg.basline_mode == "robust"
        phdat0 = mean(phdat0,1);      
        phdat  = phdat - phdat0;
      end
      
      phdat = struct('Time', szdat.PHOTOM_timestamp(:), 'Data', phdat);
      phdat.ChannelID = phch;
    end
    
    function toggleAVG(app, src, evt)
      visible = src.Value;
      if isfield(src.UserData,'all')
        set(src.UserData.all, 'Visible', visible);
        uistack(src.UserData.all, 'top');
      end
      app.plotSummary();
    end
    
   
    function setDefaultCMAP(app)
      clines   = lines(7);
      tab20map = tab20(20);
      app.cmap.EEG     = tab20map(1,:);
      app.cmap.EEG2    = tab20map(2,:);
      app.cmap.EEG3    = tab20map(3,:);
      app.cmap.EEG4    = tab20map(4,:);
      app.cmap.EEG5    = tab20map(5,:);
      app.cmap.EEG6    = tab20map(6,:);
      app.cmap.EEG7    = tab20map(7,:);
      app.cmap.EEG8    = tab20map(8,:);
      app.cmap.EEG9    = tab20map(9,:);
      app.cmap.EEG10   = tab20map(10,:);
      app.cmap.EEG11   = tab20map(11,:);
      app.cmap.EEG12   = tab20map(12,:);
      app.cmap.iPV     = clines(1,:) .^ 0.5;
      app.cmap.cPV     = clines(5,:) .^ 0.5;
      app.cmap.iCMK    = clines(2,:) .^ 0.5;
      app.cmap.cCMK    = clines(3,:) .^ 0.5;
      app.cmap.siPV    = clines(1,:) .^ 4;
      app.cmap.scPV    = clines(5,:) .^ 4;
      app.cmap.siCMK   = clines(2,:) .^ 4;
      app.cmap.scCMK   = clines(3,:) .^ 4;
      app.cmap.iiR     = clines(4,:) .^ 0.5;
      app.cmap.ccR     = clines(7,:) .^ 0.5;
      app.cmap.ALL     = [app.cmap.iCMK; app.cmap.iPV; app.cmap.cCMK; app.cmap.cPV; ...
        app.cmap.EEG; app.cmap.EEG2; app.cmap.EEG3; app.cmap.EEG4; app.cmap.EEG5; app.cmap.EEG6;
        app.cmap.EEG7; app.cmap.EEG8; app.cmap.EEG9; app.cmap.EEG10; app.cmap.EEG11; app.cmap.EEG12];
      
      nSz = height(app.szlist);
      winmap = winter(round(1.3*nSz));
      t9 = turbo(9);
      app.cmap.szlist = lines(nSz);
      app.cmap.chrono = winmap(end-nSz+1:end,:);
      app.cmap.racine = [0.8 0.8 0.8; 0.5 0.5 0.5; t9(2:8,:)];
    end

    function storeSelectedSz(app, src, evt)
      if isempty(evt.Indices), return; end   % this happens when reseting phsrc mapping
      app.selected_sz = evt.Indices(:,1);
    end
    
    function openSzViewer(app)
      if isempty(app.selected_sz)
        msgbox('Please select to seizure to review.');
        return;
      end
      szview = sunlab.app.SzViewer6(app.db, app.szlist.SzID(app.selected_sz(1)));
      if ~szview.is_valid
        errordlg(['Failed to open Seizure viewer: ',char(szview.error)], 'Error');
      end
      addlistener(szview, 'SeizureUpdate', @(s,e) app.updateSeizure(s,e,app.selected_sz(1)));      
    end
    
    function updateIndividualPlots(app, src, event)
      app.plotIndividualLines();
      app.plotSummary1();
    end
    
    function updateSeizure(app, src, event, szidx)

      % Update seizure data
      app.szlist.szdat{szidx}  = src.szdat;
      app.szlist.EEG{szidx}    = {app.loadSeizureEEGDat(src.szdat)};
      app.szlist.Photom{szidx} = {app.loadSeizurePhotometryDat(src.szdat)};

      app.plotPhotometry();
      
    end
    
    function setSzColors(app)
      code = app.ui.lst.szcolor.Value;
      switch code
        case 2    % Racine Score
          rs = max(app.szlist.RS,-1);
          rs = min(rs,7);
          app.szlist.cmap = app.cmap.racine(rs+2,:);
          
        case 3    % Chronological
          szid = extractAfter(app.szlist.SzID,'_D');
          [szid,szidx] = sort(szid); 
          app.szlist.cmap = app.cmap.chrono(szidx,:);
          
        otherwise
          app.szlist.cmap = app.cmap.szlist;
      end
    end
   
    function cstr = getSzColorHTML(app, cmap)
      cint = round(255*cmap);
      cstr = cell(size(cmap,1),1);
      for ii = 1:size(cmap,1)
        cstr{ii} = sprintf('<html><body bgcolor=%02x%02x%02x><pre color=FFFFFF> #%d  </pre></body></html>', ...
          cint(ii,1), cint(ii,2), cint(ii,3),ii);
      end
   end
    
    function updateSzColors(app)
      app.setSzColors();
      cstr = app.getSzColorHTML(app.szlist.cmap);
      app.ui.tbl.szlist.Data(:,1) = cstr;
      colororder(app.ui.ax.axidv, app.szlist.cmap);
    end
    
    function selectSummaryTable(app, src, evt)
      app.selected_summary = evt.Indices;
    end
    
    function updateSummary(app, src, evt)
      
      % Checkbox: turn off all others
      idx = evt.Indices;
      rows = 1:size(app.ui.tbl.summary.Data,1);
      rows(idx(1)) = [];
      if idx(2) >= 5
        app.ui.tbl.summary.Data(rows,idx(2)) = {false};
      end
      
      % Recalculate data
      app.prepDataSummary();

      % Update plots
      app.plotAvgLines();
      app.plotIndividualLines();
      app.plotSummary();
      app.plotSummary1();      
      
    end

    function updateOutlierSD(app, src, evt)
      app.plotAvgLines();
      app.plotIndividualLines();
      app.plotSummary();
      app.plotSummary1();      
    end

    function deleteSummaryRow(app, src, evt)
      if isempty(app.selected_summary), return; end
      row  = app.selected_summary(1,1);
      resp = questdlg(sprintf('Delete summary calculation "%s"?', app.ui.tbl.summary.Data{row,1}), ...
        'Summary Table', 'Yes', 'Cancel', 'Cancel');
      if ~strcmp(resp,'Yes'), return; end
      
      % Delete row
      app.ui.tbl.summary.Data(row,:) = [];
      
      % Recalculate data
      app.prepDataSummary();
      
      % Update plots
      app.plotSummary();
      app.plotSummary1();      
    end
    
    function addSummaryRow(app, src, evt)
      
      % Add row
      app.ui.tbl.summary.Data(end+1,:) = {'new','mean',0,0,false,false};
      
      % Recalculate data
      app.prepDataSummary();
      
      % Update plots
      app.plotSummary();
      app.plotSummary1();      
      
    end
    
    function export2excel(app, src, evt)
      
      % File selector
      [filename, pathname] = uiputfile({'*.xls; *.xlsx'}, 'Export to Excel');
      if filename(1) == 0, return; end
      exfile = fullfile(pathname, filename);      
      
      % Core info
      szinfo = app.szlist(:,{'SzID','Epoch','RS'});
      
      % Additional seizure info
      szdat = app.szlist.szdat;
      szinfo.EpochStart__sec         = cellfun(@(x) x.EpochStart__sec,         szdat);
      szinfo.DivergentPoint__sec     = cellfun(@(x) x.DivergentPoint__sec,     szdat);
      szinfo.ParoxysmalStart__sec    = cellfun(@(x) x.ParoxysmalStart__sec,    szdat);
      szinfo.BehaviorStart__sec      = cellfun(@(x) x.BehaviorStart__sec,      szdat);
      szinfo.EndTime__sec            = cellfun(@(x) x.EndTime__sec,            szdat);
      szinfo.SzOnsetType             = cellfun(@(x) x.SzOnsetType,             szdat);
      szinfo.SzEndType               = cellfun(@(x) x.SzEndType,               szdat);
      szinfo.SzNotes                 = cellfun(@(x) x.SzNotes,                 szdat);

      try
        szinfo.PulseFreq__hz         = cellfun(@(x) x.PulseFreq__hz,           szdat);
        szinfo.PulseWidth__ms        = cellfun(@(x) x.PulseWidth__ms,          szdat);
        szinfo.StimDuration__sec     = cellfun(@(x) x.StimDuration__sec,       szdat);
      end

      src = fieldnames(app.plotdata);
      
      % Binned data
      bindat = struct();
      if app.ui.num.xbinsize.Value > 0
        for ss = 1:numel(src)
          phdat  = app.getBaseNormData(src{ss});   
          if all(isnan(phdat(:))), continue; end
          [phdat,tt] = app.getXBins(phdat, app.plotdata.(src{ss}).tsalign);
          bindat.(src{ss}) = table(tt,'VariableNames',{'X'});
          for ii = 1:size(phdat,2)
            bindat.(src{ss}).(app.plotdata.(src{ss}).szid(ii)) = phdat(:,ii);
          end
        end
      end
      
      % Photometry binned data and summary
      phsrc  = src(~startsWith(src,'EEG'));      
      sumph  = szinfo(:,'SzID');
      sumphN = szinfo(:,'SzID');
      for ss = 1:numel(phsrc)

        % Summary data
        dat = app.plotdata.(phsrc{ss}).summary;
        for ii = 1:numel(dat)
          sumph.([phsrc{ss},num2str(ii)]) = dat{ii}';
          normdat = app.getBaseNormData(phsrc{ss},dat{ii});
          sumphN.([phsrc{ss},num2str(ii)]) = normdat';
        end

      end      

      % Summary config
      sumtable = cell2table(app.ui.tbl.summary.Data, 'VariableNames', app.ui.tbl.summary.ColumnName);
      sumtable.ID = (1:height(sumtable))';      

      % Load-data config
      loadcfg1 = app.ui.tbl.phconfig.Data;
      loadcfg1(:,3) = {"photometry"};
      loadcfg2 = app.ui.tbl.eegconfig.Data;
      loadcfg2(:,3) = {"eeg"};
      loadcfg  = [{'Version',app.VERSION,'App'}; loadcfg1; loadcfg2];
      loadcfg  = cell2table(loadcfg(:,[3 1 2]), 'VariableNames', {'Data Stream','Config','Value'});
      
      % Write to file
      writetable(szinfo,   exfile,'Sheet','SeizureInfo');
      for ss = 1:numel(src)
        if isfield(bindat,src{ss})
          writetable(bindat.(src{ss}), exfile,'Sheet',sprintf('Binned %s',src{ss}));
        end
      end
      writetable(sumph,    exfile,'Sheet','Ph.Summary');
      writetable(sumphN,   exfile,'Sheet','Normalized Ph.Summary');
      writetable(sumtable, exfile,'Sheet','SummaryRoutines');
      writetable(loadcfg,  exfile,'Sheet','Pre-processing Settings');
      
      msgbox(sprintf('Summary data saved to "%s".', exfile), 'Export to Excel', 'modal');
    end
    
    function relabelHeatmapSz(app, src, evt)
%       if isempty(app.ui.plt.heatmap.UserData) || numel(app.ui.plt.heatmap.UserData) < 3, return; end
%       tlabel = app.ui.plt.heatmap.UserData{3};
%       yl = app.ui.ax.axheat.YLim;
%       yl = min(max(yl,0.5),numel(tlabel)+0.5);
%       ylim(app.ui.ax.axheat,yl);
%       set(app.ui.ax.axheat, 'YTickMode', 'auto');
%       yt = app.ui.ax.axheat.YTick;
%       ymask  = yt >= 1 & yt <= numel(tlabel);
%       yt(ymask) = tlabel(yt(ymask));
%       set(app.ui.ax.axheat, 'YTickLabel', yt, 'YTickMode', 'auto');
    end
       
    % % function resetProcConfig(app, ~, ~)
    % %   if isempty(app.proc), return; end
    % % 
    % %   app.ui.num.phsmooth.Value = app.proc.photometry.smooth_gau_sd__sec;
    % %   app.ui.num.phbstart.Value = app.proc.photometry.base_win__sec(1);
    % %   app.ui.num.phbend  .Value = app.proc.photometry.base_win__sec(2);
    % %   app.ui.lst.phbase  .Value = find(string(app.ui.lst.phbase.String) == app.proc.photometry.basline_mode);
    % % 
    % %   app.ui.lst.eegmode  .Value = find(string(app.ui.lst.eegbase.String) == app.proc.eeg.mode);
    % %   app.ui.num.eegsmooth.Value = app.proc.eeg.smooth_gau_sd__sec;
    % %   app.ui.num.eegbstart.Value = app.proc.eeg.base_win__sec(1);
    % %   app.ui.num.eegbend  .Value = app.proc.eeg.base_win__sec(2);
    % %   app.ui.lst.eegbase  .Value = find(string(app.ui.lst.eegbase.String) == app.proc.eeg.basline_mode);
    % % 
    % %   pause(0.01); % need this to work for spinners
    % %   % app.ui.btn.loaddata.Enable = 'off';     
    % % end
    
    function newProcConfig(app, ~, ~)
      app.ui.btn.loaddata.Enable = 'on';
    end

    function setupMultiPoint(app,~,~)

      wb = waitbar(1/3, 'Loading MultiPoint Config ...', 'WindowStyle', 'modal');
      
      % Build sztable
      szdat   = app.szlist.szdat;
      sztable = cell(numel(szdat),1);
      eeg_ts  = cell(numel(szdat),1);
      % ifields = {};
      for ii = 1:numel(szdat)
        sztable{ii} = struct2table(szdat{ii},'AsArray',true);
        sztable{ii} = [sztable{ii}(:,'SeizureID'), sztable{ii}(:,vartype('numeric'))];
        eeg_ts{ii}  = num2cell(sztable{ii}.EEG_timestamp,2);
        varwidth    = varfun(@(x) width(x)==1, sztable{ii}, 'Output', 'uniform');
        sztable{ii} = sztable{ii}(:,varwidth);
        sztable{ii} = stack(sztable{ii}, 2:width(sztable{ii}), 'NewDataVariableName','Value','IndexVariableName','Field');
        % sztable{ii}.EEG_timestamp = num2cell(sztable{ii}.EEG_timestamp,2);
        % sztable{ii} = [sztable{ii}(:,varwidth), sztable{ii}(:,'EEG_timestamp')];
        % if ii == 1
        %   ifields = sztable{ii}.Properties.VariableNames;
        % else
        %   ifields = intersect(sztable{ii}.Properties.VariableNames,ifields);
        % end
      end
      % sztable = cellfun(@(x) x(:,ifields), sztable, 'UniformOutput', false);
      sztable = cat(1, sztable{:});
      sztable = unstack(sztable,'Value','Field');
      sztable.EEG_timestamp(:) = cat(1,eeg_ts{:});

      % Calls event coodinator to align events
      app.ui.btn.multiP.Value = 0;
      mpapp = sunlab.app.EventCoordinator(sztable, app.ui.btn.multiP.UserData);
      addlistener(mpapp, 'ApplyMultiPoint', @applyMultipoint);
      waitfor(mpapp.UIFigure);
      close(wb)

      function applyMultipoint(~,eventData)
        waitbar(1,wb);
        app.alignMarkers([]);     % clear all
        app.scaleBySegment([]);   % clear all
        app.ui.btn.multiP.UserData = eventData.data;
        set(app.ui.btn.multiP, 'Value', 1, app.ONBUTTON_STYLE{:});
        app.ui.tbl.multiP.Data        = table2cell(eventData.data.cfgtable);
        app.ui.tbl.multiP.ColumnName  = eventData.data.cfgtable.Properties.VariableNames;
        app.ui.tbl.multiP.ColumnWidth = {60 150 60};
        app.ui.tbl.multiP.Enable      = 'on';
        app.plotPhotometry();
      end

    end

    
  end
  
  methods (Static)

    function [eeg_dc, dcfs] = getEEGDC(eegraw, fs)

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
      
      ndec   = round(fs/100);
      eeg_dc = decimate(double(rawdc_lp-rawdc_drift),ndec);
      dcfs   = fs / ndec;      
    end
    
    function formatJSpinner(js, val, minval, maxval, step, dispformat, callback)
      js.Model  = javax.swing.SpinnerNumberModel(val, minval, maxval, step);
      js.Editor = javaObject('javax.swing.JSpinner$NumberEditor', js.JavaComponent, dispformat);
      js.StateChangedCallback = callback;
    end
    
  end

  
end