classdef PhDemodulator < handle
  
  properties (Constant)
    VERSION = 'PhDemodulator v1.1.1, 2025.7.13';
    FIGSIZE = [1000 600];
    
    AXES_STYLE = {'ActivePositionProperty', 'position', 'FontSize', 8};     
  end
  
  properties (SetAccess=protected)
    tdtmat;
    matsrc;
    ui;
    cmap;
    phsrc_lines;
    phsrc_interp = struct();
  end
  
  methods
    
    function app = PhDemodulator(matsrc, tdtmat)

      app.setDefaultCMAP();
      app.initUI();      
            
      if nargin > 0
        app.matsrc = matsrc;
        if nargin > 1
          app.tdtmat = tdtmat;
        else
          app.tdtmat = load(matsrc);
        end
      end
      
      app.fillUIRecordingInfo();      
    end

    function fillUIRecordingInfo(app)
      if isempty(app.tdtmat), return; end
      
      [matpath, matfile] = fileparts(app.matsrc);
      app.ui.lbl.matname.String   = matfile;
      app.ui.lbl.tdtfolder.String = matpath;
      app.ui.lbl.protocol.String  = app.tdtmat.info.Experiment;
      
      % Extract photometry info
      phtable = sunlab.mufix.guessPhMap(app.tdtmat);
      phtable.Select(:)    = true;
      phtable.Color        = repmat([0.5 0.5 0.5], height(phtable), 1);
      phtable.ColorText(:) = {' '};
      phtable.Plots(:)     = {{}};
      
      phtable_ = phtable(:,{'ColorText','Select','StoreName','SourceStore','Channel','SeqID'});
      phtable_.StoreName   = cellstr(phtable_.StoreName);
      phtable_.SourceStore = cellstr(phtable_.SourceStore);
      phtable_.Channel     = cellstr(num2str(phtable_.Channel));
      phtable_.SeqID       = cellstr(num2str(phtable_.SeqID));
      phtable_.Freq        = cellstr(num2str(phtable.Freq__Hz));
      app.ui.tbl.phtable.Data = table2cell(phtable_);
      
      for ii = 1:size(phtable,1)
        if isfield(app.cmap, phtable.StoreName{ii})
          phtable.Color(ii,:) = app.cmap.(phtable.StoreName{ii});
        end
        cint = round(255*phtable.Color(ii,:));
        app.ui.tbl.phtable.Data{ii,1} = ...
          sprintf('<html><body bgcolor=%02x%02x%02x><pre> </pre></body></html>', ...
            cint(1), cint(2), cint(3));
      end
      app.ui.tbl.phtable.UserData = phtable;
          
      % update pre-post stim period
      interpulse = 1000*median(diff(app.tdtmat.epocs.Pls_.onset));
      pulsetime  = 1000*max(app.tdtmat.epocs.Pls_.offset-app.tdtmat.epocs.Pls_.onset);
      gracetime  = app.ui.num.pgrace.Value;
      minF       = min(phtable.Freq__Hz);
      pp_time    = min(2500/minF, interpulse-pulsetime-gracetime-1); % 1 ms more grace
      pp_time    = floor(pp_time); 
      app.ui.num.fitpre .Value = pp_time;
      app.ui.num.fitpost.Value = pp_time;

      % Plot photometry data
      app.plotPhotometry();
      app.plotPhotometrySource();
      
    end
    
    function initUI(app)
      
