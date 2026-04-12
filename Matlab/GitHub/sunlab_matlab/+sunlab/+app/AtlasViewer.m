classdef AtlasViewer < handle
  
  properties (Constant)
    VERSION = 'v1.1.2, 2023.8.12';

    LABEL_STYLE = {'FontSize', 9, 'FontWeight', 'bold', 'HorizontalAlignment', 'center'};
  end
  
  properties
    Database
    atlas
    styles
    ui
    
    Sandbox
    listener_implantlist
    listener_injectionlist
  end
  
  methods
    
    function app = AtlasViewer(db, mouse)
      if ~exist('db','var')
        db = sunlab.szdb.SunLabMouseExcelDb();
      end
      app.Database = db;
      app.styles   = sunlab.atlas.get_implant_styles();

      warning off
      app.initUI();
      if exist('mouse','var')
        app.selectMode(app.ui.btn.mmouse, []);
        app.loadMouse(mouse);
      end
      warning on
    end
    
    function updateImplantList(app, reload_mouse)
      selection = app.ui.lst.implant.String{app.ui.lst.implant.Value};
      implantlist = [" ";sort(app.Database.implantdb.ImplantID)];
      app.ui.lst.implant.String = implantlist;
      app.setImplant(selection);
      % FIXME: Reload mouse
%       if exist('reload_mouse','var') && reload_mouse
%         app.loadMouse();
%       end
    end
    
    function updateInjectionsList(app, reload_mouse)
      selection = app.ui.lst.injection.String{app.ui.lst.injection.Value};
      injlist = [" ";sort(app.Database.injectiondb.InjComboID)];
      app.ui.lst.injection.String = injlist;
      app.setInjections(selection);
      % FIXME: Reload mouse
%       if exist('reload_mouse','var') && reload_mouse
%         app.loadMouse();
%       end
    end
    
  end
  
  methods (Access=private)
    
    function initUI(app)
      aui = struct();
      aui.fig = figure('Name', ['AtlasViewer ',app.VERSION], ...
        'NumberTitle','off','MenuBar','none','Toolbar','none');
%         'WindowKeyPressFcn', @app.processHotKey, 'CloseRequestFcn', @app.closeFig);

      pos = aui.fig.Position;
      pos(1) = pos(1) - pos(3)/2;
      pos(2) = pos(2) - pos(4);
      pos(3) = 2.4*pos(3);
      pos(4) = 2*pos(4);
      aui.fig.Position = pos;
      
      aui.pan.main      = uix.HBox('Parent', aui.fig, 'Padding', 20, 'Spacing', 10);
      aui.pan.mainleft  = uix.VBox('Parent', aui.pan.main, 'Spacing', 12);
      aui.pan.mainright = uix.VBox('Parent', aui.pan.main, 'Spacing', 10);
      aui.pan.main.Widths = [320, -1];      
      app.ui = aui;
      
      app.initImplantPane();
      app.initAtlasPlot();
    end
    
    function initImplantPane(app)
      aui = app.ui;
      
      % Left pane layout
      aui.pan.section   = uix.HBox ('Parent', aui.pan.mainleft, 'Spacing', 5);
      aui.pan.mainleft2 = uix.Panel('Parent', aui.pan.mainleft, 'Title', 'Implant Configuration');
      aui.lbl.source    = uicontrol('Parent', aui.pan.mainleft, 'style', 'text', 'FontSize', 7, 'String', ...
       'Atlas Source:Paxinos, George, and Keith B.J. Franklin.The mouse brain in stereotaxic coordinates: hard cover edition.Access Online via Elsevier, 2001. (http://labs.gaidi.ca/mouse-brain-atlas/)');
      aui.pan.mainleft.Heights = [22 -1 35]; 
     
      % Section drop-dows
      aui.lbl.coronal   = uicontrol('Parent', aui.pan.section, 'style', 'edit', 'String', 'Coronal', 'FontWeight', 'bold', ...
        'BackgroundColor', 'k', 'ForegroundColor', 'w', 'Enable', 'inactive');
      aui.lst.coronal   = uicontrol('Parent', aui.pan.section, 'style', 'popupmenu', 'Callback', @(~,~) app.plotAtlas);
      aui.spc.section   = uix.Empty('Parent', aui.pan.section);
      aui.lbl.sagittal  = uicontrol('Parent', aui.pan.section, 'style', 'edit', 'String', 'Sagittal', 'FontWeight', 'bold', 'Enable', 'inactive', ...
        'BackgroundColor', 'k', 'ForegroundColor', 'w', 'Enable', 'inactive');
      aui.lst.sagittal  = uicontrol('Parent', aui.pan.section, 'style', 'popupmenu', 'Callback', @(~,~) app.plotAtlas);
      aui.pan.section.Widths = [70 -1 1 70 -1]; 
      
      % Implant review mode
      aui.pan.implant    = uix.VBox ('Parent', aui.pan.mainleft2, 'Padding', 15, 'Spacing', 10);      
      aui.pan.mode       = uix.HBox ('Parent', aui.pan.implant,   'Padding', 0,  'Spacing', 5);
      aui.btn.msandbox   = uicontrol('Parent', aui.pan.mode, 'style', 'togglebutton', 'String', {'<html><div align=center>Sandbox<br>Mode</div></html>'},      'Callback', @app.selectMode);
      aui.btn.mimplant   = uicontrol('Parent', aui.pan.mode, 'style', 'togglebutton', 'String', {'<html><div align=center>Implant<br>Presets</div></html>'},   'Callback', @app.selectMode);
      aui.btn.minjection = uicontrol('Parent', aui.pan.mode, 'style', 'togglebutton', 'String', {'<html><div align=center>Injection<br>Presets</div></html>'}, 'Callback', @app.selectMode);
      aui.btn.mmouse     = uicontrol('Parent', aui.pan.mode, 'style', 'togglebutton', 'String', {'<html><div align=center>Mouse<br>Selection</div></html>'},   'Callback', @app.selectMode);
      aui.btn.modeselect = [aui.btn.msandbox, aui.btn.mimplant, aui.btn.minjection, aui.btn.mmouse];
      
      % Implant panel Layout
      aui.pan.mousesel  = uix.Grid ('Parent', aui.pan.implant,   'Padding', 0,  'Spacing', 5);
      aui.lbl.mouse     = uicontrol('Parent', aui.pan.mousesel,  'style', 'text', 'String', 'Mouse: ');
      aui.lbl.implant   = uicontrol('Parent', aui.pan.mousesel,  'style', 'text', 'String', 'Implant: ');
      aui.lbl.injection = uicontrol('Parent', aui.pan.mousesel,  'style', 'text', 'String', 'Injection: ');
      aui.lst.mouse     = uicontrol('Parent', aui.pan.mousesel,  'style', 'popupmenu', 'Callback', @(~,~) app.loadMouse);
      aui.lst.implant   = uicontrol('Parent', aui.pan.mousesel,  'style', 'popupmenu', 'String', {''}, 'Enable', 'off', 'Callback', @(~,~) app.renewImplantCoords);
      aui.lst.injection = uicontrol('Parent', aui.pan.mousesel,  'style', 'popupmenu', 'String', {''}, 'Enable', 'off', 'Callback', @(~,~) app.renewInjectionCoords);
      aui.btn.mlock     = uicontrol('Parent', aui.pan.mousesel,  'style', 'togglebutton', 'CData', app.loadicon('locked_16.png'), 'Callback', @app.toggleUnlock);
      aui.btn.builder1  = uicontrol('Parent', aui.pan.mousesel,  'style', 'pushbutton', 'CData', app.loadicon('ConfigureView_16.png'), 'Callback', @app.openImplantBuilder);
      aui.btn.builder2  = uicontrol('Parent', aui.pan.mousesel,  'style', 'pushbutton', 'CData', app.loadicon('ConfigureView_16.png'), 'Callback', @app.openImplantBuilder);
      aui.btn.msave     = uicontrol('Parent', aui.pan.mousesel,  'style', 'pushbutton', 'CData', app.loadicon('file_save.png'), 'Enable', 'off', 'Callback', @(~,~) app.saveCoords);
      aui.btn.defimplt  = uicontrol('Parent', aui.pan.mousesel,  'style', 'pushbutton', 'Enable', 'off', 'CData', app.loadicon('ReplaceRun_16.png'), 'Callback', @(~,~) app.renewImplantCoords(true));
      aui.btn.definj    = uicontrol('Parent', aui.pan.mousesel,  'style', 'pushbutton', 'Enable', 'off', 'CData', app.loadicon('ReplaceRun_16.png'), 'Callback', @(~,~) app.renewInjectionCoords(true));
      
      aui.pan.mousesel.Widths  = [50, -1, 22, 22];
      aui.pan.mousesel.Heights = [22, 22, 22];
      
