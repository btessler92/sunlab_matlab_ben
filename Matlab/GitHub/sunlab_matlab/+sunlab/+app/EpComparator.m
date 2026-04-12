classdef EpComparator < handle
  
  %% TODO
  %   - Refresh seizure button
  
  properties (Constant)
    VERSION = 'EpComparator v1.1.0, 2022.2.23';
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
    tdtdat;
    eplist = table();
    is_valid logical = false;
    error    string  = "";
  end
  
  methods
    function app = EpComparator(tdtdat, eptimes, eplabels, tdtdat_idx)
      
      if ~iscell(tdtdat)
        tdtdat = {tdtdat};
      end
      app.tdtdat = tdtdat;

      % Create eplist
      if ~exist('eptimes','var')
        if isfield(tdtdat{1}.epocs,'Brst')
          eptimes  = tdtdat{1}.epocs.Brst.onset;
          epmask   = eptimes >= tdtdat{1}.time_ranges(1) & eptimes <= tdtdat{1}.time_ranges(2);
          eplabels = arrayfun(@(x) sprintf('Ep%d: T%d',x,eptimes(x)), 1:numel(eptimes), 'UniformOutput', false);
          eptimes  = eptimes(epmask);
          eplabels = eplabels(epmask);
        else
          eptimes = 60 + (0:600:3600);
        end
      end
      if ~exist('eplabels','var')
        eplabels = arrayfun(@(x) sprintf('T%05d',round(x)), eptimes, 'UniformOutput', false);
      end      
      
      if ~exist('tdtdat_idx','var')
        tdtdat_idx = ones(numel(eptimes),1);
      end
      
      app.eplist = table();
      app.eplist.epstart = eptimes(:);
      app.eplist.eplabel = string(eplabels(:));
      app.eplist.tdtdat_idx = tdtdat_idx;
      epplots = cell(height(app.eplist),1);
      for pp = 1:height(app.eplist)
        epplots{pp} = sunlab.seizurego.EpPlotter(tdtdat{app.eplist.tdtdat_idx(pp)},app.eplist.epstart(pp),"timestamp");        
      end
      app.eplist.epplot = cat(1,epplots{:});
            
      app.initUI();
      app.fillUIEpochInfo();
      app.plotEpochs();
      app.ui.fig.Visible = 'on';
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
    
    function fillUIEpochInfo(app)
      for zz = 1:height(app.eplist)
        app.fillUIEpochInfo1(zz);
      end
    end
    
    function initUI(app)
      
      sunlabroot = which('sunlab.app.EpComparator');
      sunlabroot = fileparts(fileparts(sunlabroot));
      addpath(fullfile(sunlabroot,'icons'));
      
      ui = struct();
      ui.fig = figure('Name',app.VERSION, ...
        'Visible','off','NumberTitle','off','MenuBar','none','Toolbar','none',...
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
      ui.btn.show_pow = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'Power Lines', 'Value', 0, 'Callback', @app.hideshowAx, 'Tooltip', 'Show/Hide Power Lines', app.OFFBUTTON_STYLE{:});
      ui.btn.show_hfo = uicontrol  ('Parent', ui.lay.toprow1, 'Style', 'togglebutton', 'String', 'HFO',         'Value', 0, 'Callback', @app.hideshowAx, 'Tooltip', 'Show/Hide HFO',         app.OFFBUTTON_STYLE{:});
      ui.spc.toprow1b = uix.Empty  ('Parent', ui.lay.toprow1); 
      ui.lay.toprow1.Widths = [80 80 80 80 80 80 -1];      
      
      app.ui = ui;
    end
    
    function initUIPlots(app)
      ui = app.ui;

      epui = cell(height(app.eplist),1);
      for zz = 1:height(app.eplist)
        epui{zz} = struct();
        
        % Info        
        epui{zz}.epleft = uix.VBox ('Parent', ui.lay.mainplots, 'Spacing', 5, 'Padding', 0); 
        epui{zz}.eprow1 = uix.HBox ('Parent', epui{zz}.epleft,  'Spacing', 2, 'Padding', 0); 
        epui{zz}.eprs   = uicontrol('Parent', epui{zz}.eprow1,  'Style', 'Edit', 'String', app.eplist.eplabel(zz), 'Enable', 'inactive', 'FontWeight', 'bold');