%       sunlabroot = which('sunlab.app.SzPhotomizer');
%       sunlabroot = fileparts(fileparts(sunlabroot));
%       addpath(fullfile(sunlabroot,'icons'));
      
      ui = struct();
      ui.fig = figure('Name',app.VERSION, ...
        'NumberTitle','off','MenuBar','none','Toolbar','none');
      ui.fig.Position(2)   = 50;
      ui.fig.Position(3:4) = app.FIGSIZE;
      brush(ui.fig,'off')
            
      % Main layout
      warning off
      ui.lay.main        = uix.HBoxFlex ('Parent', ui.fig,      'Padding', 10, 'Spacing', 15);
      ui.lay.mainleft    = uix.VBox     ('Parent', ui.lay.main, 'Padding',  0, 'Spacing',  5);
      ui.lay.mainplots   = uix.VBoxFlex ('Parent', ui.lay.main, 'Padding',  0, 'Spacing', 15);
      ui.lay.main.Widths = [300, -1];
      
      app.ui = ui;
      app.initUILeft();
      app.initUISettings();
      app.initUIPlots();
      
      warning on;
    end    
    
    function initUILeft(app)
      ui = app.ui;
      
      ui.lbl.matname   = uicontrol('Parent', ui.lay.mainleft, 'Style', 'edit', 'String', 'MAT file name', 'Enable', 'inactive', 'BackgroundColor', 'k', 'ForegroundColor', 'w', 'FontSize', 10, 'FontWeight', 'bold');
      ui.lbl.tdtfolder = uicontrol('Parent', ui.lay.mainleft, 'Style', 'edit', 'String', 'BLKName', 'Enable', 'inactive');
      ui.lbl.protocol  = uicontrol('Parent', ui.lay.mainleft, 'Style', 'edit', 'String', 'Protocol', 'Enable', 'inactive');
                         uix.Empty('Parent', ui.lay.mainleft);
      ui.lbl.seqid     = uicontrol('Parent', ui.lay.mainleft, 'Style', 'text', 'String', 'SeqID is the vertical order on recording sheet.', 'FontSize', 7);
      ui.tbl.phtable   = uitable  ('Parent', ui.lay.mainleft); % 'CellEditCallback', @app.processSzTable, 'CellSelectionCallback', @app.storeSelectedSz);
      ui.pan.dmodcfg   = uix.Panel('Parent', ui.lay.mainleft, 'Title', 'Settings');
      ui.btn.demod     = uicontrol('Parent', ui.lay.mainleft, 'Style', 'pushbutton', 'String', 'Demodulate',  'BackgroundColor', [1 0.7 0.7], 'FontSize', 12, 'FontWeight', 'bold', 'Callback', @app.demodulate);
      ui.lay.buttons   = uix.HBox ('Parent', ui.lay.mainleft, 'Spacing', 5);
      ui.lay.mainleft.Heights = [25 22 22 10 12 -1 200,60,40];

      ui.btn.revert    = uicontrol('Parent', ui.lay.buttons, 'Style', 'pushbutton', 'String', 'Revert', 'Callback', @app.revertdata);
      ui.btn.save      = uicontrol('Parent', ui.lay.buttons, 'Style', 'pushbutton', 'String', 'Save Output', 'Enable', 'off', 'BackgroundColor', [0.7 1 0.7], 'FontSize', 12, 'FontWeight', 'bold', 'Callback', @app.saveoutput);
      ui.lay.buttons.Widths = [80 -1];
      
      ui.tbl.phtable.ColumnName  = {' ',' ','Store','Source','Ch','SeqID','Freq'};
      ui.tbl.phtable.ColumnWidth = {7, 30, 50, 60, 45, 45, 45};
      ui.tbl.phtable.ColumnEditable = [false, true, false, true, true, true, false];
      ui.tbl.phtable.ColumnFormat   = {'char', 'logical', 'char', {'Fi1r','Fi2r'}, {'1' '2'}, {'1' '2' '3'}};
      ui.tbl.phtable.RowName     = {};
      ui.tbl.phtable.Data        = { ...
        ' '   false   'GCa1'      'Fi1r'        '1'         '1'     'NaN';
        ' '   false   'IGa1'      'Fi1r'        '1'         '2'     'NaN';
        ' '   false   'GCa2'      'Fi2r'        '1'         '2'     'NaN';
        ' '   false   'IGa2'      'Fi2r'        '1'         '3'     'NaN';
        ' '   false   'RCa2'      'Fi2r'        '2'         '1'     'NaN';
        ' '   false   'IRa2'      'Fi2r'        '2'         '3'     'NaN';
      };

      app.ui = ui;
    end
    
    function initUISettings(app)
      ui = app.ui;
      
      ui.lay.dmodcfg0 = uix.VBox('Parent', ui.pan.dmodcfg, 'Padding', 5, 'Spacing', 3);
      ui.lay.dmodcfg  = uix.Grid('Parent', ui.lay.dmodcfg0, 'Spacing', 3);
      ui.lay.dmodcfg2 = uix.HBox('Parent', ui.lay.dmodcfg0, 'Spacing', 3);
      ui.lay.dmodcfg0.Heights = [147, 22];
      
      % Col 1
      ui.lbl.interp   = uicontrol('Parent', ui.lay.dmodcfg, 'style', 'text', 'String', 'Interpolate crosstalk:', 'HorizontalAlignment', 'right');
      ui.lbl.fitpre   = uicontrol('Parent', ui.lay.dmodcfg, 'style', 'text', 'String', 'Pre-pulse fit (ms):',    'HorizontalAlignment', 'right');
      ui.lbl.pgrace   = uicontrol('Parent', ui.lay.dmodcfg, 'style', 'text', 'String', 'Post-pulse snip (ms):',  'HorizontalAlignment', 'right');
      ui.lbl.lpfreq   = uicontrol('Parent', ui.lay.dmodcfg, 'style', 'text', 'String', 'Low-pass cut-off (Hz):', 'HorizontalAlignment', 'right');
      ui.lbl.tshift   = uicontrol('Parent', ui.lay.dmodcfg, 'style', 'text', 'String', 'Time adjustment (ms):',  'HorizontalAlignment', 'right');
      ui.lbl.plotlvl  = uicontrol('Parent', ui.lay.dmodcfg, 'style', 'text', 'String', 'In-process plot level:', 'HorizontalAlignment', 'right');

      % Col 2
      ui.chk.interp   = uicontrol  ('Parent', ui.lay.dmodcfg, 'Style', 'checkbox', 'Value', 1);
      ui.num.fitpre   = uicomponent('Parent', ui.lay.dmodcfg, 'Style', 'JSpinner');
      ui.num.pgrace   = uicomponent('Parent', ui.lay.dmodcfg, 'Style', 'JSpinner');
      ui.num.lpfreq   = uicomponent('Parent', ui.lay.dmodcfg, 'Style', 'JSpinner');
      ui.num.tshift   = uicomponent('Parent', ui.lay.dmodcfg, 'Style', 'JSpinner');
      ui.lst.plotlvl  = uicontrol  ('Parent', ui.lay.dmodcfg, 'style', 'popupmenu', 'String', {'0','1','2','3','4'}, 'Value', 1);
      
      % Col 3
                        uix.Empty('Parent', ui.lay.dmodcfg);
      ui.lbl.fitpost  = uicontrol('Parent', ui.lay.dmodcfg, 'style', 'text', 'String', 'Post:',  'HorizontalAlignment', 'right');
                        uix.Empty('Parent', ui.lay.dmodcfg);
      ui.lbl.lporder  = uicontrol('Parent', ui.lay.dmodcfg, 'style', 'text', 'String', 'Order:', 'HorizontalAlignment', 'right');
                        uix.Empty('Parent', ui.lay.dmodcfg);
                        uix.Empty('Parent', ui.lay.dmodcfg);
      % Col 4
                        uix.Empty('Parent', ui.lay.dmodcfg);
      ui.num.fitpost  = uicomponent('Parent', ui.lay.dmodcfg, 'Style', 'JSpinner');
                        uix.Empty  ('Parent', ui.lay.dmodcfg);
      ui.num.lporder  = uicomponent('Parent', ui.lay.dmodcfg, 'Style', 'JSpinner');
                        uix.Empty  ('Parent', ui.lay.dmodcfg);
                        uix.Empty  ('Parent', ui.lay.dmodcfg);      
      
      % Last row
      ui.lbl.saveorg  = uicontrol('Parent', ui.lay.dmodcfg2, 'style', 'text',     'String', 'Save original data:',    'HorizontalAlignment', 'right');
      ui.chk.saveorg  = uicontrol('Parent', ui.lay.dmodcfg2, 'Style', 'checkbox', 'String', 'as orgdata',  'Value', 1);
      ui.chk.backup   = uicontrol('Parent', ui.lay.dmodcfg2, 'Style', 'checkbox', 'String', 'as _org.mat', 'Value', 0);
      
      app.formatJSpinner(ui.num.fitpre,   12,    0, Inf, 1,   '0', {});
      app.formatJSpinner(ui.num.fitpost,  12,    0, Inf, 1,   '0', {});
      app.formatJSpinner(ui.num.pgrace,    4,    0, Inf, 1,   '0', {});
      app.formatJSpinner(ui.num.lpfreq,    3, 0.01, Inf, 1, '0.0', {});
      app.formatJSpinner(ui.num.lporder,   8,    0, Inf, 1,   '0', {});
      app.formatJSpinner(ui.num.tshift,    0, -Inf, Inf, 1, '0.0', {});
      
      ui.lay.dmodcfg.Widths  = [115 -1 36 -1];
      ui.lay.dmodcfg.Heights = 22*ones(6,1);
      ui.lay.dmodcfg2.Widths = [115 85 -1];      

      app.ui = ui;
    end
    
    function initUIPlots(app)
      ui = app.ui;
      
      ui.lay.phdat  = uix.HBox('Parent', ui.lay.mainplots, 'Spacing', 10);      
      ui.lay.phsrc  = uix.HBox('Parent', ui.lay.mainplots, 'Spacing', 10);      
      ui.lay.mainplots.Heights = [-1 -1];
      
      % Initiate plots
      ui.ax.phdat   = app.initax(ui.lay.phdat, 45, 10, 15);
      ui.ax.phsrc   = app.initax(ui.lay.phsrc, 45,  5, 30);
      
      ylabel(ui.ax.phdat, 'Demodulated Photometry (mV)');
      ylabel(ui.ax.phsrc, 'Photosensor Sensor (V)');
      xlabel(ui.ax.phsrc, 'time (s)');
      
      % re-enable interactions
      enableDefaultInteractivity(ui.ax.phdat);
      enableDefaultInteractivity(ui.ax.phsrc);
      axtoolbar(ui.ax.phdat,'default');
      axtoolbar(ui.ax.phsrc,'default');
      ui.ax.phdat.Interactions  = [panInteraction zoomInteraction dataTipInteraction];       
      ui.ax.phsrc.Interactions  = [panInteraction zoomInteraction dataTipInteraction];       
      
      % Buttons
      ui.lay.phdatB = uix.VBox('Parent', ui.lay.phdat);
      ui.lay.phsrcB = uix.VBox('Parent', ui.lay.phsrc);
      ui.lay.phdat.Widths = [-1 50];
      ui.lay.phsrc.Widths = [-1 50]; 
      
      for ii = 1:20
        ui.btn.phdat(ii) = uicontrol('Parent', ui.lay.phdatB, 'Style', 'pushbutton', ...
          'UserData', 0, 'Callback', @(~,~) app.togglePhSignal(ii));
      end
      ui.lay.phdatB.Heights = 22*ones(20,1);
      
      PHSRC = {'Fi1r:ch1','Fi1r:ch2','Fi2r:ch1','Fi2r:ch2'};
      for ii = 1:numel(PHSRC)
        ui.btn.phsrc(ii) = uicontrol('Parent', ui.lay.phsrcB, 'Style', 'pushbutton', ...
          'String', PHSRC{ii}, 'UserData', 0, 'Callback', @(~,~) app.togglePhSource(PHSRC{ii}));
      end
      ui.lay.phsrcB.Heights = 22*ones(4,1);
      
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
      if isempty(app.tdtmat), return; end
      
      phtable = app.ui.tbl.phtable.UserData;
      tmin  = 0;
      tmax  = 0;
      cla(app.ui.ax.phdat);
      hold(app.ui.ax.phdat,'on');
      for pp = 1:height(phtable)        
        phdat_ = app.tdtmat.streams.(phtable.StoreName{pp});
        phtt   = (0:size(phdat_.data,2)-1) / phdat_.fs;
        
        % Original data
        h2 = [];
        if isfield(phdat_,'orgdata')
          phttorg = (0:size(phdat_.orgdata,2)-1) / phdat_.fs;
          h2 = plot(app.ui.ax.phdat,   phttorg, phdat_.orgdata(1,:), 'Color', phtable.Color(pp,:).^(1/5));
        end
        
        % Demodulated data
        h1 = plot(app.ui.ax.phdat, phtt, phdat_.data(1,:), 'Color', phtable.Color(pp,:));        
        app.ui.tbl.phtable.UserData.Plots{pp} = [h1 h2];
        
        % Toggle button
        app.ui.btn.phdat(pp).String = phtable.StoreName{pp};
        app.ui.btn.phdat(pp).BackgroundColor = phtable.Color(pp,:);
        app.ui.btn.phdat(pp).ForegroundColor = 'k';
        app.ui.btn.phdat(pp).Visible  = 'on';
        app.ui.btn.phdat(pp).UserData = 0;  % state
        
        tmax = max(tmax, phtt(end));
        tmin = min(tmin, phtt(1));
      end
      linkaxes([app.ui.ax.phdat app.ui.ax.phsrc], 'x');
      xlim(app.ui.ax.phdat, [tmin tmax]);
      
      for pp = (height(phtable)+1):20
        app.ui.btn.phdat(pp).Visible = 'off';
      end
    end
    

    function plotPhotometrySource(app)
      if isempty(app.tdtmat), return; end
       
      cla(app.ui.ax.phsrc);
      hold(app.ui.ax.phsrc,'on');
      PHSRC = {'Fi1r','Fi2r'};
      h = nan(2,2,2);
      for ii = 1:numel(PHSRC)
        if isfield(app.tdtmat.streams, PHSRC{ii})
          phdat_  = app.tdtmat.streams.(PHSRC{ii});
          phtt    = (0:size(phdat_.data,2)-1) / phdat_.fs;
          h(ii,1,1) = plot(app.ui.ax.phsrc, phtt, phdat_.data(1,:), 'Color', app.cmap.([PHSRC{ii},'1']));
          if isfield(app.phsrc_interp,PHSRC{ii}) && ~isempty(app.phsrc_interp.(PHSRC{ii}){1})
            h(ii,1,2) = plot(app.ui.ax.phsrc, phtt, app.phsrc_interp.(PHSRC{ii}){1}, 'Color', app.cmap.([PHSRC{ii},'1']).^3);
          end

          if size(phdat_.data,1) == 2
            h(ii,2,1) = plot(app.ui.ax.phsrc, phtt, phdat_.data(2,:), 'Color', app.cmap.([PHSRC{ii},'2']));
            if isfield(app.phsrc_interp,PHSRC{ii}) && numel(app.phsrc_interp.(PHSRC{ii})) >=2 && ~isempty(app.phsrc_interp.(PHSRC{ii}){2})
              h(ii,2,2) = plot(app.ui.ax.phsrc, phtt, app.phsrc_interp.(PHSRC{ii}){2}, 'Color', app.cmap.([PHSRC{ii},'2']).^3);
            end
          end
        end

        % Toggle button
        bidx = 2*(ii-1);
        app.ui.btn.phsrc(1+bidx).BackgroundColor = app.cmap.([PHSRC{ii},'1']);
        app.ui.btn.phsrc(2+bidx).BackgroundColor = app.cmap.([PHSRC{ii},'2']);
        app.ui.btn.phsrc(1+bidx).ForegroundColor = 'k';
        app.ui.btn.phsrc(2+bidx).ForegroundColor = 'k';
        app.ui.btn.phsrc(1+bidx).UserData        = 0;  % state
        app.ui.btn.phsrc(2+bidx).UserData        = 0;  % state
      end      
      app.phsrc_lines = h;
    end
    
    function setDefaultCMAP(app)
      app.cmap.lines = lines(20);
      
      cppoly  = panpolybi(7);
      app.cmap.GCa1 = cppoly(3,:);
      app.cmap.RCa1 = app.cmap.lines(2,:) .^ 0.5;
      app.cmap.GCa2 = cppoly(4,:);
      app.cmap.RCa2 = cppoly(2,:);
      app.cmap.IGa1 = cppoly(7,:) .^ 0.5;
      app.cmap.IGa2 = app.cmap.lines(4,:) .^ 0.5;
      app.cmap.IRa1 = cppoly(6,:) .^ 0.5;
      app.cmap.IRa2 = cppoly(1,:) .^ 0.5;
      app.cmap.Isb1 = cppoly(7,:) .^ 0.5;

      app.cmap.Fi1r1 = cppoly(3,:);
      app.cmap.Fi1r2 = app.cmap.lines(2,:) .^ 0.5;
      app.cmap.Fi2r1 = cppoly(4,:);
      app.cmap.Fi2r2 = cppoly(2,:);
      
    end
   
    function demodulate(app,~,~)
      if isempty(app.tdtmat), return; end
      
      % Construct PHMAP
      phmap = app.ui.tbl.phtable.Data(:,2:end);
      phmap = cell2table(phmap,'VariableNames',{'Select','StoreName','SourceStore','Channel','SeqID','Freq'});      
      phmap.StoreName   = string(phmap.StoreName);
      phmap.SourceStore = string(phmap.SourceStore);
      phmap.Channel     = str2double(phmap.Channel);
      phmap.SeqID       = str2double(phmap.SeqID);
      
      % Update UserData
      phtable = app.ui.tbl.phtable.UserData;
      phtable.SourceStore = cellstr(phmap.SourceStore);
      phtable.Channel = phmap.Channel;
      phtable.SeqID   = phmap.SeqID;
                
      % Set up config
      cfg = struct();
      cfg.crop_pre__sec       = app.ui.num.fitpre.Value  /1000;
      cfg.crop_post__sec      = app.ui.num.fitpost.Value /1000;
      cfg.poststim_grace__sec = app.ui.num.pgrace.Value  /1000;
      cfg.lowpass_cutoff__Hz  = app.ui.num.lpfreq.Value;
      cfg.lowpass_order       = app.ui.num.lporder.Value;
      cfg.dmod_shift__sec     = app.ui.num.tshift.Value  /1000;
      cfg.plot                = app.ui.lst.plotlvl.Value - 1;

      if app.ui.chk.interp.Value
        cfg.xtalk_method      = "mufix";
      else
        cfg.xtalk_method      = "none";
      end
      
      % demodulate
      phmap = phmap(phmap.Select,:);
      if isempty(phmap)
        msgbox('Please select photometry signal to demodulate','Error','Error','Modal');
        return; 
      end      
      pd = waitbar(0.1,'Re-demodulating selected signals ...','WindowStyle','modal');
      [app.tdtmat, cfgout, dmod] = sunlab.mufix.rmCrosstalk_tdtmat(app.tdtmat, phmap, cfg);
      waitbar(0.8,pd,'Updating plots ...');

      % Extract interpolated source sig
      app.phsrc_interp = struct();
      for ii = 1:numel(dmod)
        if isfield(dmod{ii},'interpdat')
          app.phsrc_interp.(dmod{ii}.SourceStore){dmod{ii}.Channel} = dmod{ii}.interpdat;
        end
      end      
      
      % replot data
      app.plotPhotometry();
      app.plotPhotometrySource();
      
      app.ui.btn.save.Enable = 'on';
      close(pd);
    end
    
    function saveoutput(app,~,~)
      if isempty(app.tdtmat), return; end
      
      % Confirmation
      fname0 = fullfile(app.ui.lbl.tdtfolder.String, [app.ui.lbl.matname.String,'.mat']);
      resp   = questdlg(sprintf('Save output to "%s"?',fname0), 'Save Output', 'Yes','Select File','Cancel','Yes');
      if strcmp(resp,'Cancel'), return; end
      
      % Custom file
      if strcmp(resp,'Select File')        
        [fname, fpath] = uiputfile('*.mat', 'Save Output', fname0);
        if fname(1) == 0, return; end
        fname = fullfile(fpath,fname);
      else
        fname = fname0;
      end
      
      % Save backup
      if app.ui.chk.backup.Value
        destfile = [fname0(1:end-4),'_org.mat'];
        if exist(destfile,'file')
          resp = questdlg(sprintf('Overwrite Backup file "%s"?',destfile), 'Save Backup', 'Yes','Select File','No','Yes');
          if strcmp(resp,'No'), destfile = []; end
          if strcmp(resp,'Select File')        
            [destfile, destpath] = uiputfile('*.mat', 'Save Backup', destfile);
            if destfile(1) == 0, return; end
            destfile = fullfile(destpath,destname);
          end        
        end
        if ~isempty(destfile)
          movefile(fname0,destfile,'f');
        end
      end
      
      % Save orgdata
      wb = waitbar(0,sprintf('Saving "%s" ...', fname));
      tdtmat = app.tdtmat;
      tdtmat.phtable = app.ui.tbl.phtable.UserData(:,{'StoreName','SourceStore','Channel','SeqID'});
      if ~app.ui.chk.saveorg.Value
        phdat = app.ui.tbl.phtable.Data(:,3);
        for ii = 1:numel(phdat)
          if isfield(tdtmat.streams.(phdat{ii}),'orgdata')
            tdtmat.streams.(phdat{ii}) = rmfield(tdtmat.streams.(phdat{ii}),'orgdata');
          end
        end
      end
      save(fname, '-v7.3', '-struct', 'tdtmat');
      app.ui.btn.save.Enable = 'off';
      waitbar(1, wb);
      close(wb);
      
    end
   
    function revertdata(app, ~, ~)
      if isempty(app.tdtmat), return; end
      
      % Confirmation
      resp   = questdlg('Revert back to TDT demodulated values?', 'Revert', 'Yes','Cancel','Yes');
      if strcmp(resp,'Cancel'), return; end
      
      phdat = app.ui.tbl.phtable.Data(:,3);
      for ii = 1:numel(phdat)
        if isfield(app.tdtmat.streams.(phdat{ii}),'orgdata')
          app.tdtmat.streams.(phdat{ii}).data = app.tdtmat.streams.(phdat{ii}).orgdata;
          app.tdtmat.streams.(phdat{ii}) = rmfield(app.tdtmat.streams.(phdat{ii}),'orgdata');
        end
      end
      
      % Replot
      app.plotPhotometry();
      app.ui.btn.save.Enable = 'on';
    end
    
    function formatJSpinner(app, js, val, minval, maxval, step, dispformat, callback)
      js.Model  = javax.swing.SpinnerNumberModel(val, minval, maxval, step);
      js.Editor = javaObject('javax.swing.JSpinner$NumberEditor', js.JavaComponent, dispformat);
      js.StateChangedCallback = callback;
    end
    
    function togglePhSignal(app,index)
      % Hide/show lines
      hlines = app.ui.tbl.phtable.UserData.Plots{index};
      btn = app.ui.btn.phdat(index);
      currmode = btn.UserData;
      switch currmode
        case 0   % highlight orgdata
          if numel(hlines) > 1
            set(hlines(2), 'UserData', get(hlines(2),'Color'));
            set(hlines(2), 'Color', 'k');
            btn.ForegroundColor = btn.BackgroundColor;
            btn.BackgroundColor = 'k';
            btn.UserData        = 1;
          else
            set(hlines, 'Visible', 'off');
            btn.ForegroundColor = btn.BackgroundColor;
            btn.BackgroundColor = [0.94 0.94 0.94];
            btn.UserData        = 2;
          end
        case 1   % hide
          set(hlines, 'Visible', 'off');
          btn.BackgroundColor = [0.94 0.94 0.94];
          btn.UserData        = 2;
        case 2   % show
          if numel(hlines) > 1
            set(hlines(2), 'Color', get(hlines(2),'UserData'));
          end
          set(hlines, 'Visible', 'on');
          btn.BackgroundColor = btn.ForegroundColor;
          btn.ForegroundColor = 'k';
          btn.UserData        = 0;
      end     
      
    end
    
    function togglePhSource(app,label)
      if isempty(app.phsrc_lines), return; end
      
      % Identify source
      btn   = [];
      hline = [];
      switch label
        case {'Fi1r:ch1'}
          hline = app.phsrc_lines(1,1,:);
          btn   = app.ui.btn.phsrc(1);
        case {'Fi1r:ch2'}
          hline = app.phsrc_lines(1,2,:);
          btn   = app.ui.btn.phsrc(2);
        case {'Fi2r:ch1'}
          hline = app.phsrc_lines(2,1,:);
          btn   = app.ui.btn.phsrc(3);
        case {'Fi2r:ch2'}
          hline = app.phsrc_lines(2,2,:);
          btn   = app.ui.btn.phsrc(4);
      end
      hline = hline(~isnan(hline));
      
      % Hide/show line
      currmode = btn.UserData;
      switch currmode
        case 0   % hide
          set(hline, 'Visible', 'off');
          btn.ForegroundColor = btn.BackgroundColor;
          btn.BackgroundColor = [0.94 0.94 0.94];
          btn.UserData        = 1;
        case 1   % show
          set(hline, 'Visible', 'on');
          btn.BackgroundColor = btn.ForegroundColor;
          btn.ForegroundColor = 'k';
          btn.UserData        = 0;
      end      
      
    end
    
  end
  
end