%       implantlist = [" ";sort(app.Database.implantdb.ImplantID)];
%       aui.lst.implant.String = implantlist;
%       injlist = [" ";sort(app.Database.injectiondb.InjComboID)];
%       aui.lst.injection.String = injlist;
      
      mlist = app.Database.mousedb(:,{'Mouse'});
      mlist = outerjoin(mlist, app.Database.mousedb, ...
        'Type', 'left', 'Keys', 'Mouse', 'MergeKeys', true);
      mstr  = rowfun(@(m,p,j) sprintf("%s  [%s]-[%s]",m,p,j), mlist(:,{'Mouse','ImplantType','InjectionCombo'}),'OutputFormat','uniform');      
      aui.lst.mouse.String = ["Sandbox Mode"; "Implant Preset"; "Injections Preset"; " "; mstr];
                        
      % Selected component
      aui.pan.selbar    = uix.HBox ('Parent',aui.pan.implant, 'Spacing', 5);
      aui.btn.selreset  = uicontrol('Parent',aui.pan.selbar,'style','pushbutton','CData', app.loadicon('Reset_16.png'), ...
        'Enable','off', 'Callback', @app.resetSelectedComponent, 'Tooltip', 'Reset to database value');
      aui.lbl.sellabel  = uicontrol('Parent',aui.pan.selbar,'style','edit','String','Selected Component','BackgroundColor','y','Enable','inactive','FontWeight','bold');
      aui.txt.sellabel  = uicontrol('Parent',aui.pan.selbar,'style','edit','String',' ','Enable','inactive','FontWeight','bold');
      aui.pan.selbar.Widths = [22, -1, 70];
      
      aui.pan.selcomp   = uix.Grid ('Parent',aui.pan.implant,'Spacing', 5);
      aui.pan.selection.Heights  = [22 -1];      
      
      aui.lbl.selcomp   = uicontrol  ('Parent',aui.pan.selcomp,'style','text','String','Component:');
      aui.lbl.selvol    = uicontrol  ('Parent',aui.pan.selcomp,'style','text','String','Volume (nL):');
      aui.lbl.selsite   = uicontrol  ('Parent',aui.pan.selcomp,'style','text','String','Site:');
      aui.lbl.selap     = uicontrol  ('Parent',aui.pan.selcomp,'style','text','String','AP (mm):');
      aui.lbl.selml     = uicontrol  ('Parent',aui.pan.selcomp,'style','text','String','ML (mm):');
      aui.lbl.seldv     = uicontrol  ('Parent',aui.pan.selcomp,'style','text','String','DV (mm):');
      aui.lst.selcomp   = uicomponent('Parent',aui.pan.selcomp,'Style','JComboBox', 'Enable', false, 'ItemStateChangedCallback', @app.updateSelectedComponent);
      aui.num.selvol    = uicomponent('Parent',aui.pan.selcomp,'Style','JSpinner',  'Enable', false); 
      aui.lst.selsite   = uicomponent('Parent',aui.pan.selcomp,'Style','JComboBox', 'Enable', false, 'ItemStateChangedCallback', @app.updateSelectedComponent);
      aui.num.selap     = uicomponent('Parent',aui.pan.selcomp,'Style','JSpinner',  'Enable', false); 
      aui.num.selml     = uicomponent('Parent',aui.pan.selcomp,'Style','JSpinner',  'Enable', false); 
      aui.num.seldv     = uicomponent('Parent',aui.pan.selcomp,'Style','JSpinner',  'Enable', false); 
      aui.pan.selcomp.Widths  = [80 -1];      
      aui.pan.selcomp.Heights = 22*ones(6,1);      
      
      aui.lst.selcomp.Model    = javax.swing.DefaultComboBoxModel(app.Database.getComponentsList());
      aui.lst.selcomp.Editable = 0;

      aui.lst.selsite.Model    = javax.swing.DefaultComboBoxModel(app.Database.getBrainSitesList());
      aui.lst.selsite.Editable = 1;
      
      app.formatJSpinner(aui.num.selvol, 0,   0, Inf,   50, '',     @app.updateSelectedComponent);
      app.formatJSpinner(aui.num.selap,  0, -10,  10, 0.02, '0.00', @app.updateSelectedComponent);
      app.formatJSpinner(aui.num.selml,  0, -10,  10, 0.02, '0.00', @app.updateSelectedComponent);
      app.formatJSpinner(aui.num.seldv,  0, -10,  10, 0.02, '0.00', @app.updateSelectedComponent);
      
      % Implant table:      
      aui.txt.comptable = uicontrol('Parent',aui.pan.implant,'style','edit','String','Component Table','BackgroundColor',[0.9 0.9 0.9],'Enable','inactive','FontWeight','bold');
      aui.tbl.implant   = uitable('Parent', aui.pan.implant);
      aui.tbl.implant.ColumnName  = {'Component','Vol. (nL)','Site'};
      aui.tbl.implant.ColumnWidth = {'auto',55,50};
      aui.tbl.implant.CellSelectionCallback = @app.populateSelectedComponent;
      
      aui.pan.implant.Heights = [50, 86, 22, 168, 22, -1];

      app.ui = aui;
      app.updateImplantList();
      app.updateInjectionsList();
    end
    
    function initAtlasPlot(app)
      aui = app.ui;
      aui.pan.pointer   = uix.HBox('Parent', aui.pan.mainright, 'Spacing', 3);