%         epui{zz}.eprow2 = uix.HBox ('Parent', epui{zz}.epleft,  'Spacing', 2, 'Padding', 0); 
        epui{zz}.epinfo = uicontrol('Parent', epui{zz}.epleft,  'Style', 'text', 'String', app.eplist.eplabel(zz), ...
          'HorizontalAlignment', 'left', 'FontSize', 7); 
        
        epui{zz}.epleft.Heights = [22,-1];
        epui{zz}.xscale = 1;
        epui{zz}.xdirty = false;
      end 
        
      axeeg = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axeeg']), 1:height(app.eplist));
      axphm = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axphm']), 1:height(app.eplist));
      axpls = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axpls']), 1:height(app.eplist));
      axspc = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axspc']), 1:height(app.eplist));
      axpow = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axpow']), 1:height(app.eplist));
      axhfo = arrayfun(@(zz) app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axhfo']), 1:height(app.eplist));
      
%         % Plots
%         epui{zz}.axeeg = app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axeeg']);
%         epui{zz}.axphm = app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axphm']);
%         epui{zz}.axpls = app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axpls']);
%         epui{zz}.axspc = app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axspc']);
%         epui{zz}.axpow = app.initax(ui.lay.mainplots, 45, 5, 'Tag', [num2str(zz),'-axpow']);
%         epui{zz}.axhfo = app.initax(ui.lay.mainplots, 45, 5);        
%         
%         epui{zz}.xscale = 1;
%         epui{zz}.xdirty = false;
%         
%         % disable interactions
%         ax = [epui{zz}.axeeg epui{zz}.axphm epui{zz}.axpls epui{zz}.axspc epui{zz}.axpow epui{zz}.axhfo];
%         for aa = 1:numel(ax)
%           disableDefaultInteractivity(ax(aa));
%           axtoolbar(ax(aa),'Visible','off');
%         end                
%       end
      
      % rearrange component order
%       c = ui.lay.mainplots.Children;
%       c = reshape(c,[],height(app.eplist));
%       c = c';
%       ui.lay.mainplots.Children = c(:);
      ui.lay.mainplots.Heights = -ones(height(app.eplist),1);
      ui.lay.mainplots.Widths  = [110 -1 0 0 -1 0 0];
            
      ui.epplots = struct2table(cat(1, epui{:}));
      ui.epplots.axeeg = axeeg(:);
      ui.epplots.axphm = axphm(:);
      ui.epplots.axpls = axpls(:);
      ui.epplots.axspc = axspc(:);
      ui.epplots.axpow = axpow(:);
      ui.epplots.axhfo = axhfo(:);
      app.eplist.ui = ui.epplots;      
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
    
    function ax = initax(app, parent, leftpad, botpad, varargin)
      axpad = uix.Grid ('Parent', parent, 'Padding',  0, 'Spacing', 0);
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
      ax    = axes     ('Parent', axpad,  app.AXES_STYLE{:}, varargin{:});
      axpad.Widths  = [leftpad -1];
      axpad.Heights = [-1 botpad];      
    end    
            
    function plotEpochs(app)
      try      
        for zz = 1:height(app.eplist)
          app.plotEpoch1(zz);
        end        
        % this is triggering before all linkaxes commands are completed
        app.alignSegment();         
      catch E
        E.getReport()
        errordlg({'Problem plotting epochs.','Note the Matlab command prompt print-out and get Spencer.'}, ...
          'Error','modal');        
      end            
    end
    
    function updateAlignment(app, src, event)

      tag   = split(src.Parent.Tag,'-');
      epidx = str2double(tag{1});
      ax    = app.eplist.ui.(tag{2});
      
      % ignore callback from manually setting xlim
      if app.eplist.ui.xdirty(epidx)
        app.eplist.ui.xdirty(epidx) = false;
        return;
      end
            
      oldlim = event.OldLimits;
      newlim = event.NewLimits;
      xscale = diff(newlim) / diff(oldlim);
      xshift = (oldlim(1) - newlim(1)) / app.eplist.ui.xscale(epidx);
      
      for zz = 1:numel(ax)
        if zz ~= epidx
          oldx = ax(zz).XLim;
          newx = (oldx - xshift * app.eplist.ui.xscale(zz));
          newx = (newx - newx(1)) * xscale + newx(1);
          app.eplist.ui.xdirty(zz) = true;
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
      
      epidx = str2double(strtok(tag,'-'));
      if ~isnan(epidx) && epidx >= 1 && epidx <= height(app.eplist)
        haskey = app.eplist.epplot(epidx).processHotKey(tagobj, event);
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
        
    function setTimeMarker(app, src, event, ax, marker)
      curpt = get(ax,'CurrentPoint');
      app.ui.num.(marker).Value = curpt(1);
    end
    
    function setSpectroHz(app, src, event)
      val = str2double(app.ui.btn.hzspc.String);
      switch val
        case 400
          % switch to 80
          maxhz = 80;
        otherwise
          % switch to 400
          maxhz = 400;          
      end
      app.ui.btn.hzspc.String = num2str(maxhz);

      % Replot Spectrogram
      xl = xlim(app.ui.ax.spc);
      app.plotSpectro(maxhz);      
      enableDefaultInteractivity(app.ui.ax.spc);
      axtoolbar(app.ui.ax.spc,'default');
      app.ui.ax.spc.Interactions = [panInteraction zoomInteraction dataTipInteraction];       
      xlim(app.ui.ax.spc, xl);      
      app.updateTimeMarker();
    end
    
    function scfg = plotSpectro(app, ax, epplot, maxhz)
      chans = 1:min(4,size(epplot.data.streams.EEG.data,1));
      scfg = struct('chan',chans,'spwin__s',1,'spovl__pc',9/10*100,'movwin__s',1,'getnew',false, 'hotkeys', 'hgvc[]');
      scfg.maxhz = maxhz;
      H = epplot.plotSpectro(ax, scfg);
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
    
    function setPulsoLength(app, src, event)    
      val = str2double(app.ui.btn.mspls.String);
      switch val
        case 50
          % switch to 25
          sniplen = 25;
        otherwise
          % switch to 50
          sniplen = 50;
      end
      app.ui.btn.mspls.String = num2str(sniplen);
      
      % Replot pulsogram
      xl = xlim(app.ui.ax.pls);
      app.plotPulso(sniplen);      
      enableDefaultInteractivity(app.ui.ax.pls);
      axtoolbar(app.ui.ax.pls,'default');
      app.ui.ax.pls.Interactions = [panInteraction zoomInteraction dataTipInteraction];       
      xlim(app.ui.ax.pls, xl);    
      app.updateTimeMarker();
    end
    
    function plotPulso(app, ax, epplot, sniplen)            
      % Plot pulsogram
      if epplot.has_pulse
        chans = 1:min(4,size(epplot.data.streams.EEG.data,1));
        cfg = struct('chan',chans, 'sniplen__ms', sniplen, 'hotkeys', 'hgvc[]');
        H = epplot.plotPulso(ax, cfg);
      else
        cla(ax);
      end
    end
   
    function drawPulsoRef(app, src, evt)      
      % Update value label
      if src == app.ui.line.pls
        if ~isempty(app.ui.ax.pls.UserData)
          yy   = app.ui.line.pls.Position;
          yyms = find(app.ui.ax.pls.UserData.ch_offset <= yy(1,2), 1, 'last');
          yyms = app.ui.ax.pls.UserData.ch_offset(yyms);
          app.ui.btn.refpls.UserData = round(yy(1,2)-yyms);
          app.ui.btn.refpls.String   = num2str(app.ui.btn.refpls.UserData);
        end        
        
      % Draw new line
      elseif src == app.ui.mui.refpls
        if ~isempty(app.ui.line.pls)
          delete(app.ui.line.pls);
        end
        if ~isempty(app.ui.ax.pls.UserData)
          curpt = get(app.ui.ax.pls,'CurrentPoint');
          yy    = [curpt(1,2) curpt(1,2)];
          xl    = app.ui.ax.pls.UserData.pulsoplot.XData([1 end]);
          app.ui.line.pls = drawline(app.ui.ax.pls, ...
            'Position', [xl(:), yy(:)], 'LineWidth', 1, 'Color', [0.5 0.5 0.5], ...
            'InteractionsAllowed', 'translate');
          addlistener(app.ui.line.pls,'ROIMoved',@app.drawPulsoRef);
          app.ui.btn.refpls.Value  = 1;
          yyms = find(app.ui.ax.pls.UserData.ch_offset <= yy(1), 1, 'last');
          yyms = app.ui.ax.pls.UserData.ch_offset(yyms);
          app.ui.btn.refpls.UserData = round(yy(1)-yyms);
          app.ui.btn.refpls.String   = num2str(app.ui.btn.refpls.UserData);
        end
      
      % Toggle line visibility
      elseif src == app.ui.btn.refpls
        if ~isempty(app.ui.line.pls)
          if app.ui.btn.refpls.Value
            app.ui.line.pls.Visible = 'on';
            app.ui.btn.refpls.String = num2str(app.ui.btn.refpls.UserData);
          else
            app.ui.line.pls.Visible  = 'off';
            app.ui.btn.refpls.String = '--';
          end
        end
      end     
    end
    
    function drawSpectroRef(app, src, evt)
      
      % Update value label
      if src == app.ui.line.spc
        if ~isempty(app.ui.ax.spc.UserData)
          yy   = app.ui.line.spc.Position;
          yyms = find(app.ui.ax.spc.UserData.ch_offset <= yy(1,2), 1, 'last');
          yyms = app.ui.ax.spc.UserData.ch_offset(yyms);
          app.ui.btn.refspc.UserData = round(yy(1,2)-yyms);
          app.ui.btn.refspc.String   = num2str(app.ui.btn.refspc.UserData);
        end        
        
      % Draw new line
      elseif src == app.ui.mui.refspc
        if ~isempty(app.ui.line.spc)
          delete(app.ui.line.spc);
        end
        if ~isempty(app.ui.ax.spc.UserData)
          curpt = get(app.ui.ax.spc,'CurrentPoint');
          yy    = [curpt(1,2) curpt(1,2)];
          xl    = app.ui.ax.spc.UserData.spectroplot.XData([1 end]);
          app.ui.line.spc = drawline(app.ui.ax.spc, ...
            'Position', [xl(:), yy(:)], 'LineWidth', 1, 'Color', [0.5 0.5 0.5], ...
            'InteractionsAllowed', 'translate');
          addlistener(app.ui.line.spc,'ROIMoved',@app.drawSpectroRef);
          app.ui.btn.refspc.Value  = 1;
          yyms = find(app.ui.ax.spc.UserData.ch_offset <= yy(1), 1, 'last');
          yyms = app.ui.ax.spc.UserData.ch_offset(yyms);
          app.ui.btn.refspc.UserData = round(yy(1)-yyms);
          app.ui.btn.refspc.String   = num2str(app.ui.btn.refspc.UserData);
        end
      
      % Toggle line visibility
      elseif src == app.ui.btn.refspc
        if ~isempty(app.ui.line.spc)
          if app.ui.btn.refspc.Value
            app.ui.line.spc.Visible = 'on';
            app.ui.btn.refspc.String = num2str(app.ui.btn.refspc.UserData);
          else
            app.ui.line.spc.Visible  = 'off';
            app.ui.btn.refspc.String = '--';
          end
        end
      end
    end
    
    function alignSegment(app)
      DEFWINDOW = [-10 50];
      for zz = 1:height(app.eplist)
        xmark = app.eplist.epstart(zz);                
        xl   = DEFWINDOW + xmark;
        epui = app.eplist.ui(zz,:);
        epui.axeeg.XLim = xl;
        epui.axeeg.XAxis.LimitsChangedFcn = @app.updateAlignment;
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
        case {app.ui.btn.show_pow, 'PowerLines'}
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
    
    
    function fillUIEpochInfo1(app, epidx)
      % Recording, mouse, timestamp
      infostr        = {};
      infostr{end+1} = app.tdtdat{1}.info.blockname;
      infostr{end+1} = app.tdtdat{1}.info.mouse;
      infostr{end+1} = sprintf('T%05d',round(app.eplist.epstart(epidx)));
      app.eplist.ui.epinfo(epidx).String = infostr;
      
      
%       szdat      = app.eplist.szdat{szidx};
%       szinfo     = split(szdat.SeizureID,'_');
%       dbinfo     = app.db.grandsztable(app.db.grandsztable.SeizureID == szdat.SeizureID,:);
%       infostr    = {};
%       infostr{end+1} = sprintf('%s  [%s]', dbinfo.Mouse, dbinfo.ExpGroup);
%       infostr{end+1} = sprintf('%s  [%s]', szinfo{end-1}, dbinfo.ExpProtocol);
%       if isfieldT(szdat,'Epoch')
%         infostr{end+1} = ['[Ep',num2str(szdat.Epoch),'] ',szinfo{end}];
%       else
%         infostr{end+1} = szinfo{end};
%       end
%       app.eplist.ui.szinfo(szidx).String = infostr;
%       app.eplist.ui.szrs(szidx).String   = ['R',num2str(szdat.RacineScore)];           
%       app.eplist.ui.sztype(szidx).String = szdat.SeizureType;      
%             
%       % Set up scorer tag drop-down
%       app.eplist.ui.sztag(szidx).String = szdat.szviewerapp.ScoreBoard.Tag;
%       app.eplist.ui.sztag(szidx).Value  = find(szdat.szviewerapp.ScoreBoard.Tag == "_DBTABLE");              
    end
    
    function plotEpoch1(app, epidx)

      epplot = app.eplist.epplot(epidx);
      epui   = app.eplist.ui(epidx,:);
      chans  = 1:min(4,size(epplot.data.streams.EEG.data,1));

      epplot.plotEEG(epui.axeeg, struct('chan',chans,'hotkeys','hgvc[]'));
      epplot.hideEEG(epui.axeeg, 'raweeg');

      if any(epplot.has_gcamp) || any(epplot.has_rcamp)
        epplot.plotPhotometry(epui.axphm, "all", struct('hotkeys','hgvc[]'));
        app.hideshowAx('Photometry', 1);
      end
      
      % plot pulsogram
      if epplot.has_pulse
        app.plotPulso(epui.axpls, epplot, 50);
        app.hideshowAx('Pulsogram', 1);
      else
        app.hideshowAx('PowerLines', 1);
      end

      % plot spectrogram
      scfg = app.plotSpectro(epui.axspc, epplot, 400);

      % plot power signal
%       epplot.plotPowerLines(epui.axpow, scfg);
%       epplot.anchorPowerLines(epui.axpow, app.eplist.epstart(epidx));

      % Plot HFO
%       hcfg = struct('binsz__s', 0.5, 'seizurerange__s', epdat.cfg.seizurerange__sec);
%       epplot.plotHFOHist(epui.axhfo, hcfg);

      % line up axis
      ax = [epui.axeeg epui.axphm epui.axpls epui.axspc epui.axpow epui.axhfo];
      for aa = 1:numel(ax)
        enableDefaultInteractivity(ax(aa));
        ax(aa).Interactions = [panInteraction zoomInteraction];       
        axtoolbar(ax(aa),'Visible','off');
      end
      linkaxes(ax,'x');
      xlim(epui.axeeg, app.eplist.epstart(epidx) + [-10 50]);      
      drawnow();
        
    end
    
    
  end
  
  
end