%       ui.pan.selection = uix.HBox('Parent', ui.pan.mainright, 'Spacing', 5);
      aui.pan.plots     = uix.VBoxFlex('Parent', aui.pan.mainright, 'Spacing', 5);
      aui.pan.ctrls     = uix.HBox('Parent', aui.pan.mainright, 'Spacing', 3);
      aui.pan.mainright.Heights = [22,-1,30];
      
      % Toggle Buttons
      aui.btn.stim      = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Stim',  'Callback',@app.showImplantComponent);
      aui.btn.stim2     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Stim2', 'Callback',@app.showImplantComponent);
      aui.btn.stim3     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Stim3', 'Callback',@app.showImplantComponent);
      aui.btn.stim4     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Stim4', 'Callback',@app.showImplantComponent);
      aui.btn.icmk      = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','iCMK',  'Callback',@app.showImplantComponent);
      aui.btn.ipv       = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','iPV',   'Callback',@app.showImplantComponent);
      aui.btn.ccmk      = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','cCMK',  'Callback',@app.showImplantComponent);
      aui.btn.cpv       = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','cPV',   'Callback',@app.showImplantComponent);
      aui.btn.fc1       = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','FC1',   'Callback',@app.showImplantComponent);
      aui.btn.fc2       = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','FC2',   'Callback',@app.showImplantComponent);
      aui.btn.fc3       = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','FC3',   'Callback',@app.showImplantComponent);
      aui.btn.fc4       = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','FC4',   'Callback',@app.showImplantComponent);
      aui.btn.fc5       = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','FC5',   'Callback',@app.showImplantComponent);
      aui.btn.fc6       = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','FC6',   'Callback',@app.showImplantComponent);
      aui.btn.elec1     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec1', 'Callback',@app.showImplantComponent);
      aui.btn.elec2     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec2', 'Callback',@app.showImplantComponent);
      aui.btn.elec3     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec3', 'Callback',@app.showImplantComponent);
      aui.btn.elec4     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec4', 'Callback',@app.showImplantComponent);
      aui.btn.elec5     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec5', 'Callback',@app.showImplantComponent);
      aui.btn.elec6     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec6', 'Callback',@app.showImplantComponent);
      aui.btn.elec7     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec7', 'Callback',@app.showImplantComponent);
      aui.btn.elec8     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec8', 'Callback',@app.showImplantComponent);
      aui.btn.elec9     = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec9', 'Callback',@app.showImplantComponent);
      aui.btn.elec10    = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec10','Callback',@app.showImplantComponent);
      aui.btn.elec11    = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec11','Callback',@app.showImplantComponent);
      aui.btn.elec12    = uicontrol('Parent',aui.pan.ctrls,'style','togglebutton','String','Elec12','Callback',@app.showImplantComponent);
      aui.btn.all_implant = [aui.btn.stim, aui.btn.stim2, aui.btn.stim3, aui.btn.stim4, ...
        aui.btn.icmk, aui.btn.ipv, aui.btn.ccmk, aui.btn.cpv, ...
        aui.btn.fc1, aui.btn.fc2, aui.btn.fc3, aui.btn.fc4, aui.btn.fc5, aui.btn.fc6, ...
        aui.btn.elec1, aui.btn.elec2, aui.btn.elec3, aui.btn.elec4, aui.btn.elec5, aui.btn.elec6, ...
        aui.btn.elec7, aui.btn.elec8, aui.btn.elec9, aui.btn.elec10, aui.btn.elec11, aui.btn.elec12];
      
      % Coodinate controls
      aui.spc.pspc1    = uix.Empty  ('Parent',aui.pan.pointer);
      aui.btn.pointer1 = uicontrol  ('Parent',aui.pan.pointer,'style','togglebutton','Callback',@(~,~) app.updatePointers);
      aui.lbl.p1ap     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','AP','BackgroundColor','r','ForegroundColor','w', app.LABEL_STYLE{:});
      aui.num.p1ap     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p1ml     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','ML','BackgroundColor','r','ForegroundColor','w', app.LABEL_STYLE{:});
      aui.num.p1ml     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p1dv     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','DV','BackgroundColor','r','ForegroundColor','w', app.LABEL_STYLE{:});
      aui.num.p1dv     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p1mm     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','mm');
      aui.spc.pspc2a   = uix.Empty  ('Parent',aui.pan.pointer);
      aui.spc.pspc2    = uix.Empty  ('Parent',aui.pan.pointer);
      aui.btn.pointer2 = uicontrol  ('Parent',aui.pan.pointer,'style','togglebutton','Callback',@(~,~) app.updatePointers);
      aui.lbl.p2ap     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','AP','BackgroundColor','g', app.LABEL_STYLE{:});
      aui.num.p2ap     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p2ml     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','ML','BackgroundColor','g', app.LABEL_STYLE{:});
      aui.num.p2ml     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p2dv     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','DV','BackgroundColor','g', app.LABEL_STYLE{:});
      aui.num.p2dv     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p2mm     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','mm');
      aui.spc.pspc3a   = uix.Empty  ('Parent',aui.pan.pointer);
      aui.spc.pspc3    = uix.Empty  ('Parent',aui.pan.pointer);
      aui.btn.pointer3 = uicontrol  ('Parent',aui.pan.pointer,'style','togglebutton','Callback',@(~,~) app.updatePointers);
      aui.lbl.p3ap     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','AP','BackgroundColor','b','ForegroundColor','w', app.LABEL_STYLE{:});
      aui.num.p3ap     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p3ml     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','ML','BackgroundColor','b','ForegroundColor','w', app.LABEL_STYLE{:});
      aui.num.p3ml     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p3dv     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','DV','BackgroundColor','b','ForegroundColor','w', app.LABEL_STYLE{:});
      aui.num.p3dv     = uicomponent('Parent',aui.pan.pointer,'Style','JSpinner'); 
      aui.lbl.p3mm     = uicontrol  ('Parent',aui.pan.pointer,'style','text','String','mm');
      aui.spc.pspc4    = uix.Empty  ('Parent',aui.pan.pointer);
      aui.pan.pointer.Widths = [-1, 12, 22, 60, 22, 60, 22, 60, 18, 20, -1, 12, 22, 60, 22, 60, 22, 60, 18, 20, -1, 12, 22, 60, 22, 60, 22, 60, 18, -1];
      
      app.formatJSpinner(aui.num.p1ap, -2.06, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      app.formatJSpinner(aui.num.p1ml, -1.60, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      app.formatJSpinner(aui.num.p1dv, -1.50, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      app.formatJSpinner(aui.num.p2ap,  0.00, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      app.formatJSpinner(aui.num.p2ml,  0.00, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      app.formatJSpinner(aui.num.p2dv,  0.00, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      app.formatJSpinner(aui.num.p3ap, -2.06, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      app.formatJSpinner(aui.num.p3ml,  1.60, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      app.formatJSpinner(aui.num.p3dv, -1.90, -10, 10, 0.02, '0.00', @(~,~) app.updatePointers);
      
      % Plots
      aui.ax.coronal   = axes('Parent', aui.pan.plots, 'ActivePositionProperty', 'position');
      aui.ax.sagittal  = axes('Parent', aui.pan.plots, 'ActivePositionProperty', 'position');
      aui.im.coronal   = image(aui.ax.coronal,  -5:0.1:5, -1:0.1:7, 255*ones(81,101,3));
      aui.im.sagittal  = image(aui.ax.sagittal, -7:0.1:9, -1:0.1:7, 255*ones(81,161,3));    
      aui.ax.sagittal.XDir = 'reverse';
      aui.ax.coronal.UserData  = {};
      aui.ax.sagittal.UserData = {};
      
      ax = [aui.ax.coronal, aui.ax.sagittal];
      for aa = 1:numel(ax)
        enableDefaultInteractivity(ax(aa));
        axtoolbar(ax(aa),'default');
        ax(aa).Interactions = [panInteraction zoomInteraction dataTipInteraction];       
      end
      
      hold(aui.ax.coronal,'on');
      hold(aui.ax.sagittal,'on');
      aui.plt.cpoint1  = plot(aui.ax.coronal, nan,nan,'r.','MarkerSize',20);
      aui.plt.cpoint2  = plot(aui.ax.coronal, nan,nan,'g.','MarkerSize',20);
      aui.plt.cpoint3  = plot(aui.ax.coronal, nan,nan,'b.','MarkerSize',20);
      aui.plt.spoint1  = plot(aui.ax.sagittal,nan,nan,'r.','MarkerSize',20);
      aui.plt.spoint2  = plot(aui.ax.sagittal,nan,nan,'g.','MarkerSize',20);
      aui.plt.spoint3  = plot(aui.ax.sagittal,nan,nan,'b.','MarkerSize',20);
      axis(aui.ax.coronal,'equal','tight','off');
      axis(aui.ax.sagittal,'equal','tight','off');
      aui.pan.plots.Heights = [-3 -2];
      
      app.ui = aui;
      app.plotAtlas(-2.06, 1.6);
      app.updatePointers();
      
    end
    
    function plotAtlas(app, ap, ml)
      
      if ~exist('ap','var')
        ap = app.ui.lst.coronal.String{app.ui.lst.coronal.Value};
        ml = app.ui.lst.sagittal.String{app.ui.lst.sagittal.Value};
        ap = str2double(ap(1:end-2));
        ml = str2double(ml(1:end-2));
      end
      
      app.atlas = sunlab.atlas.get_mouse_atlas(ap, ml);
      set(app.ui.im.coronal, 'CData', app.atlas.coronal.im, ...
        'XData',app.atlas.coronal.xx,'YData',app.atlas.coronal.yy);
      set(app.ui.im.sagittal, 'CData', app.atlas.sagittal.im, ...
        'XData',app.atlas.sagittal.xx,'YData',app.atlas.sagittal.yy);
      
      clist = app.atlas.db.Coord(app.atlas.db.Section=="Coronal");
      app.ui.lst.coronal.String = arrayfun(@(x) sprintf('%.2fmm',x), clist, 'UniformOutput', false);
      app.ui.lst.coronal.Value  = find(clist == app.atlas.coronal.Coord);
      
      slist = app.atlas.db.Coord(app.atlas.db.Section=="Sagittal");
      app.ui.lst.sagittal.String = arrayfun(@(x) sprintf('%.2fmm',x), slist, 'UniformOutput', false);
      app.ui.lst.sagittal.Value  = find(slist == app.atlas.sagittal.Coord);      
      
      % Fade out components not on this layer
      app.updateImplantRender();
      
    end
    
    function updatePointers(app)
      p1 = [app.ui.num.p1ap.Value, app.ui.num.p1ml.Value, app.ui.num.p1dv.Value];
      p2 = [app.ui.num.p2ap.Value, app.ui.num.p2ml.Value, app.ui.num.p2dv.Value];
      p3 = [app.ui.num.p3ap.Value, app.ui.num.p3ml.Value, app.ui.num.p3dv.Value];
      
      set(app.ui.plt.cpoint1, 'XData', p1(2), 'YData', -p1(3), 'Visible', app.ui.btn.pointer1.Value);
      set(app.ui.plt.cpoint2, 'XData', p2(2), 'YData', -p2(3), 'Visible', app.ui.btn.pointer2.Value);
      set(app.ui.plt.cpoint3, 'XData', p3(2), 'YData', -p3(3), 'Visible', app.ui.btn.pointer3.Value);
      
      set(app.ui.plt.spoint1, 'XData', p1(1), 'YData', -p1(3), 'Visible', app.ui.btn.pointer1.Value);
      set(app.ui.plt.spoint2, 'XData', p2(1), 'YData', -p2(3), 'Visible', app.ui.btn.pointer2.Value);
      set(app.ui.plt.spoint3, 'XData', p3(1), 'YData', -p3(3), 'Visible', app.ui.btn.pointer3.Value);
      
      COLOR = {{[0.8,0.8,0.8],'r'},{[0.8,0.8,0.8],'g'},{[0.8,0.8,0.8],'b'}};
      app.ui.btn.pointer1.BackgroundColor = COLOR{1}{app.ui.btn.pointer1.Value+1};
      app.ui.btn.pointer2.BackgroundColor = COLOR{2}{app.ui.btn.pointer2.Value+1};
      app.ui.btn.pointer3.BackgroundColor = COLOR{3}{app.ui.btn.pointer3.Value+1};
      uistack(app.ui.plt.spoint1, 'top')
      uistack(app.ui.plt.spoint2, 'top')
      uistack(app.ui.plt.spoint3, 'top')
    end
    
    function updateImplantRender(app)     
      if isempty(app.ui.tbl.implant.UserData), return; end
      
      coords = app.ui.tbl.implant.UserData.working;
      
      ap = app.atlas.coronal.Coord;
      ml = app.atlas.sagittal.Coord;
      coords.dAP = abs(coords.AP__mm - ap);
      coords.dML = abs(abs(coords.ML__mm) - ml);
      for ii = 1:height(coords)
        if isempty(coords.coronal{ii}), continue; end
        r = coords.coronal{ii}.UserData.Radius;
        coords.coronal{ii}. UserData.Fade(coords.dAP(ii) > 0.9*r);
        coords.sagittal{ii}.UserData.Fade(coords.dML(ii) > 0.9*r);
      end      
    end
    
    function loadMouse(app, mouse)
      
      % FIXME: check for unsaved data              
      if exist('mouse','var')
        lookup = find(startsWith(app.ui.lst.mouse.String, mouse));
        if isempty(lookup)
          app.ui.lst.mouse.String = [mouse; app.ui.lst.mouse.String];
          app.ui.lst.mouse.Value  = 1;
        else
          app.ui.lst.mouse.Value = lookup(1);
        end
        
      % Previously in Sandbox mode, save data
      elseif ~isempty(app.ui.lst.mouse.UserData) && ...
          strcmp(app.ui.lst.mouse.UserData,'Sandbox')
        app.saveSandbox();
      end
            
      mouse      = strtok(app.ui.lst.mouse.String{app.ui.lst.mouse.Value});
      implant    = "";
      injections = "";
      app.ui.lst.mouse.UserData   = mouse;
      app.ui.lst.implant.Enable   = 'off';
      app.ui.lst.injection.Enable = 'off';
      app.ui.btn.mlock.Enable     = 'on';
      
      % There 4 options here:
      %   Mouse             - Configure the implant for the specified mouse
      %                       User will be able to save coords for the selected mouse
      %   Sandbox Mode      - Free canvas to play with implant/injection configurations
      %                       Saving not enabled
      %   Implant Preset    - Configure the preset values for a specific implant id
      %                       Save preset coords and brain sites (but not component) for each implant
      %   Injections Preset - Configure the preset values for a specific injection combo
      
      switch mouse
        case {'Sandbox'}
          app.selectMode(app.ui.btn.msandbox);
          app.ui.lst.implant.Enable   = 'on';
          app.ui.lst.injection.Enable = 'on';
          app.ui.btn.mlock.Enable     = 'off';
          app.loadSandboxMode();
          return;
          
        case {'Implant'}
          app.selectMode(app.ui.btn.mimplant);
          app.ui.lst.injection.Value = 1;
          app.ui.lst.implant.Enable  = 'on';
          implant = app.ui.lst.implant.String{app.ui.lst.implant.Value};
          mouse      = "";
          injections = "";
          app.setCoords(mouse, implant, injections);
          
        case {'Injections'}
          app.selectMode(app.ui.btn.minjection);
          app.ui.lst.implant.Value = 1;
          app.ui.lst.injection.Enable = 'on';
          injections = app.ui.lst.injection.String{app.ui.lst.injection.Value};
          mouse   = "";
          implant = "";
          app.setCoords(mouse, implant, injections);
          
        otherwise      
          app.selectMode(app.ui.btn.mmouse);
          if ismember(mouse, app.Database.mousedb.Mouse)
            implant    = app.Database.mousedb.ImplantType(mouse);
            injections = app.Database.mousedb.InjectionCombo(mouse);
          end
          app.setImplant(implant);
          app.setInjections(injections);
          app.setCoords(mouse);
      end
      
    end
    
    function loadSandboxMode(app)
      if isempty(app.Sandbox)
        app.Sandbox = struct();
        app.Sandbox.Implant    = "";
        app.Sandbox.Injections = "";        
        app.Sandbox.Coords     = "";
      end
      
      app.setImplant(app.Sandbox.Implant);
      app.setInjections(app.Sandbox.Injections);
      app.setCoords(app.Sandbox.Coords);      

      % Lock/Unlock
      app.ui.lst.selcomp.Enabled  = true;
      app.ui.lst.selsite.Enabled  = true;
      app.ui.num.selvol.Enabled   = true;
      app.ui.num.selap.Enabled    = true;
      app.ui.num.selml.Enabled    = true;
      app.ui.num.seldv.Enabled    = true;
      app.ui.btn.selreset.Enable  = 'on';
      app.ui.btn.defimplt.Enable  = 'on';
      app.ui.btn.definj.Enable    = 'on';      
    end

    function saveSandbox(app)
      app.Sandbox.Implant    = app.ui.lst.implant.String{app.ui.lst.implant.Value};
      app.Sandbox.Injections = app.ui.lst.injection.String{app.ui.lst.injection.Value};
      app.Sandbox.Coords     = app.ui.tbl.implant.UserData.working;
      
      app.ui.lst.selcomp.Enabled  = false;
      app.ui.lst.selsite.Enabled  = false;
      app.ui.num.selvol.Enabled   = false;
      app.ui.num.selap.Enabled    = false;
      app.ui.num.selml.Enabled    = false;
      app.ui.num.seldv.Enabled    = false;
      app.ui.btn.selreset.Enable  = 'off';
      app.ui.btn.defimplt.Enable  = 'off';
      app.ui.btn.definj.Enable    = 'off';      
    end
    
    function setImplant(app, implantid)
      [~,idx] = ismember(implantid, app.ui.lst.implant.String);
      if idx == 0
        app.ui.lst.implant.String = sort([app.ui.lst.implant.String; cellstr(implantid)]);
        [~,idx] = ismember(implantid, app.ui.lst.implant.String);
      end
      app.ui.lst.implant.Value = idx;
    end
    
    function setInjections(app, injid)
      [~,idx] = ismember(injid, app.ui.lst.injection.String);
      if idx == 0
        app.ui.lst.injection.String = sort([app.ui.lst.injection.String; cellstr(injid)]);
        [~,idx] = ismember(injid, app.ui.lst.injection.String);
      end
      app.ui.lst.injection.Value = idx;
    end
    
    function renewImplantCoords(app, replace)
      coords    = app.ui.tbl.implant.UserData.working;
      implant   = app.ui.lst.implant.String{app.ui.lst.implant.Value};
      newcoords = app.Database.getImplantDefaultCoords(implant);
      newcoords = app.getCoordShortNames(newcoords);
      newcoords.Properties.RowNames = newcoords.ShortLabel;

      % By default, do not replace coords table with newly selected implant default values
      if ~exist('replace','var'), replace = false; end

      % Implant preset mode
      if strcmp(app.ui.lst.mouse.UserData,'Implant')
        % Replace table when modify button is locked
        replace = ~app.ui.btn.mlock.Value;
      end
      
      if replace
        mask = startsWith(coords.ShortLabel,"Elec") | startsWith(coords.ShortLabel,"FC");
        coords(mask,:) = [];
        coords = [coords(:,newcoords.Properties.VariableNames); newcoords];
      else        
        blank = coords.ShortLabel(ismissing(coords.Component) | coords.Component=="" | coords.Component=="-");
        blank = intersect(blank, newcoords.ShortLabel);
        coords(blank,newcoords.Properties.VariableNames) = newcoords(blank,:);    
        newvars = setdiff(newcoords.ShortLabel, coords.ShortLabel);
        coords = [coords(:,newcoords.Properties.VariableNames); newcoords(newvars,:)];       
      end
      coords = app.drawImplantROI(coords);
      app.ui.tbl.implant.UserData.working = coords;
      app.updateCoords();
      app.updateImplantRender();      
    end
    
    function renewInjectionCoords(app, replace)
      coords    = app.ui.tbl.implant.UserData.working;
      injcombo  = app.ui.lst.injection.String{app.ui.lst.injection.Value};
      newcoords = app.Database.getInjectionComboDefaultCoords(injcombo);
      newcoords = app.getCoordShortNames(newcoords);
      newcoords.Properties.RowNames = newcoords.ShortLabel;

      % By default, do not replace coords table with newly selected implant default values
      if ~exist('replace','var'), replace = false; end

      % Implant preset mode
      if strcmp(app.ui.lst.mouse.UserData,'Injections')
        % Replace table when modify button is locked
        replace = ~app.ui.btn.mlock.Value;
      end
      
      if replace
        mask = startsWith(coords.ShortLabel,"Stim") | startsWith(coords.CoordLabel,"Photom");
        coords(mask,:) = [];
        coords = [coords(:,newcoords.Properties.VariableNames); newcoords];
      else        
        blank = coords.ShortLabel(ismissing(coords.Component) | coords.Component=="" | coords.Component=="-");
        blank = intersect(blank, newcoords.ShortLabel);
        coords(blank,newcoords.Properties.VariableNames) = newcoords(blank,:);        
        newvars = setdiff(newcoords.ShortLabel, coords.ShortLabel);
        coords = [coords(:,newcoords.Properties.VariableNames); newcoords(newvars,:)];       
      end
      coords = app.drawImplantROI(coords);
      app.ui.tbl.implant.UserData.working = coords;      
      app.updateCoords();
      app.updateImplantRender();      
    end
    
    function setCoords(app, mouse, varargin)
      
      if istable(mouse)
        coords = mouse;
      else
        coords = app.Database.getMouseCoords(mouse, varargin{:});
        coords = app.getCoordShortNames(coords);
      end
      
      switch app.ui.lst.mouse.UserData
        case {'Implant'}
          coords = coords(startsWith(coords.CoordLabel,'Elec') | startsWith(coords.CoordLabel,'Fiber'),:);
        case {'Injections'}
          coords = coords(startsWith(coords.CoordLabel,'Stimulant') | startsWith(coords.CoordLabel,'Photom'),:);
      end
      
      % Update plot
      coords = app.drawImplantROI(coords);
      app.ui.tbl.implant.UserData = struct('db',coords,'working',coords);
      
      % Update implant rendering based on current slice section
      app.clearSelectedComponent();
      app.updateCoords();
      app.updateImplantRender();      
    end
    
    function coords = drawImplantROI(app, coords)
      
      vars = intersect(coords.Properties.VariableNames, {'Style','H1','H2','coronal','sagittal','button'});
      coords = removevars(coords,vars);
      
      delete(cat(1,app.ui.ax.coronal.UserData{:}))
      delete(cat(1,app.ui.ax.sagittal.UserData{:}))
      coords = outerjoin(coords,app.styles,'Type','left','Keys','Component','MergeKeys',true);
      coords = app.Database.sortCoords(coords);
      H1 = sunlab.atlas.plot_implant(app.ui.ax.coronal,  "coronal",  coords);
      H2 = sunlab.atlas.plot_implant(app.ui.ax.sagittal, "sagittal", coords);
      coords.coronal  = H1(:);
      coords.sagittal = H2(:);
      app.ui.ax.coronal.UserData  = H1;
      app.ui.ax.sagittal.UserData = H2;
      
      ENABLE = {'on','off'};
      [app.ui.btn.all_implant.Enable] = deal('off');
      [app.ui.btn.all_implant.Value]  = deal(0);
      [app.ui.btn.all_implant.BackgroundColor] = deal([0.8,0.8,0.8]);
      [app.ui.btn.all_implant.ForegroundColor] = deal('k');
      for ii = 1:height(coords)
        btn = app.ui.btn.(lower(coords.ShortLabel(ii)));
        btn.Enable = ENABLE{isempty(coords.coronal{ii})+1};
        btn.Value  = 1;
        coords.button(ii) = btn;
        if ~isempty(coords.coronal{ii})
          btn.BackgroundColor = coords.coronal{ii}.Color;
          gg = rgb2gray(btn.BackgroundColor);
          if sum(gg) <= 1.5
            btn.ForegroundColor = 'w';
          end
        end
      end      
      coords.Properties.RowNames = coords.ShortLabel;   
    end
    
    function updateCoords(app)
      % Update table display
      coords  = app.ui.tbl.implant.UserData.working;
      coords_ = coords(:,{'ShortLabel','ShortComponent','Volume__nL','BrainSite'});
      warning off
      coords_ = convertvars(coords_, @isstring, 'char');
      warning on
      coords_ = table2cell(coords_); 
      nanmask = cellfun(@isnan, coords_(:,3));
      coords_(nanmask,3) = {''};
      app.ui.tbl.implant.Data     = coords_(:,2:end);
      app.ui.tbl.implant.RowName  = coords_(:,1);      
    end
    
    function coords = getCoordShortNames(app, coords)
      
      % Short Labels
      coords.ShortLabel = coords.CoordLabel;
      mask = startsWith(coords.ShortLabel,"Photom_");
      coords.ShortLabel(mask) = extractAfter(coords.ShortLabel(mask),"Photom_");
      mask = startsWith(coords.ShortLabel,"FiberCannula");
      coords.ShortLabel(mask) = "FC" + extractAfter(coords.ShortLabel(mask),"FiberCannula");
      mask = startsWith(coords.ShortLabel,"Electrode");
      coords.ShortLabel(mask) = "Elec" + extractAfter(coords.ShortLabel(mask),"Electrode");
      mask = startsWith(coords.ShortLabel,"Stimulant");
      coords.ShortLabel(mask) = "Stim" + extractAfter(coords.ShortLabel(mask),"Stimulant");
      
      % Short Component names
      
      if ismember('ShortComponent',coords.Properties.VariableNames)
        coords = removevars(coords,'ShortComponent');
      end
      
      coords = outerjoin(coords, app.Database.codex(:,{'ItemCode','ItemShortName'}), ...
        'Type', 'Left', 'LeftKeys', 'Component', 'RightKeys', 'ItemCode', 'RightVariables', 'ItemShortName');
      mask = ismissing(coords.ItemShortName) | coords.ItemShortName == "";
      coords.ItemShortName(mask) = coords.Component(mask);
      coords = renamevars(coords, 'ItemShortName', 'ShortComponent');      
      coords = app.Database.sortCoords(coords);
      
    end
    
    function clearSelectedComponent(app)
      % disable callback
      app.ui.lst.selcomp.ItemStateChangedCallback = [];
      app.ui.lst.selsite.ItemStateChangedCallback = [];
      app.ui.num.selvol.StateChangedCallback      = [];
      app.ui.num.selap .StateChangedCallback      = [];
      app.ui.num.selml .StateChangedCallback      = [];
      app.ui.num.seldv .StateChangedCallback      = [];
      
      app.ui.txt.sellabel.String = ' ';
      app.ui.txt.sellabel.UserData = [];
      app.ui.lst.selcomp.SelectedItem = ' ';
      app.ui.lst.selsite.SelectedItem = ' ';
      app.ui.num.selvol.Value = nan;
      app.ui.num.selap.Value  = nan;
      app.ui.num.selml.Value  = nan;
      app.ui.num.seldv.Value  = nan;
    end
    
    function populateSelectedComponent(app, src, evt)
            
      idx = evt.Indices;
      if isempty(idx), return; end
      
      % disable callback
      app.ui.lst.selcomp.ItemStateChangedCallback = [];
      app.ui.lst.selsite.ItemStateChangedCallback = [];
      app.ui.num.selvol.StateChangedCallback      = [];
      app.ui.num.selap .StateChangedCallback      = [];
      app.ui.num.selml .StateChangedCallback      = [];
      app.ui.num.seldv .StateChangedCallback      = [];
      
      idx = idx(1,1);
      dat = app.ui.tbl.implant.UserData.working(idx,:);
      app.ui.txt.sellabel.String   = dat.ShortLabel;
      app.ui.txt.sellabel.UserData = idx;
      app.ui.lst.selcomp.SelectedItem = char(dat.Component);
      app.ui.lst.selsite.SelectedItem = char(dat.BrainSite);
      app.ui.num.selvol.Value = dat.Volume__nL;
      app.ui.num.selap.Value  = dat.AP__mm;
      app.ui.num.selml.Value  = dat.ML__mm;
      app.ui.num.seldv.Value  = dat.DV__mm;

      if ~isempty(dat.coronal{1})
        app.ui.txt.sellabel.BackgroundColor = dat.coronal{1}.Color;
        gg = rgb2gray(app.ui.txt.sellabel.BackgroundColor);
        if sum(gg) <= 1.5
          app.ui.txt.sellabel.ForegroundColor = 'w';
        else
          app.ui.txt.sellabel.ForegroundColor = 'k';
        end
      else
        app.ui.txt.sellabel.BackgroundColor = 'w';
        app.ui.txt.sellabel.ForegroundColor = 'k';
      end
      
      %renable callback
      app.ui.lst.selcomp.ItemStateChangedCallback = @app.updateSelectedComponent;
      app.ui.lst.selsite.ItemStateChangedCallback = @app.updateSelectedComponent;
      app.ui.num.selvol.StateChangedCallback      = @app.updateSelectedComponent;
      app.ui.num.selap .StateChangedCallback      = @app.updateSelectedComponent;
      app.ui.num.selml .StateChangedCallback      = @app.updateSelectedComponent;
      app.ui.num.seldv .StateChangedCallback      = @app.updateSelectedComponent;
      
    end
    
    function showImplantComponent(app, src, evt)
      label = src.String;
      coord = app.ui.tbl.implant.UserData.working;
      coord.coronal {label}.Visible = coord.button(label).Value;
      coord.sagittal{label}.Visible = coord.button(label).Value;
    end
    
    function openImplantBuilder(app, src, evt)
      imb = sunlab.app.ImplantBuilder(app.Database);
      if ~isempty(app.listener_implantlist),   delete(app.listener_implantlist);   end
      if ~isempty(app.listener_injectionlist), delete(app.listener_injectionlist); end
      app.listener_implantlist   = addlistener(imb,'ImplantListUpdate',  @(~,~) app.updateImplantList(true));
      app.listener_injectionlist = addlistener(imb,'InjectionListUpdate',@(~,~) app.updateInjectionsList(true));
    end
    
    function selectMode(app, src, evt)
      
      if ~exist('evt','var'), evt = []; end
      
      % Deselect all other mode buttons
      for bb = app.ui.btn.modeselect
        if bb ~= src
          bb.Value = 0;
        end
      end
      
      if src.Value && ~isempty(evt)
        switch src
          case app.ui.btn.msandbox
            app.loadMouse('Sandbox');
          case app.ui.btn.mimplant
            app.loadMouse('Implant');
          case app.ui.btn.minjection
            app.loadMouse('Injection');
          otherwise
            app.loadMouse(' ');
        end
      else
        % Unclicking the button, turn it back on and do nothing else
        src.Value = 1;
      end
      
    end
    
    function toggleUnlock(app, src, evt)
      switch app.ui.btn.mlock.Value
        case 1
          app.ui.btn.mlock.CData    = app.loadicon('Reset_16.png');
          app.ui.btn.mlock.Tooltip  = 'Reset Scoreboard values and Lock';
          app.ui.btn.mlock.UserData = 1;          
          
        case 0
          process = true;
          if ~isempty(app.ui.btn.mlock.UserData)
            resp = questdlg( ...
              'All configurations will be reset. Continue?', 'Reset', ...
              'Continue', 'Cancel', 'Cancel');
            process = strcmp(resp,'Continue');
          end
          if process
            app.ui.btn.mlock.CData    = app.loadicon('locked_16.png');
            app.ui.btn.mlock.Tooltip  = 'Unlock to edit ScoreBoard';
            app.ui.btn.mlock.UserData = [];
            app.loadMouse();
          else
            app.ui.btn.mlock.Value = 1;
          end
      end
      
      % Lock/Unlock
      ENABLE = {'off','on'};
      unlock = app.ui.btn.mlock.Value;
      app.ui.lst.mouse.Enable     = ENABLE{~unlock+1};
      app.ui.lst.selsite.Enabled  = unlock;
      app.ui.num.selvol.Enabled   = unlock;
      app.ui.num.selap.Enabled    = unlock;
      app.ui.num.selml.Enabled    = unlock;
      app.ui.num.seldv.Enabled    = unlock;
      app.ui.btn.msave.Enable     = ENABLE{unlock+1};
      app.ui.btn.selreset.Enable  = ENABLE{unlock+1};

      app.ui.btn.msandbox.Enable   = ENABLE{~unlock+1};
      app.ui.btn.mimplant.Enable   = ENABLE{~unlock+1};
      app.ui.btn.minjection.Enable = ENABLE{~unlock+1};
      app.ui.btn.mmouse.Enable     = ENABLE{~unlock+1};
      
      mode = app.ui.lst.mouse.UserData;
      switch mode
        case {'Implant'}
          app.ui.lst.implant.Enable   = ENABLE{~unlock+1};
          app.ui.lst.injection.Enable = 'off';
          app.ui.lst.selcomp.Enabled  = false;          
          app.ui.lst.selsite.Enabled  = false;          
          app.ui.btn.defimplt.Enable  = ENABLE{unlock+1};
          app.ui.btn.definj.Enable    = 'off';
        case {'Injections'}
          app.ui.lst.implant.Enable   = 'off';
          app.ui.lst.injection.Enable = ENABLE{~unlock+1};
          app.ui.lst.selcomp.Enabled  = false;          
          app.ui.lst.selsite.Enabled  = false;          
          app.ui.btn.defimplt.Enable  = 'off';
          app.ui.btn.definj.Enable    = ENABLE{unlock+1};
        otherwise
          app.ui.lst.implant.Enable   = ENABLE{unlock+1};
          app.ui.lst.injection.Enable = ENABLE{unlock+1};
          app.ui.lst.selcomp.Enabled  = unlock;          
          app.ui.lst.selsite.Enabled  = unlock;          
          app.ui.btn.defimplt.Enable  = ENABLE{unlock+1};
          app.ui.btn.definj.Enable    = ENABLE{unlock+1};
      end
      % implant lock
      % 
      
    end

    function resetSelectedComponent(app, src, evt)
      resp = questdlg( ...
        'All configurations will be reset. Continue?', 'Reset', ...
        'Continue', 'Cancel', 'Cancel');
      if strcmp(resp,'Continue') && ~isempty(app.ui.txt.sellabel.UserData)
        idx = app.ui.txt.sellabel.UserData;
        dat = app.ui.tbl.implant.UserData.db(idx,:);
        app.ui.lst.selcomp.SelectedItem = char(dat.Component);
        app.ui.lst.selsite.SelectedItem = char(dat.BrainSite);
        app.ui.num.selvol.Value = dat.Volume__nL;
        app.ui.num.selap.Value  = dat.AP__mm;
        app.ui.num.selml.Value  = dat.ML__mm;
        app.ui.num.seldv.Value  = dat.DV__mm;        
      end
    end    
    
    function updateSelectedComponent(app, src, evt)
      idx    = app.ui.txt.sellabel.UserData;
      coords = app.ui.tbl.implant.UserData.working(idx,:);
      coords.Component  = string(app.ui.lst.selcomp.SelectedItem);
      coords.BrainSite  = string(app.ui.lst.selsite.SelectedItem);
      coords.Volume__nL = app.ui.num.selvol.Value;
      coords.AP__mm     = app.ui.num.selap.Value;
      coords.ML__mm     = app.ui.num.selml.Value;
      coords.DV__mm     = app.ui.num.seldv.Value;
      
      coords = app.getCoordShortNames(coords);
      app.ui.tbl.implant.UserData.working(idx,:) = coords(:,app.ui.tbl.implant.UserData.working.Properties.VariableNames);
      
      % update table      
      app.updateCoords();
      
      % update plot
      coords.coronal{1}.UserData.SetVolume(coords.Volume__nL);
      coords.coronal{1}.UserData.SetCoords(coords.AP__mm,coords.ML__mm,coords.DV__mm);
      app.updateImplantRender();
    end
    
    function saveCoords(app)
      
      % Confirm save
      confirm = questdlg('Database coordinates will be updated.', 'Save', 'Update', 'Cancel', 'Update');
      if ~strcmp(confirm,'Update'), return; end
      
      pbar = waitbar(0.5, 'Saving coordinates ...', 'WindowStyle', 'modal');
      
      implantid = app.ui.lst.implant.String{app.ui.lst.implant.Value};
      injid     = app.ui.lst.injection.String{app.ui.lst.injection.Value};
      coords    = app.ui.tbl.implant.UserData.working;
      switch app.ui.lst.mouse.UserData
        case {'Sandbox'}
        case {'Implant'}
          isok = app.Database.addCoords(implantid, coords);
        case {'Injections'}
          coords.SurgeryID(:)  = "";
          coords.CoordNotes(:) = "";
          isok = app.Database.addCoords(injid, coords);
        otherwise
          mouse = strtok(app.ui.lst.mouse.String{app.ui.lst.mouse.Value});
          isok  = app.Database.addCoords(mouse, coords);
      end
      
      if isok
        msgbox('Coords saved','Save');
        app.ui.btn.mlock.UserData = [];
        app.ui.btn.mlock.Value = 0;
        app.toggleUnlock();
      end
      
      close(pbar);      
    end
    
    function formatJSpinner(app, js, val, minval, maxval, step, dispformat, callback)
      js.Model  = javax.swing.SpinnerNumberModel(val, minval, maxval, step);
      js.Editor = javaObject('javax.swing.JSpinner$NumberEditor', js.JavaComponent, dispformat);
      js.StateChangedCallback = callback;
    end
    
    function img = loadicon(app, src)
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
    
  end
  
end