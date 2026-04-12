classdef SzViewer < handle
  
  properties (Constant)
    VERSION = 'SzViewer v5.8.4, 2022.11.21';
    FIGSIZE = [1100 600];
    BGCOLOR = [0.94 0.94 0.94];
    SZTYPELIST      = {'Unclassified','HYP','HYP-d','LVF','HYP-LVF','FSO', ...
                       'KA-IIS','KA-LVF-Burst',...
                       'Unclear','Unknown','No-seizure'};
    SZENDLIST       = {'-','abrupt','elongated','foxtail','unclear'};
    LABEL_STYLE     = {'FontSize', 9, 'FontWeight', 'bold', 'HorizontalAlignment', 'right'};
    AXES_STYLE      = {'ActivePositionProperty', 'position', 'FontSize', 8}; 
    TOGGLED_STYLE   = {'Value', 1, 'FontWeight', 'bold',   'FontAngle', 'italic', 'BackgroundColor', [0.7 0.7 0.7]};
    UNTOGGLED_STYLE = {'Value', 0, 'FontWeight', 'normal', 'FontAngle', 'normal', 'BackgroundColor', [0.94 0.94 0.94]};
    
    DB_CHAN_LABEL   = {'Ch1','Ch2','Ch3','Ch4','Ch5','Ch6','Ch7','Ch8','Ch9','Ch10','Ch11','Ch12','GCa','RCa','GCa2','RCa2'};
    
    RACINE_SCALE   = { ...
      '-9  - Keep, but not a seizure.', ...
      '-2  - Delete seizure.', ...
      '-1  - Not scored yet.', ...
      ' 0  - No behavioral change.', ...
      ' 1  - Sudden behavioral arrest or sudden motion.', ...
      ' 2  - Head nodding, severe jarring of head, chewing, mouth nibbling.', ...
      ' 3  - Tail extension, forelimb clonus, involuntary forelimb shake.' ...
      ' 4  - Rearing, bucking, strong hindlimb clonus.', ...
      ' 5  - Loss of balance, falling, clonus on side, single jump.', ...
      ' 6  - Multiple small jumps, running continuously, multiple rearing + falling.', ...
      ' 7  - Violent jumping + periods of tonus longer than 5 seconds.', ...
    };
%       ' 8  - Violent jumping > 5 seconds.' ...

  end
    
  properties (SetAccess=protected)
    ui;
    db;
    szdat;
    szplot;
    szlock;
    is_valid logical = false;
    error    string  = "";
  end
  
  events
    SeizureUpdate
  end
  
  methods
    function app = SzViewer(db, szid, varargin)
      
      % Load seizure
      if isempty(db)
        app.error = "Invalid Database"; 
        return; 
      end

      app.db = db;
      app.loadSeizure(szid);
      if isempty(app.szdat)
        app.error = "Seizure not found"; 
        return; 
      end
      
      app.szplot = sunlab.seizurego.SzPlotter(app.szdat, varargin{:});           
      app.initUI();
      app.fillUISeizureInfo();
      app.plotSeizure();
      app.setScoreTag("_DBTABLE");
      app.toggleScoreBoardLock();
      app.is_valid = true;
      
    end
    
    function setScoreTag(app, tagname, ~)
      
      if ishandle(tagname)
        tagname = tagname.String{tagname.Value};
      end
      
      tagname = string(tagname);      
      tagidx = app.szdat.szviewerapp.ScoreBoard.Tag == tagname;
      if ~any(tagidx)
        tagname = "_DBTABLE";
        tagidx  = app.szdat.szviewerapp.ScoreBoard.Tag == tagname;
      end
      szscore = app.szdat.szviewerapp.ScoreBoard(tagidx,:);
      
      % Corrections
      if isnan(szscore.ParoxysmalStart__sec)
        szscore.ParoxysmalStart__sec = szscore.OnsetPatternStart__sec;
      end      
      if isnan(szscore.RacineScore)
        szscore.RacineScore = -1;
      elseif szscore.RacineScore >= 7
        szscore.RacineScore = 7;
      end      
      if ismissing(szscore.SeizureType) || szscore.SeizureType == ""
        szscore.SeizureType = "Unclassified";
      end
      if ismissing(szscore.SzEndType) || szscore.SzEndType == ""
        szscore.SzEndType = "-";
      end
      
      app.ui.lst.scoretag.Value      = find(strcmp(app.ui.lst.scoretag.String,tagname));
      app.ui.lst.sztype.SelectedItem = char(szscore.SeizureType);
      app.ui.lst.szend.SelectedItem  = char(szscore.SzEndType);
      app.ui.lst.chan.Value          = szscore.OnsetChan   + 1;
      app.ui.num.otime.Value         = szscore.OnsetPatternStart__sec;
      app.ui.num.ptime.Value         = szscore.ParoxysmalStart__sec;
      app.ui.num.etime.Value         = szscore.EndTime__sec;            
      app.ui.txt.sznotes.String      = szscore.SzNotes;      
            
      app.ui.lst.rscore.Value        = find(startsWith(strtrim(app.ui.lst.rscore.String),num2str(szscore.RacineScore)));
      
      if isnan(szscore.BehaviorStart__sec)
        app.ui.num.btime.Value = Inf;
      else
        app.ui.num.btime.Value = szscore.BehaviorStart__sec;
      end
      if isnan(szscore.BehaviorGeneralize__sec)
        app.ui.num.gtime.Value = Inf;
      else
        app.ui.num.gtime.Value = szscore.BehaviorGeneralize__sec;
      end

      % Update custom markers

      
      % Update plot
      app.updatePowerLines(szscore.OnsetPatternStart__sec);
    end
        
    function app = plotNewSeizure(app, newszid)

      confirmed = app.confirmCloseReq();
      if ~confirmed, return; end
      
      app.is_valid = false;
      app.loadSeizure(newszid);
      if isempty(app.szdat)
        app.error = "Seizure not found"; 
        return; 
      end
      
      app.szplot = sunlab.seizurego.SzPlotter(app.szdat);      
      app.fillUISeizureInfo();
      app.setScoreTable();
      app.plotSeizure();
      app.setScoreTag("_DBTABLE");
      app.toggleScoreBoardLock();
      app.is_valid = true;
    end
    
  end
  
  methods (Access=protected)

    function closeFig(app, src, event)
      confirmed = app.confirmCloseReq();
      if confirmed
        closereq;
        delete(app);
      end
    end
    
    function confirmed = confirmCloseReq(app)
      confirmed = true;
      if ~isempty(app.szlock)
        resp = questdlg( ...
          'Scoreboard changes will be lost. Continue?', 'Close', ...
          'Close Figure', 'Cancel', 'Cancel');
        if ~strcmp(resp,'Close Figure'), 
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
    
    function loadSeizure(app, szdat, varargin)
      if isempty(szdat) || isempty(app.db), return; end
      
      if ischar(szdat) || isstring(szdat)
        szid  = szdat;
        [szdat, ~, ~, score_mismatch] = app.db.loadSeizure(szid);
        if isempty(szdat)
          errordlg(sprintf('%s file cannot be found. See Spencer.',szid),'Load Seizure');
          return;
        elseif score_mismatch
          wd = warndlg({sprintf('%s:',szid); ...
            'Mismatch between DB and Seizure data file scores';
            'Seizure file scores are listed as _SZFILE, which will be overriden if not otherwise saved.'}, ...
            'Score Mismatch', 'modal');
          uiwait(wd)
        end
      elseif isstruct(szdat)
        szdat = struct2table(szdat);
      end

      % Corrections
      if ~isfieldT(szdat, 'OnsetChan')
        szdat.OnsetChan = 0;
      end
      if isempty(szdat.SeizureType) && szdat.SeizureType == ""
        szdat.SeizureType = "Unclassified";
      else
        szdat.SeizureType = string(szdat.SeizureType);
      end
      if isempty(szdat.SzEndType) && szdat.SzEndType == ""
        szdat.SzEndType = "-";
      else
        szdat.SzEndType = string(szdat.SzEndType);
      end

      % strip Raw data
      EEG_FIELDS = {'EEG','EEG2','EEG3','EEG4','EEG5','EEG6'};
      eegfields = intersect(szdat.Properties.VariableNames, EEG_FIELDS);
      for ff = 1:numel(eegfields)
        szdat.(eegfields{ff}) = szdat.(eegfields{ff})(:,{'EEG_filt'});
      end
       
      app.szdat = szdat;           
    end
    
    function fillUISeizureInfo(app)
      app.ui.fig.Name            = [char(app.szdat.SeizureID), ' - ', app.VERSION, ' ', char(app.szplot.mode)];
      app.ui.txt.szid.String     = app.szdat.SeizureID; 
      app.ui.txt.sznotes.String  = app.szdat.SzNotes;
      app.ui.lst.scoretag.Value  = 1;
      app.ui.lst.scoretag.String = cellstr(sort(app.szdat.szviewerapp.ScoreBoard.Tag)); 
      app.ui.lst.chan.Value      = app.szdat.OnsetChan+1;   

      if isfieldT(app.szdat,'Epoch') %|| (istable(app.szdat) && ismember('Epoch',app.szdat.Properties.VariableNames))
        app.ui.txt.epoch.String = ['Ep',num2str(app.szdat.Epoch)]; 
      else
        app.ui.txt.epoch.String = '';
      end
      
      % Channel labels
      nchan = app.szplot.data.nChan;
      if app.szplot.mode == "PCA"
        chfields = "Ch" + (1:nchan)';
        chlabel  = "PC" + (1:nchan)';
        pclabel  = chlabel;

        % Workout PC representative channel
        pcch_match = matchpairs(app.szplot.data.PCAcoeff,-1000,'max');
        plotorder  = pcch_match(:,1);
        match_     = sortrows(pcch_match);
        pcmap      = match_(:,2);
        for ii = 1:numel(chlabel)          
          if ismember(chfields(plotorder(ii)), app.szdat.Properties.VariableNames) && app.szdat.(chfields(plotorder(ii))) ~= ""
            chlabel(ii) = chlabel(ii) + " (" + app.szdat.(chfields(plotorder(ii))) + ")";
          else
            chlabel(ii) = chlabel(ii) + " (" + chfields(plotorder(ii)) + ")";
          end
        end
        app.szplot.setChannelLabel(chfields, chlabel, plotorder);
        
        % PCA plot labels
        chlabel2 = chfields;
        chlabel3 = chfields;
        for ii = 1:numel(chlabel2)
          if ismember(chlabel2(ii), app.szdat.Properties.VariableNames) && app.szdat.(chlabel2(ii)) ~= ""
            chlabel2(ii) = app.szdat.(chlabel2(ii));
            chlabel3(ii) = chfields(ii) + " - " + chlabel2(ii);
          end
        end
        
        % PCA plots
        for ii = 1:numel(chlabel2)
          bar(app.ui.ax.chcoeff(ii), 1:nchan, app.szplot.data.PCAcoeff(ii,:));
          ylabel(app.ui.ax.chcoeff(ii), chlabel3(ii));          
          if ii == numel(chlabel2)
            set(app.ui.ax.chcoeff(ii), 'XTick', 1:nchan, 'XTickLabel', pclabel, 'YTickLabel', []);
          else
            set(app.ui.ax.chcoeff(ii), 'XTick', 1:nchan, 'XTickLabel', [], 'YTickLabel', []);
          end
          barh(app.ui.ax.pccoeff(ii), 1:nchan, app.szplot.data.PCAcoeff(:,pcmap(ii)));
          set(app.ui.ax.pccoeff(ii),'YTick',1:nchan,'YTickLabel',chlabel2,'XTickLabel',[], ...
            'YAxisLocation','right','YDir','reverse');
          xlabel(app.ui.ax.pccoeff(ii),['PC',num2str(pcmap(ii))]);
        end
        linkaxes(app.ui.ax.chcoeff);
        linkaxes(app.ui.ax.pccoeff);
        
      else
        chfields  = intersect(app.szdat.Properties.VariableNames, app.DB_CHAN_LABEL);
        if ~isempty(chfields)
          chlabel   = app.szdat{:,chfields};
          chmask    = chlabel ~= "";
          chfields  = chfields(chmask);
          chlabel   = chfields + " (" + chlabel(chmask) + ")";
          app.szplot.setChannelLabel(chfields, chlabel);
        end
      end
      [app.ui.btn.eegch(nchan+1:end).Visible] = deal('off');
      app.ui.lay.btns_eeg.Heights(nchan+1:12) = 0;
      
   end
    
    function initUI(app)
      
      sunlabroot = which('sunlab.app.SzViewer');
      sunlabroot = fileparts(fileparts(sunlabroot));
      addpath(fullfile(sunlabroot,'icons'));
      
      ui = struct();
      ui.fig = figure('Name',['SeizureID - ', app.VERSION], ...
        'NumberTitle','off','MenuBar','none','Toolbar','none',...
        'WindowKeyPressFcn', @app.processHotKey, 'CloseRequestFcn', @app.closeFig);
      ui.fig.Position(2)   = 50; %ui.fig.Position(2) + ui.fig.Position(4) - app.FIGSIZE(2);
      ui.fig.Position(3:4) = app.FIGSIZE;
            
      % Main layout
      warning off
      ui.lay.main       = uix.VBox    ('Parent', ui.fig,      'Padding', 10, 'Spacing', 10);
      ui.lay.maintop    = uix.VBox    ('Parent', ui.lay.main, 'Padding',  0, 'Spacing',  5);
      ui.lay.mainplots  = uix.HBoxFlex('Parent', ui.lay.main, 'Padding',  0, 'Spacing',  5);
      ui.lay.mainplots1 = uix.VBox    ('Parent', ui.lay.mainplots, 'Padding',  0, 'Spacing',  10);
      ui.lay.mainplots2 = uix.VBoxFlex('Parent', ui.lay.mainplots, 'Padding',  0, 'Spacing',  5);
      ui.lay.main.Heights     = [50, -1];           
      ui.lay.mainplots.Widths = [0, -1];           
      
      app.ui = ui;
      app.initUITop();
      app.initUIPlots();
      if app.szplot.mode == "PCA"
        app.initUI_PCAplots();
      end
      
      warning on;
    end
    
    function initUITop(app)
      
      % Top section
      ui = app.ui;
      ui.lay.toprow1 = uix.HBox('Parent', ui.lay.maintop, 'Padding',  0, 'Spacing',  5);
      ui.lay.toprow2 = uix.HBox('Parent', ui.lay.maintop, 'Padding',  0, 'Spacing',  5);
      ui.lay.maintop.Heights = [22,22];
      
      % Row 1: Delete, SzLabel, Video
      ui.btn.delsz   = uicontrol('Parent', ui.lay.toprow1, 'Style', 'pushbutton', 'CData',  app.loadicon('trash_16.png'), 'Callback', @app.deleteSeizure); 
      ui.spc.toprow1 = uix.Empty('Parent', ui.lay.toprow1); 
      ui.txt.szid    = uicontrol('Parent', ui.lay.toprow1, 'Style', 'edit',       'String', 'SeizureID', 'Enable', 'inactive', 'FontWeight', 'bold', 'FontSize', 10, 'ForegroundColor', 'w', 'BackgroundColor', 'k'); 
      ui.txt.epoch   = uicontrol('Parent', ui.lay.toprow1, 'Style', 'edit',       'String', 'Ep00',      'Enable', 'inactive', 'FontWeight', 'bold'); 
      ui.lab.sznotes = uicontrol('Parent', ui.lay.toprow1, 'Style', 'text',       'String', 'Notes:', 'HorizontalAlignment', 'right'); 
      ui.txt.sznotes = uicontrol('Parent', ui.lay.toprow1, 'Style', 'edit',       'String', 'SzNotes', 'HorizontalAlignment', 'left'); 
      ui.btn.getvid  = uicontrol('Parent', ui.lay.toprow1, 'Style', 'pushbutton', 'CData',  app.loadicon('To_Video_Display_16.png'), 'Callback', @app.openVideo); 
      ui.lay.toprow1.Widths = [25, 4, -1, 50, 70, -2, 30];
                  
      % Row 2: Tag, Type, Chan, OnTime, PTime, ETime, Delete score
      rs_tooltip = join(app.RACINE_SCALE,char(10));
      ui.lab.xctrl      = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text', 'String', 'x-range:'); 
      ui.num.xstart     = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JSpinner'); 
      ui.lab.xctrl2     = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text', 'String', '-'); 
      ui.num.xend       = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JSpinner'); 
      ui.btn.axsize     = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'pushbutton',   'CData',  app.loadicon('plotpicker-iddata.png'), 'Tooltip', 'Manually set height of each plot area', 'Callback', @app.setAxesHeights);
      ui.spc.toprow2    = uix.Empty  ('Parent', ui.lay.toprow2); 
%       ui.spc.toprow2b   = uix.Empty  ('Parent', ui.lay.toprow2); 
      ui.btn.scoretable = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'togglebutton', 'CData',  app.loadicon('HDF_VData.gif'), 'Callback', @app.toggleScoreTable);
      ui.btn.szlock     = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'togglebutton', 'CData',  app.loadicon('locked_16.png'), 'Callback', @app.toggleScoreBoardLock); 
      ui.lab.scoretag   = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text',         'String', 'ScoreBoard:', app.LABEL_STYLE{:}); 
      ui.lst.scoretag   = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'popupmenu',    'String', {'Tag1','Tag2'}, 'Callback', @app.setScoreTag); 
      ui.lab.chan       = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text',         'String', '-'); 
      ui.lst.chan       = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'popupmenu',    'String', {'Ch??','Ch1','Ch2','Ch3','Ch4','Ch5','Ch6','Ch7','Ch8','Ch9','Ch10','Ch11','Ch12'}, 'Value', 1); 
      ui.lst.sztype     = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JComboBox'); 
      ui.lst.szend      = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JComboBox'); 
      ui.lab.otime      = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text',         'String', 'D:', 'BackgroundColor', [0.7 0.7 0.7], app.LABEL_STYLE{:}, 'Tooltip', 'Divergent Point'); 
      ui.num.otime      = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JSpinner');
      ui.lab.ptime      = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text',         'String', 'P:', 'BackgroundColor', 'g', app.LABEL_STYLE{:}, 'Tooltip', 'Paroxysmal Point'); 
      ui.num.ptime      = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JSpinner'); 
      ui.lab.btime      = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text',         'String', 'B:', 'BackgroundColor', 'm', app.LABEL_STYLE{:}, 'Tooltip', 'Behavior Start'); 
      ui.num.btime      = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JSpinner');
      ui.lab.gtime      = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text',         'String', 'G:', 'BackgroundColor', 'r', app.LABEL_STYLE{:}, 'Tooltip', 'Behavior Generalization Point'); 
      ui.num.gtime      = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JSpinner');
      ui.lab.etime      = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text',         'String', 'E:',  app.LABEL_STYLE{:}); 
      ui.num.etime      = uicomponent('Parent', ui.lay.toprow2, 'Style', 'JSpinner');
      ui.lab.rscore     = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'text',         'String', 'Rs:', 'Tooltip', rs_tooltip, app.LABEL_STYLE{:}); 
      ui.lst.rscore     = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'popupmenu',    'String', app.RACINE_SCALE, 'Tooltip', rs_tooltip);
      ui.btn.savescore  = uicontrol  ('Parent', ui.lay.toprow2, 'Style', 'pushbutton',   'CData',  app.loadicon('file_save.png'), 'Callback', @app.saveScore); 
      ui.lay.toprow2.Widths = [45, 60, 5, 60, 25, -1, 25, 25, 80, 80, 5, 50, 100, 80, 15, 75, 15, 75, 15, 75, 15, 75, 15, 75, 25, 50, 30];
      
      % Set up Seizure Type JCombo
      sztypelist = unique([string(app.SZTYPELIST(:)); app.db.szdb.SeizureType]);
      sztypelist = sztypelist(sztypelist ~= "");
      ui.lst.sztype.Model    = javax.swing.DefaultComboBoxModel(sztypelist);
      ui.lst.sztype.Editable = 1;

      % Set up Seizure End Type JCombo
      sztypelist = unique([string(app.SZENDLIST(:)); app.db.szdb.SzEndType]);
      sztypelist = sztypelist(sztypelist ~= "");
      ui.lst.szend.Model    = javax.swing.DefaultComboBoxModel(sztypelist);
      ui.lst.szend.Editable = 1;
      
      % Set up JSpinners
      app.formatJSpinner(ui.num.otime, 0, -1, Inf, 0.1, '.0', {@app.updateTimeMarker, 'otime'});
      app.formatJSpinner(ui.num.ptime, 0, -1, Inf, 0.1, '.0', {@app.updateTimeMarker, 'ptime'});
      app.formatJSpinner(ui.num.btime, 0, -1, Inf, 0.1, '.0', {@app.updateTimeMarker, 'btime'});
      app.formatJSpinner(ui.num.gtime, 0, -1, Inf, 0.1, '.0', {@app.updateTimeMarker, 'gtime'});
      app.formatJSpinner(ui.num.etime, 0, -1, Inf, 0.1, '.0', {@app.updateTimeMarker, 'etime'});

      app.formatJSpinner(ui.num.xstart, 100000, -1, Inf, 10, '0', {@app.setXrange});
      app.formatJSpinner(ui.num.xend,   100000, -1, Inf, 10, '0', {@app.setXrange});
      
      app.ui = ui;
    end
    
    function initUIPlots(app)
      ui = app.ui;

      % Plot sections
      ui.lay.scoretable = uix.HBox('Parent', ui.lay.mainplots2, 'Padding', 0, 'Spacing', 5);
      ui.lay.plot_stim  = uix.HBox('Parent', ui.lay.mainplots2, 'Padding', 0, 'Spacing', 10);
      ui.lay.plot_eeg   = uix.HBox('Parent', ui.lay.mainplots2, 'Padding', 0, 'Spacing', 10);
      ui.lay.plot_phm   = uix.HBox('Parent', ui.lay.mainplots2, 'Padding', 0, 'Spacing', 10);
      ui.lay.plot_pls   = uix.HBox('Parent', ui.lay.mainplots2, 'Padding', 0, 'Spacing', 10);
      ui.lay.plot_spc   = uix.HBox('Parent', ui.lay.mainplots2, 'Padding', 0, 'Spacing', 10);
      ui.lay.plot_pow   = uix.HBox('Parent', ui.lay.mainplots2, 'Padding', 0, 'Spacing', 10);
      ui.lay.plot_hfo   = uix.HBox('Parent', ui.lay.mainplots2, 'Padding', 0, 'Spacing', 10);
      ui.lay.mainplots2.Heights = [0 12 -3 -1 0 -2 0 0];
            
      % Axis and controls
      ui.ax.stim       = app.initax(ui.lay.plot_stim, 75, 0, 0, 'Tag', 'StimAxes');
      ui.lay.btns_stim = uix.VBox('Parent', ui.lay.plot_stim, 'Padding',  0, 'Spacing', 2);
      ui.lay.plot_stim.Widths = [-1,30];

      ui.ax.eeg       = app.initax(ui.lay.plot_eeg, 75, 15, 0, 'Tag', 'EEGAxes');
      ui.lay.btns_eeg = uix.VBox('Parent', ui.lay.plot_eeg, 'Padding',  0, 'Spacing', 2);
      ui.lay.plot_eeg.Widths = [-1,30];
      
      ui.ax.phm       = app.initax(ui.lay.plot_phm, 75, 5,  0, 'Tag', 'PhotomAxes', 'XTickLabel', {});
      ui.lay.btns_phm = uix.VBox('Parent', ui.lay.plot_phm, 'Padding',  0, 'Spacing',  2);
      ui.lay.plot_phm.Widths = [-1,30];

      ui.ax.pls       = app.initax(ui.lay.plot_pls, 75, 5,  0, 'Tag', 'PulsoAxes', 'XTickLabel', {});
      ui.lay.btns_pls = uix.VBox('Parent', ui.lay.plot_pls, 'Padding',  0, 'Spacing',  2);
      ui.lay.plot_pls.Widths = [-1,30];
      
      ui.ax.spc       = app.initax(ui.lay.plot_spc, 75, 5,  0, 'Tag', 'SpectroAxes', 'XTickLabel', {});
      ui.lay.btns_spc = uix.VBox('Parent', ui.lay.plot_spc, 'Padding',  0, 'Spacing',  2);
      ui.lay.plot_spc.Widths = [-1,30];

      ui.ax.pow       = app.initax(ui.lay.plot_pow, 75, 15, 0, 'Tag', 'PowerAxes');
      ui.lay.btns_pow = uix.VBox('Parent', ui.lay.plot_pow,  'Padding',  0, 'Spacing',  2);
      ui.lay.plot_pow.Widths = [-1,30];

      ui.ax.hfo       = app.initax(ui.lay.plot_hfo, 75, 1, 0);
      ui.lay.btns_hfo = uix.VBox('Parent', ui.lay.plot_hfo, 'Padding',  0, 'Spacing',  2);
      ui.lay.plot_hfo.Widths = [-1,30];
            
      app.ui = ui;
      app.initUIScoreTable();
      app.initUIPlotCtrl();
    end
    
    function initUIScoreTable(app)
      ui = app.ui;
      
      % Scoreboard layout
      ui.spc.scoretable = uix.Empty('Parent', ui.lay.scoretable); 
      ui.tbl.scoretable = uitable  ('Parent', ui.lay.scoretable, 'CellSelectionCallback', @app.selectScoreTableCell);
      ui.lay.scorectrl  = uix.VBox ('Parent', ui.lay.scoretable, 'Padding', 0, 'Spacing', 5);
      ui.btn.delscore   = uicontrol('Parent', ui.lay.scorectrl,  'Style', 'pushbutton', 'CData', app.loadicon('delete.png'), 'Callback', @app.deletScoreTag);
      ui.spc.scorectrl  = uix.Empty('Parent', ui.lay.scorectrl); 
      ui.lay.scorectrl.Heights = [22 -1];
      ui.lay.scoretable.Widths = [35 -1 30];
      
      % Scoreboard content
      app.ui = ui;
      app.setScoreTable();
      warning off;
      
    end
    
    function initUIPlotCtrl(app)
      ui = app.ui;
      
      % EEG controls
%       ui.btn.raweeg    = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'CData', app.loadicon('Signal_Multiresolution_Analyzer_App_Icon_16.png'), 'Callback', @app.toggleRawEEG);
%       ui.btn.filteeg   = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'CData', app.loadicon('filter_selected_16.png'), app.TOGGLED_STYLE{:}, 'BackgroundColor', app.szplot.cmap.eeg(1,:), 'Callback', @app.toggleFiltEEG);
%       ui.btn.rmstimeeg = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', @app.toggleRmstimEEG);
      ui.btn.eegch(1)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch1',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(1,:),  'Callback', {@app.toggleEEG, 'Ch1'});
      ui.btn.eegch(2)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch2',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(2,:),  'Callback', {@app.toggleEEG, 'Ch2'});
      ui.btn.eegch(3)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch3',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(3,:),  'Callback', {@app.toggleEEG, 'Ch3'});
      ui.btn.eegch(4)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch4',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(4,:),  'Callback', {@app.toggleEEG, 'Ch4'});
      ui.btn.eegch(5)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch5',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(5,:),  'Callback', {@app.toggleEEG, 'Ch5'});
      ui.btn.eegch(6)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch6',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(6,:),  'Callback', {@app.toggleEEG, 'Ch6'});
      ui.btn.eegch(7)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch7',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(7,:),  'Callback', {@app.toggleEEG, 'Ch7'});
      ui.btn.eegch(8)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch8',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(8,:),  'Callback', {@app.toggleEEG, 'Ch8'});
      ui.btn.eegch(9)  = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch9',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(9,:),  'Callback', {@app.toggleEEG, 'Ch9'});
      ui.btn.eegch(10) = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch10', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(10,:), 'Callback', {@app.toggleEEG, 'Ch10'});
      ui.btn.eegch(11) = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch11', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(11,:), 'Callback', {@app.toggleEEG, 'Ch11'});
      ui.btn.eegch(12) = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'pushbutton', 'String', 'Ch12', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(12,:), 'Callback', {@app.toggleEEG, 'Ch12'});
      ui.spc.btns_eeg  = uix.Empty('Parent', ui.lay.btns_eeg);
      ui.btn.lpeeg     = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'String', 'lp', 'Tooltip', 'Activate 100Hz low-pass', 'Callback', @app.toggleEEGlpass);
      ui.btn.hpeeg     = uicontrol('Parent', ui.lay.btns_eeg, 'Style', 'togglebutton', 'String', 'hp', 'Tooltip', 'Activate 20Hz high-pass', 'Callback', @app.toggleEEGhpass);
      ui.spc.btns_eegb = uix.Empty('Parent', ui.lay.btns_eeg); 
      ui.lay.btns_eeg.Heights = [18*ones(1,12) -1 22 22 11];
      
      % Photometry controls
      ui.btn.gcamp1    = uicontrol('Parent', ui.lay.btns_phm, 'Style', 'pushbutton', 'String', 'G1', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.gcamp,  'Tooltip', 'GCaMP1', 'Callback', {@app.togglePhotometry, 'GCaMP'});
      ui.btn.gcamp2    = uicontrol('Parent', ui.lay.btns_phm, 'Style', 'pushbutton', 'String', 'G2', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.gcamp2, 'Tooltip', 'GCaMP2', 'Callback', {@app.togglePhotometry, 'GCaMP2'});
      ui.btn.rcamp1    = uicontrol('Parent', ui.lay.btns_phm, 'Style', 'pushbutton', 'String', 'R1', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.rcamp,  'Tooltip', 'RCaMP1', 'Callback', {@app.togglePhotometry, 'RCaMP'});
      ui.btn.rcamp2    = uicontrol('Parent', ui.lay.btns_phm, 'Style', 'pushbutton', 'String', 'R2', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.rcamp2, 'Tooltip', 'RCaMP2', 'Callback', {@app.togglePhotometry, 'RCaMP2'});
      ui.lay.btns_phm.Heights = [18 18 18 18];
      ui.btn.gcamp1.ContextMenu = app.getPhotometryContextMenu('gcamp');
      ui.btn.gcamp2.ContextMenu = app.getPhotometryContextMenu('gcamp2');
      ui.btn.rcamp1.ContextMenu = app.getPhotometryContextMenu('rcamp');
      ui.btn.rcamp2.ContextMenu = app.getPhotometryContextMenu('rcamp2');

      % Pulsogram controls
%       ui.btn.rmstimpls = uicontrol('Parent', ui.lay.btns_pls, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', {});
      ui.spc.btns_pls  = uix.Empty('Parent', ui.lay.btns_pls);
      ui.btn.mspls     = uicontrol('Parent', ui.lay.btns_pls, 'Style', 'pushbutton',   'String', '50', 'BackgroundColor', 'w', 'Callback', @app.setPulsoLength, 'Tooltip', 'Toggle pulse snippet length (ms)');
      ui.btn.refpls    = uicontrol('Parent', ui.lay.btns_pls, 'Style', 'togglebutton', 'String', '--', 'Callback', @app.drawPulsoRef, 'Tooltip', 'Show horizontal reference line');
      ui.spc.btns_plsb = uix.Empty('Parent', ui.lay.btns_pls); 
      ui.btn.lppls     = uicontrol('Parent', ui.lay.btns_pls, 'Style', 'togglebutton', 'String', 'lp',   app.UNTOGGLED_STYLE{:}, 'Callback', @app.togglePulsolpass,    'Tooltip', 'Activate Pulsogram lowpass');
      ui.btn.cmappls   = uicontrol('Parent', ui.lay.btns_pls, 'Style', 'togglebutton', 'String', 'abs',  app.UNTOGGLED_STYLE{:}, 'Callback', @app.togglePulsoColormap, 'Tooltip', 'Plot Pulsogram magnitude');
      ui.spc.btns_plsc = uix.Empty('Parent', ui.lay.btns_pls); 
      ui.lay.btns_pls.Heights = [-1 22 22 -1 22 22 1];
      ui.line.pls = [];

      % Spectrogram controls
%       ui.btn.rmstimspc = uicontrol('Parent', ui.lay.btns_spc, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', @app.toggleRmstimSpectro);
      ui.spc.btns_spc  = uix.Empty  ('Parent', ui.lay.btns_spc);
      ui.btn.hzspc     = uicontrol  ('Parent', ui.lay.btns_spc, 'Style', 'pushbutton',   'String', '200', 'BackgroundColor', 'w', 'Callback', @app.setSpectroHz, 'Tooltip', 'Toggle max frequency (Hz)');
      ui.btn.refspc    = uicontrol  ('Parent', ui.lay.btns_spc, 'Style', 'togglebutton', 'String', '--',  'Callback', @app.drawSpectroRef, 'Tooltip', 'Show horizontal reference line');
      ui.spc.btns_spc2 = uix.Empty  ('Parent', ui.lay.btns_spc);
      ui.sld.gamspc    = uicomponent('Parent', ui.lay.btns_spc, 'Style', 'slider',       'Value',  55, 'Minimum', 30, 'Maximum', 70, 'Paintlabels', 0, 'PaintTicks', 1, 'Orientation', 1, 'StateChangedCallback', @app.toggleSpectroGamma, 'Tooltip', 'Adjust colormap gamma');
      ui.btn.cmapspc   = uicontrol  ('Parent', ui.lay.btns_spc, 'Style', 'pushbutton',   'UserData', "jet", 'CData', app.loadicon('hotmap.png'), 'Callback', @app.toggleSpectroColormap, 'Tooltip', 'Change to HOT spectromap');
      ui.btn.normspc   = uicontrol  ('Parent', ui.lay.btns_spc, 'Style', 'togglebutton', 'String', 'N',    app.TOGGLED_STYLE{:}, 'Callback', @app.toggleNormSpectro, 'Tooltip', 'Show original Spectrogram');
      ui.spc.btns_spcc = uix.Empty  ('Parent', ui.lay.btns_spc); 
      ui.lay.btns_spc.Heights = [-1 22 22 22 -2 22 22 1];
      ui.line.spc = [];
      
      % Power lines controls
%       ui.btn.rmstimpow = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', @app.toggleRmstimPower);
      ui.spc.btns_pow  = uix.Empty('Parent', ui.lay.btns_pow);
      ui.btn.pow1      = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'BackgroundColor', app.szplot.cmap.frip,  'Tooltip', '250 - 500Hz', 'Callback', {@app.togglePowerLine, 'fast_ripple'});
      ui.btn.pow2      = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'BackgroundColor', app.szplot.cmap.ripp,  'Tooltip', '80 - 200Hz',  'Callback', {@app.togglePowerLine, 'ripple'});
      ui.btn.pow3      = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'BackgroundColor', app.szplot.cmap.beta,  'Tooltip', '10 - 60 Hz',  'Callback', {@app.togglePowerLine, 'beta'});
      ui.btn.pow4      = uicontrol('Parent', ui.lay.btns_pow, 'Style', 'togglebutton', 'BackgroundColor', app.szplot.cmap.theta, 'Tooltip', '3 - 10 Hz',   'Callback', {@app.togglePowerLine, 'theta'});
      ui.spc.btns_powb = uix.Empty('Parent', ui.lay.btns_pow); 
      ui.lay.btns_pow.Heights = [-1 22 22 22 22 11];
      
      % HFO controls
%       ui.btn.rmstimhfo = uicontrol('Parent', ui.lay.btns_hfo, 'Style', 'togglebutton', 'CData', app.loadicon('th.png'), 'Enable', app.ENABLE(app.szplot.has_rmstim), 'Callback', @app.toggleRmstimHFO);
      ui.spc.btns_hfo  = uix.Empty('Parent', ui.lay.btns_hfo);
      ui.lay.btns_hfo.Heights = [-1];          
      
      app.ui = ui;
    end
    
    function initUI_PCAplots(app)
      ui = app.ui;
      
      % Title and plots
      ui.lay.pcatitle = uicontrol('Parent',ui.lay.mainplots1,'style','edit','String','PCA Coefficients','Enable','inactive');
      ui.lay.pcaplots = uix.Grid ('Parent',ui.lay.mainplots1,'Padding',0,'Spacing',5);
      ui.lay.mainplots1.Heights  = [22 -1];
      ui.lay.mainplots.Widths(1) = 300;
      
      % Coefficient plots
      nchan = app.szdat.nChan;
      for ii = 1:nchan
        ui.lay.chcoeff(ii) = uix.HBox ('Parent',ui.lay.pcaplots,'Padding',0,'Spacing',0);
        ui.ax.chcoeff(ii) = app.initax(ui.lay.chcoeff(ii), 25, 15 + (ii==nchan)*10, 5, ...
          'Tag', ['ChCoeff',num2str(ii)]);
        ylabel(ui.ax.chcoeff(ii), ['Ch',num2str(ii)]);
      end
      for ii = 1:nchan
        ui.lay.pccoeff(ii) = uix.HBox ('Parent',ui.lay.pcaplots,'Padding',0,'Spacing',0);
        ui.ax.pccoeff(ii) = app.initax(ui.lay.pccoeff(ii), 0, 15 + (ii==nchan)*10, 30, ...
          'YAxisLocation','right','YDir','reverse', ...
          'Tag', ['PCCoeff',num2str(ii)]);
        xlabel(ui.ax.pccoeff(ii), ['PC',num2str(ii)]);        
      end
      ui.lay.pcaplots.Widths = [-1 -1];
      
      app.ui = ui;
    end
    
    function mnu = getPhotometryContextMenu(app, label)      
      mnu = uicontextmenu(app.ui.fig);
      uimenu(mnu, 'Text', 'Scale ++',       'MenuSelectedFcn', {@app.scalePhotometry,    label, 2});
      uimenu(mnu, 'Text', 'Scale +',        'MenuSelectedFcn', {@app.scalePhotometry,    label, sqrt(2)});
      uimenu(mnu, 'Text', 'Scale -',        'MenuSelectedFcn', {@app.scalePhotometry,    label, 1/sqrt(2)});
      uimenu(mnu, 'Text', 'Scale --',       'MenuSelectedFcn', {@app.scalePhotometry,    label, 1/2});
      uimenu(mnu, 'Text', 'Reset Scale',    'MenuSelectedFcn', {@app.scalePhotometry,    label, 0});
%       uimenu(mnu, 'Text', 'Hide/show plot', 'MenuSelectedFcn', {@app.hideshowPhotometry, label}, 'Checked','on', 'Separator', 'on');
    end
    
    function markeritem = addMarkerContextMenus(app, ax)
      cm = ax.ContextMenu;
      markeritem(1) = uimenu(cm, 'Text', 'Set Divergent',  'MenuSelectedFcn', {@app.setTimeMarker, ax, 'otime'}, 'Enable', 'off', 'Separator', 'on');
      markeritem(2) = uimenu(cm, 'Text', 'Set Paroxysmal', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'ptime'}, 'Enable', 'off');
      markeritem(3) = uimenu(cm, 'Text', 'Set Behavior',   'MenuSelectedFcn', {@app.setTimeMarker, ax, 'btime'}, 'Enable', 'off');
      markeritem(4) = uimenu(cm, 'Text', 'Set End',        'MenuSelectedFcn', {@app.setTimeMarker, ax, 'etime'}, 'Enable', 'off');      
      
      markeritem(5) = uimenu(cm, 'Text', 'Custom Markers', 'Separator', 'on');
      custommark(6) = uimenu(markeritem(5), 'Text', 'Set Custom Marker 1', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom1'}, 'Enable', 'off');
      custommark(7) = uimenu(markeritem(5), 'Text', 'Set Custom Marker 2', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom2'}, 'Enable', 'off');
      custommark(8) = uimenu(markeritem(5), 'Text', 'Set Custom Marker 3', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom3'}, 'Enable', 'off');
      custommark(9) = uimenu(markeritem(5), 'Text', 'Set Custom Marker 4', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom4'}, 'Enable', 'off');      
      custommark(10) = uimenu(markeritem(5), 'Text', 'Edit Custom Marker 1 Text', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom1'}, 'Enable', 'off', 'Separator', 'on');
      custommark(11) = uimenu(markeritem(5), 'Text', 'Edit Custom Marker 2 Text', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom2'}, 'Enable', 'off');
      custommark(12) = uimenu(markeritem(5), 'Text', 'Edit Custom Marker 3 Text', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom3'}, 'Enable', 'off');
      custommark(13) = uimenu(markeritem(5), 'Text', 'Edit Custom Marker 4 Text', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom4'}, 'Enable', 'off');      
      custommark(14) = uimenu(markeritem(5), 'Text', 'Clear Custom Marker 1', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom1'}, 'Enable', 'off', 'Separator', 'on');
      custommark(15) = uimenu(markeritem(5), 'Text', 'Clear Custom Marker 2', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom2'}, 'Enable', 'off');
      custommark(16) = uimenu(markeritem(5), 'Text', 'Clear Custom Marker 3', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom3'}, 'Enable', 'off');
      custommark(17) = uimenu(markeritem(5), 'Text', 'Clear Custom Marker 4', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom4'}, 'Enable', 'off');      

      if (app.ui.btn.szlock.Value)
        [markeritem.Enable] = deal('on');
      end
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
    
    function ax = initax(app, parent, leftpad, botpad, rightpad, varargin)
      axpad = uix.Grid ('Parent', parent, 'Padding',  0, 'Spacing', 0);
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
      ax    = axes     ('Parent', axpad,  app.AXES_STYLE{:}, varargin{:});
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
              uix.Empty('Parent', axpad,  'Visible', 'off'); 
      axpad.Widths  = [leftpad -1 rightpad];
      axpad.Heights = [-1 botpad];      
    end
    
    function spinmod = spinnerModel(app, val, minval, maxval, step)
      spinmod = javax.swing.SpinnerNumberModel(val, minval, maxval, step);
    end

    function formatJSpinner(app, js, val, minval, maxval, step, dispformat, callback)
      js.Model  = javax.swing.SpinnerNumberModel(val, minval, maxval, step);
      js.Editor = javaObject('javax.swing.JSpinner$NumberEditor', js.JavaComponent, dispformat);
      js.StateChangedCallback = callback;
    end
    
    function setScoreTable(app)
      sb = app.szdat.szviewerapp.ScoreBoard;
      warning off
      sb = convertvars(sb,vartype('string'),  'char');
      sb = convertvars(sb,vartype('datetime'),'char');
      warning on
      tcols = contains(sb.Properties.VariableNames, '__sec');
      dat   = table2cell(sb);
      dat(:,tcols) = cellfun(@(x) sprintf('%.2f',x), dat(:,tcols), 'UniformOutput', false);
      app.ui.tbl.scoretable.Data       = dat;
      app.ui.tbl.scoretable.ColumnName = sb.Properties.VariableNames;
    end
    
    function plotSeizure(app)

      try
      
        % plot stim signal
        if app.szplot.has_pulse
          app.szplot.plotStim(app.ui.ax.stim);
        else
          app.ui.lay.mainplots2.Heights(2) = 0;
        end          
        
        % plot eeg signal
        app.szplot.plotEEG(app.ui.ax.eeg, struct('hotkeys','hgvc[]'));
        app.ui.mnu.eeg.mark = app.addMarkerContextMenus(app.ui.ax.eeg);   
        app.ui.ax.eeg.XAxis.Exponent = 0;
        app.ui.ax.eeg.XAxis.LimitsChangedFcn = @app.updateXrangeCtrls;
        xtickformat(app.ui.ax.eeg,'%g');
        
        
%         app.szplot.setEEGHotKeys(app.ui.ax.eeg, 'hgvc');
%         app.toggleRawEEG();
%         app.toggleFiltEEG();
%         app.toggleRmstimEEG();

        if any(app.szplot.has_gcamp) || any(app.szplot.has_rcamp)
          app.szplot.plotPhotometry(app.ui.ax.phm, "all", struct('hotkeys','hgvc[]'));
          app.ui.mnu.phm.mark = app.addMarkerContextMenus(app.ui.ax.phm);   
          app.ui.lay.mainplots2.Heights(4) = -1;
          app.ui.ax.phm.Visible = 'on';
        else
          app.ui.lay.mainplots2.Heights(4) = 0;
          app.ui.ax.phm.Visible = 'off';
        end

        % plot pulsogram
        sniplen = str2double(app.ui.btn.mspls.String);
        app.plotPulso(sniplen);

        % plot spectrogram
        maxhz = str2double(app.ui.btn.hzspc.String);
        scfg  = app.plotSpectro(maxhz);

        % plot power signal
        app.szplot.plotPowerLines(app.ui.ax.pow, scfg);
        app.ui.mnu.pow.mark = app.addMarkerContextMenus(app.ui.ax.pow);   
        app.updatePowerLines(app.szdat.OnsetPatternStart__sec);
        app.ui.ax.pow.XAxis.Exponent = 0;
        xtickformat(app.ui.ax.pow,'%g');

        % Plot HFO
        hcfg = struct('binsz__s', 0.5, 'seizurerange__s', app.szdat.cfg.seizurerange__sec);
        app.szplot.plotHFOHist(app.ui.ax.hfo, hcfg);
%         app.toggleRmstimHFO();
        if app.szplot.has_hfo
          app.ui.lay.mainplots2.Heights(8) = -1;
        else
          app.ui.lay.mainplots2.Heights(8) = 0;
        end

        % line up axis
        ax = [app.ui.ax.stim app.ui.ax.eeg app.ui.ax.phm app.ui.ax.pls app.ui.ax.spc app.ui.ax.pow app.ui.ax.hfo];
        for aa = 1:numel(ax)
          enableDefaultInteractivity(ax(aa));
          axtoolbar(ax(aa),'default');
          ax(aa).Interactions = [panInteraction zoomInteraction dataTipInteraction];       
        end
        linkaxes(ax,'x');
        xl(1) = app.szdat.OnsetPatternStart__sec - 20;
        xl(2) = max(app.szdat.OnsetPatternStart__sec + 30, app.szdat.EndTime__sec + 20);
        xlim(app.ui.ax.eeg,xl);      
        
      catch E
        E.getReport()
        errordlg({'Problem plotting seizure.','Note the Matlab command prompt print-out and get Spencer.'}, ...
          'Error','modal');        
      end
            
    end
    
    function processHotKey(app, src, event)
      key = event.Key;
      tag = [];
      if isprop(app.ui.fig.CurrentObject,'Tag')
        tag = app.ui.fig.CurrentObject.Tag;
      end
%       tag
%       isprop(app.ui.fig.CurrentObject,'Parent')
%       isprop(app.ui.fig.CurrentObject.Parent,'Tag')
      if isempty(tag) && ~isempty(app.ui.fig.CurrentObject) && ...
         isprop(app.ui.fig.CurrentObject,'Parent') && ...
         isprop(app.ui.fig.CurrentObject.Parent,'Tag')
        tag = app.ui.fig.CurrentObject.Parent.Tag;
      end
      if isempty(tag), return; end
      valid_tag = true;
      
      switch tag
        case {'EEGAxes'}
          haskey = app.szplot.processHotKey(app.ui.ax.eeg, event);
        case {'PhotomAxes'}
          haskey = app.szplot.processHotKey(app.ui.ax.phm, event);
        case {'PulsoAxes'}
          haskey = app.szplot.processHotKey(app.ui.ax.pls, event);
        case {'SpectroAxes'}
          haskey = app.szplot.processHotKey(app.ui.ax.spc, event);
        case {'PowerAxes'}
          haskey = app.szplot.processHotKey(app.ui.ax.pow, event);
        otherwise
          valid_tag = false;
      end
      
      % Common keys
      if valid_tag
        if app.ui.btn.szlock.Value == 1
          switch key
            case 'd'
              if numel(event.Modifier)
                app.ui.num.otime.Value = app.ui.num.otime.Value - 0.1;
              else
                app.ui.num.otime.Value = app.ui.num.otime.Value + 0.1;
              end
            case 'p'
              if numel(event.Modifier)
                app.ui.num.ptime.Value = app.ui.num.ptime.Value - 0.1;
              else
                app.ui.num.ptime.Value = app.ui.num.ptime.Value + 0.1;
              end
            case 'b'
              if numel(event.Modifier)
                app.ui.num.btime.Value = app.ui.num.btime.Value - 0.1;
              else
                app.ui.num.btime.Value = app.ui.num.btime.Value + 0.1;
              end
            case 'e'
              if numel(event.Modifier)
                app.ui.num.etime.Value = app.ui.num.etime.Value - 0.1;
              else
                app.ui.num.etime.Value = app.ui.num.etime.Value + 0.1;
              end
            case 'r'
              app.ui.lst.rscore.Value  = mod(app.ui.lst.rscore.Value, numel(app.ui.lst.rscore.String)) + 1;
          end
        end
        
      end
    end    
         
%     % Value changed function: SzRawEEGButton
%     function toggleRawEEG(app, src, event)
%       if app.ui.btn.raweeg.Value
%         app.szplot.showEEG(app.ui.ax.eeg, 'raweeg', 0, 0);
%         app.ui.btn.raweeg.Tooltip = 'Hide Raw Unfiltered EEG';
%         app.ui.btn.raweeg.BackgroundColor = 'k';
%       else
%         app.szplot.hideEEG(app.ui.ax.eeg, 'raweeg');
%         app.ui.btn.raweeg.Tooltip = 'Show Raw Unfiltered EEG';
%         app.ui.btn.raweeg.BackgroundColor = app.BGCOLOR;     
%       end          
%     end
    
    function toggleFiltEEG(app, src, event)
%       if app.ui.btn.filteeg.Value
%         app.ui.btn.filteeg.Tooltip = 'Hide Filtered EEG';
%         app.ui.btn.filteeg.BackgroundColor = app.szplot.cmap.eeg(1,:);
        app.szplot.showEEG(app.ui.ax.eeg, 'filteeg', ...
          app.ui.btn.hpeeg.Value * 20, ...
          app.ui.btn.lpeeg.Value * 100);
%       else
%         app.szplot.hideEEG(app.ui.ax.eeg, 'filteeg');
%         app.ui.btn.filteeg.Tooltip = 'Show Filtered EEG';
%         app.ui.btn.filteeg.BackgroundColor = app.BGCOLOR;        
%       end            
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
%     end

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

    % Value changed function: SzEEGHighpassButton
    function toggleEEGhpass(app, src, event)
      if app.ui.btn.hpeeg.Value
        set(app.ui.btn.hpeeg, app.TOGGLED_STYLE{:});
        app.ui.btn.hpeeg.Tooltip = 'Disable 20Hz high-pass';
      else
        set(app.ui.btn.hpeeg, app.UNTOGGLED_STYLE{:});
        app.ui.btn.hpeeg.Tooltip = 'Activate 20Hz high-pass';
      end            
      app.toggleFiltEEG();
%       app.toggleRmstimEEG();      
    end

    % Value changed function: SzEEGLowpassButton
    function toggleEEGlpass(app, src, event)
      if app.ui.btn.lpeeg.Value
        set(app.ui.btn.lpeeg, app.TOGGLED_STYLE{:});
        app.ui.btn.lpeeg.Tooltip = 'Disable 100Hz low-pass';
      else
        set(app.ui.btn.lpeeg, app.UNTOGGLED_STYLE{:});
        app.ui.btn.lpeeg.Tooltip = 'Activate 100Hz low-pass';
      end            
      app.toggleFiltEEG();
%       app.toggleRmstimEEG();      
    end        

    % Value changed function: SzNormSpectroButton
    function toggleNormSpectro(app, src, event)
      if app.ui.btn.normspc.Value
        set(app.ui.btn.normspc, app.TOGGLED_STYLE{:});
        app.ui.btn.normspc.Tooltip = 'Show original Spectrogram';
      else
        set(app.ui.btn.normspc, app.UNTOGGLED_STYLE{:});
        app.ui.btn.normspc.Tooltip = 'Show normalized Spectrogram';
      end            
%       app.toggleRmstimSpectro();
      app.szplot.showSpectro(app.ui.ax.spc, 'base', app.ui.btn.normspc.Value);
    end

    function togglePulsoColormap(app, src, event)      
      if app.ui.btn.cmappls.Value
        set(app.ui.btn.cmappls, app.TOGGLED_STYLE{:}, 'Tooltip', 'Plot +/- Pulsogram signal');
        cmap = inferno(256);
        cmap = [flipud(cmap); cmap];
        colormap(app.ui.ax.pls,cmap);
      else
        set(app.ui.btn.cmappls, app.UNTOGGLED_STYLE{:}, 'Tooltip', 'Plot Pulsogram magnitude');
        colormap(app.ui.ax.pls, [0 0 0; inferno]);
      end            
    end

    function togglePulsolpass(app, src, event)      
      if app.ui.btn.lppls.Value
        set(app.ui.btn.lppls, app.TOGGLED_STYLE{:},   'Tooltip', 'Disable Pulsogram lowpass');
      else
        set(app.ui.btn.lppls, app.UNTOGGLED_STYLE{:}, 'Tooltip', 'Actiave Pulsogram lowpass');
        colormap(app.ui.ax.pls, [0 0 0; inferno]);
      end            
      
      % Replot pulso
      sniplen = str2double(app.ui.btn.mspls.String);
      xl = xlim(app.ui.ax.pls);
      app.plotPulso(sniplen);      
      enableDefaultInteractivity(app.ui.ax.pls);
      axtoolbar(app.ui.ax.pls,'default');
      app.ui.ax.pls.Interactions = [panInteraction zoomInteraction dataTipInteraction];       
      xlim(app.ui.ax.pls, xl);    
      app.updateTimeMarker();      
      
    end

    
    function togglePowerLine(app, src, event, label)
      value = src.Value;
      app.szplot.setPowerLineWidth(app.ui.ax.pow, 0.5 + 3*value, label, value);      
    end
    
    function togglePhotometry(app, src, event, label)
      mode  = src.UserData;
      color = src.BackgroundColor;
      
      switch mode
        case 0    % Next mode = normal (2)
          app.szplot.showPhotometry(app.ui.ax.phm, label);
          src.UserData = 2;
        case 1    % Next mode = hide (0)
          app.szplot.hidePhotometry(app.ui.ax.phm, label);
          app.szplot.setPhotometryColor(app.ui.ax.phm, color, label)
          src.UserData = 0;
        case 2    % Next mode = highlight (3)
          src.UserData = 3;
          app.szplot.setPhotometryWidth(app.ui.ax.phm, 5, label, 1);      
        case 3    % Next mode = turn gray (1)
          app.szplot.setPhotometryColor(app.ui.ax.phm, [0.7 0.7 0.7], label)
          app.szplot.setPhotometryWidth(app.ui.ax.phm, 2, label, 0);
          src.UserData = 1;
      end      
      
    end
    
    function toggleEEG(app, src, event, label)
      mode  = src.UserData;
      color = src.BackgroundColor;
      
      switch mode
        case 0    % Next mode = normal (2)
          app.szplot.showEEG(app.ui.ax.eeg, label);
          src.UserData = 2;
        case 1    % Next mode = hide (0)
          app.szplot.hideEEG(app.ui.ax.eeg, label);
          app.szplot.setEEGColor(app.ui.ax.eeg, color, label, 0)
          src.UserData = 0;
        case 2    % Next mode = highlight (3)
          src.UserData = 3;
          app.szplot.setEEGColor(app.ui.ax.eeg, color, label, 1)
        case 3    % Next mode = turn gray (1)
          app.szplot.setEEGColor(app.ui.ax.eeg, [0.7 0.7 0.7], label, -1)
          src.UserData = 1;
      end      
      
    end
    
%     function hideshowPhotometry(app, src, event, label)
%       if src.Checked
%         app.szplot.hidePhotometry(app.ui.ax.phm, label);
%       else
%         app.szplot.showPhotometry(app.ui.ax.phm, label);
%       end
%       src.Checked = ~src.Checked;
%     end
    
    function scalePhotometry(app, src, event, label, scale)
      app.szplot.scaleSinglePhotom(app.ui.ax.phm, scale, label);
    end
    
    function updatePowerLines(app, starttime)
      if isfieldT(app.szdat,'Burst') % || ismember('Burst',app.szdat.Properties.VariableNames)
        bidx = find(app.szdat.Burst.onset < starttime,1,'last');
        if ~isempty(bidx)
          starttime = app.szdat.Burst.onset(bidx)-5;
        end
      end
      app.szplot.anchorPowerLines(app.ui.ax.pow, starttime);
    end    

    function updateTimeMarker(app, src, event, marker)
      label = [];
      if exist('marker','var')
        switch marker
          case {'otime'}
            label = 'starttime';
          case {'ptime'}
            label = 'paroxysmal';
          case {'btime'}
            label = 'behavior';
          case {'gtime'}
            label = 'begen';
          case {'etime'}
            label = 'endtime';
          case {'custom1'}
            label = 'custom1';
          case {'custom2'}
            label = 'custom2';
          case {'custom3'}
            label = 'custom3';
          case {'custom4'}
            label = 'custom4';
        end
      end
      if ~isempty(label)
        app.szplot.updateMarker(label, app.ui.num.(marker).Value);
      else 
        % update all
        app.szplot.updateMarker('starttime',  app.ui.num.otime.Value);
        app.szplot.updateMarker('paroxysmal', app.ui.num.ptime.Value);
        app.szplot.updateMarker('behavior',   app.ui.num.btime.Value);
        app.szplot.updateMarker('begen',      app.ui.num.gtime.Value);
        app.szplot.updateMarker('endtime',    app.ui.num.etime.Value);
        app.szplot.updateMarker('custom1',    app.ui.num.etime.Value);
        app.szplot.updateMarker('custom2',    app.ui.num.etime.Value);
        app.szplot.updateMarker('custom3',    app.ui.num.etime.Value);
        app.szplot.updateMarker('custom4',    app.ui.num.etime.Value);
      end
      drawnow();
    end
    
    % Value changed function: SzScoreBoardButton
    function toggleScoreTable(app, src, event)
      height = 40 + 18*(size(app.ui.tbl.scoretable.Data,1));
      app.ui.lay.mainplots2.Heights(1) = height * app.ui.btn.scoretable.Value;        
    end
    
    function selectScoreTableCell(app, src, event)
      app.ui.tbl.scoretable.UserData = event.Indices;
    end
    
    function deletScoreTag(app, src, event)
      if isempty(app.ui.tbl.scoretable.UserData), return; end
          % no selected index
          
      tagrow  = app.ui.tbl.scoretable.UserData(1,1);
      tagname = app.szdat.szviewerapp.ScoreBoard.Tag(tagrow);
      
      % Cannot delete this tag
      if strcmp(tagname,'_DBTABLE')
        errordlg('"_DBTABLE" tag entry cannot be deleted.','Delete Score');
        return;
      end
      
      % User confirmation
      resp = questdlg( ...
        sprintf('Are you sure you want to permanently delete "%s" Scoreboard entry?',tagname), 'Delete', ...
        'Yes','No','No');
      if ~strcmp(resp,'Yes'), return; end
      
      % Lock seizure file and delete score
      isok = app.lockSeizureFile(app.szdat.SeizureID);
      if isok
        pbar = waitbar(0.5, 'Saving ScoreBoard update ...', 'WindowStyle', 'modal');
        app.szdat = app.db.deleteScore(app.szdat, tagname);        
        app.ui.lst.scoretag.String = cellstr(app.szdat.szviewerapp.ScoreBoard.Tag);
        app.setScoreTag('_DBTABLE');
        app.setScoreTable();
        app.unlockSeizureFile();
        notify(app, 'SeizureUpdate');
        close(pbar);
      end
      
    end
    
    % Button pushed function: SzReviewVideoButton
    function openVideo(app, src, event)
      
      if isfieldT(app.szdat,'EpochStart__sec') && app.szdat.EpochStart__sec ~= 0
        starttime = app.szdat.EpochStart__sec;
      else
        starttime = app.szdat.OnsetPatternStart__sec;
      end      
      tdtfolder = app.db.getSeizureBlockPath(app.szdat.SeizureID);
      sunlab.szdb.SunLabExcelDb.openVideo(tdtfolder, starttime);      
      
    end
    
    function deleteSeizure(app, src, event)
      szid = app.szdat.SeizureID;      
      resp = questdlg(...
        sprintf('Are you sure you want to permanently delete "%s"?',szid), 'Delete', ...
        'Yes','Cancel','Cancel');
      if ~strcmp(resp,'Yes'), return; end      
      
      isok = app.lockSeizureFile(szid);
      if ~isok, return; end
      
      pbar = waitbar(0.5, 'Deleting seizure files ...', 'WindowStyle', 'modal');
      isok = app.db.deleteSeizure(szid);
      notify(app, 'SeizureUpdate');
      
      if isok
        msgbox(sprintf('%s deleted. Plots will close.',szid),'Delete Seizure','modal');
        closereq;
      else
        errordlg(sprintf('Problems deleting %s. Maybe, get Spencer?',szid),'Delete Seizure');
      end              
      close(pbar);

    end
       
    % Button pushed function: SzReviewUnlockButton
    function toggleScoreBoardLock(app, src, event)
      switch app.ui.btn.szlock.Value
        case 1
          isok = app.lockSeizureFile(app.szdat.SeizureID);
          if isok
            app.loadSeizure(app.db.reloadSeizure(app.szdat));  % reload latest file content
            app.ui.btn.szlock.CData    = app.loadicon('Reset_16.png');
            app.ui.btn.szlock.Tooltip  = 'Reset Scoreboard values and Lock';
            app.ui.btn.szlock.UserData = 1;
            app.setScoreLock(false);
          else
            app.ui.btn.szlock.Value = 0;
          end
          
        case 0
          process = true;
          if ~isempty(app.ui.btn.szlock.UserData)
            resp = questdlg( ...
              'Scoreboard values will be reset. Continue?', 'Reset', ...
              'Continue', 'Cancel', 'Cancel');
            process = strcmp(resp,'Continue');
          end
          if process
            app.setScoreLock(true);
            app.unlockSeizureFile();
            app.setScoreTag(app.ui.lst.scoretag.String{app.ui.lst.scoretag.Value})
            app.ui.btn.szlock.CData    = app.loadicon('locked_16.png');
            app.ui.btn.szlock.Tooltip  = 'Unlock to edit ScoreBoard';
            app.ui.btn.szlock.UserData = [];
          end
      end
    end
    

    function isok = lockSeizureFile(app, szid)
      % 1. Current lock from different id, release 
      % 2. Current lock frome same id, same key, ok
      % 3. Current lock frome same id, different key, ask for override
      % 4. No current lock or override, obtain lock
      
      % Current lock from different id, release
      if ~isempty(app.szlock) && ~strcmp(app.szlock.szid, szid)
        app.db.unlockSeizureFile(szid);
      end
      
      % Current lock frome same id, same key, ok
      existing_lock = app.db.getSeizureLockFile(szid);
      if ~isempty(app.szlock) && app.szlock.key == existing_lock.key
        isok = true;
        return;
      end        
      
      % Current lock frome same id, different key, ask for override
      if ~isempty(existing_lock)
        resp = questdlg( ...
          {sprintf('Lock file for "%s" already exist (%s).', szid{1}, existing_lock.date), ...
           'Somebody may be reviewing the same seizure or it could be an abandoned lock.', ...
           'Override?'}, 'Lock', 'Override', 'Cancel', 'Cancel');
        if strcmp(resp,'Cancel')
          isok = false;
          return;     % cancelled by user          
        end
      end
       
      % Obtain lock
      app.szlock = app.db.lockSeizureFile(szid, randi(999999), true);      
      isok = ~isempty(app.szlock);
      if ~isok
        errordlg(sprintf('Unable to obtain lock for %s.', szid), 'Error');
      end
      
    end
    

    function isok = unlockSeizureFile(app)
      % 1. No lock file, ok
      % 2. Lock file contains different key, ask override
      
      isok = true;
      if isempty(app.szlock), return; end
      
      existing_lock = app.db.getSeizureLockFile(app.szlock.szid);      
      if existing_lock.key ~= app.szlock.key
        resp = questdlg( ...
          {sprintf('Lock file for "%s" has a different key (%d vs %d).', szid, key, app.szlock.key), ...
           'Lock may be overridden by another user.', 'Override?'}, ...
           'Lock', 'Override', 'Cancel', 'Cancel');
        if strcmp(resp,'Cancel')
          isok = false;
          return;  % cancelled by user
        end
      end
      
      app.db.unlockSeizureFile(app.szlock.szid);
      app.szlock = [];
      
    end    
    

    function setScoreLock(app, lock)
      
      app.ui.lst.scoretag.Enable  = app.ENABLE(lock);
      app.ui.btn.delscore.Enable  = app.ENABLE(lock);
      
      unlock = ~lock;
      app.ui.lst.chan.Enable      = app.ENABLE(unlock);
      app.ui.lst.rscore.Enable    = app.ENABLE(unlock);
      app.ui.txt.sznotes.Enable   = app.ENABLE(unlock);
      app.ui.btn.savescore.Enable = app.ENABLE(unlock);
      app.ui.lst.sztype.Enabled   = unlock;
      app.ui.lst.szend.Enabled    = unlock;
      app.ui.num.otime.Enabled    = unlock;
      app.ui.num.ptime.Enabled    = unlock;
      app.ui.num.btime.Enabled    = unlock;
      app.ui.num.gtime.Enabled    = unlock;
      app.ui.num.etime.Enabled    = unlock;

      % Context menu items
      [app.ui.mnu.eeg.mark.Enable] = deal(unlock);
      [app.ui.mnu.phm.mark.Enable] = deal(unlock);
      [app.ui.mnu.pls.mark.Enable] = deal(unlock);
      [app.ui.mnu.spc.mark.Enable] = deal(unlock);
      [app.ui.mnu.pow.mark.Enable] = deal(unlock);

    end
    
    function saveScore(app, src, event)
      
      % Save score
      tagname = app.ui.lst.scoretag.String{app.ui.lst.scoretag.Value};
      if strcmp(tagname, '_DBTABLE')
        tagname = 'YOUR_INITIALS';
      end

      resp = inputdlg({'Save as ScoreBoard Tag:','Replace "_DBTABLE" values (1=Yes):'}, 'Save', 1, {tagname,'1'});
      if isempty(resp) || isempty(resp{1}), return; end

      pbar = waitbar(0.5, 'Saving ScoreBoard update ...', 'WindowStyle', 'modal');
      
      rs = app.ui.lst.rscore.String{app.ui.lst.rscore.Value};
      rs = str2double(strtok(rs));
      
      score = struct();
      score.SeizureID              = string(app.szdat.SeizureID);
      score.Tag                    = string(upper(resp{1}));
      score.OnsetChan              = app.ui.lst.chan.Value - 1;
      score.SeizureType            = string(app.ui.lst.sztype.SelectedItem);
      score.SzEndType              = string(app.ui.lst.szend.SelectedItem);
      score.RacineScore            = rs;
      score.OnsetPatternStart__sec = app.ui.num.otime.Value;
      score.ParoxysmalStart__sec   = app.ui.num.ptime.Value;
      score.BehaviorStart__sec     = app.ui.num.btime.Value;
      score.BehaviorGeneralize__sec= app.ui.num.gtime.Value;
      score.EndTime__sec           = app.ui.num.etime.Value;
      score.ModifiedDate           = datetime();
      score.SzNotes                = string(app.ui.txt.sznotes.String);      
      if score.RacineScore <= 0
        score.BehaviorStart__sec   = -1;
      end
      if score.RacineScore <= 2
        score.BehaviorGeneralize__sec = -1;
      end
      score = struct2table(score);
      % Save custom markers
      
      
      isok = app.lockSeizureFile(app.szdat.SeizureID);
      if ~isok, return; end
      try
        overwrite_sztable = ~isempty(resp{2}) && resp{2}(1) == '1';
        [app.szdat, isok] = app.db.addSzDatScore(app.szdat, score, overwrite_sztable);
        if ~isok
          error('addScore failed.');
        end          
      catch Error
        Error.getReport()
        errordlg('Error occurred when saving ScoreBoard. What do I do?? Maybe Spencer knows ...','Save Score');
        close(pbar);
        return;
      end              
      
      % Finalize
      app.ui.lst.scoretag.String = cellstr(app.szdat.szviewerapp.ScoreBoard.Tag);
      app.setScoreTag(score.Tag(end));      
      app.setScoreTable();
      
      app.ui.btn.szlock.UserData = [];
      app.ui.btn.szlock.Value    = 0;
      app.toggleScoreBoardLock();
      
      notify(app, 'SeizureUpdate');
      
      close(pbar);      
    end
    
    function setTimeMarker(app, src, event, ax, marker)
      curpt = get(ax,'CurrentPoint');
      if isfield(app.ui.num,marker)
        app.ui.num.(marker).Value = curpt(1);
      else  % custom markers
        % Move line and edit comment
      end
    end
    
    function setSpectroHz(app, src, event)
      val = str2double(app.ui.btn.hzspc.String);
      switch val
        case 400
          % switch to 80
          maxhz = 200;
        case 80
          % switch to 200
          maxhz = 400;
        otherwise
          % switch to 400
          maxhz = 80;          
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
    
    function toggleSpectroGamma(app, src, evt)
      gamma = app.ui.sld.gamspc.Value/100;
      curmap = app.ui.btn.cmapspc.UserData;      
      if curmap == "hot"
        colormap(app.ui.ax.spc,sunlab.utils.fake_cmap_gamma(@hot,256,gamma));
      else
        colormap(app.ui.ax.spc,sunlab.utils.fake_cmap_gamma(@jet,256,gamma));
      end
    end
    
    function toggleSpectroColormap(app, src, evt)
      curmap = app.ui.btn.cmapspc.UserData;      
      if curmap == "jet"
        app.ui.btn.cmapspc.UserData = "hot";
        app.ui.btn.cmapspc.CData    = app.loadicon('jetmap.png');
        app.ui.btn.cmapspc.Tooltip  = 'Change to JET spectromap';
        
      else
        app.ui.btn.cmapspc.UserData = "jet";
        app.ui.btn.cmapspc.CData    = app.loadicon('hotmap.png');
        app.ui.btn.cmapspc.Tooltip  = 'Change to HOT spectromap';
      end
      app.toggleSpectroGamma();
    end
    
    function scfg = plotSpectro(app, maxhz)
%       scfg = struct('spwin__s',1/3,'spovl__pc',7/8*100,'movwin__s',1,'getnew',false, 'hotkeys', 'hgvc[]');
          % Elapsed time is 2.350594 seconds.
%       scfg = struct('spwin__s',1,'spovl__pc',14/15*100,'movwin__s',1,'getnew',false, 'hotkeys', 'hgvc[]');
          % Elapsed time is 4.514088 seconds.
      scfg = struct('spwin__s',4/3,'spovl__pc',15/16*100,'movwin__s',1,'getnew',false, 'hotkeys', 'hgvc[]');
      scfg.maxhz  = maxhz;
      scfg.wfilt2 = [2,1];
%       scfg.qlim  = [1e-4 0.999];
      H = app.szplot.plotSpectro(app.ui.ax.spc, scfg);
      app.ui.mnu.spc.mark = app.addMarkerContextMenus(app.ui.ax.spc);   
      if app.szplot.is_multichan
        yl = ylim(app.ui.ax.spc);
        if numel(H.ch_offset) > 2
          yl(1) = H.ch_offset(end-2);
        else
          yl(1) = H.ch_offset(end-1);
        end
        ylim(app.ui.ax.spc,yl);          
      end      
%       H.spectroplot.ContextMenu = app.ui.ax.spc.ContextMenu;
%       app.toggleRmstimSpectro();
      app.szplot.showSpectro(app.ui.ax.spc, 'base', app.ui.btn.normspc.Value);
      app.toggleSpectroGamma();
    end
    
    function setPulsoLength(app, src, event)    
      val = str2double(app.ui.btn.mspls.String);
      switch val
        case 50
          % switch to 100
          sniplen = 100;
        case 100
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
    
    function plotPulso(app, sniplen)            
      
      % Plot pulsogram
%       if isfieldT(app.szdat,'Pulse')  % ismember('Pulse',app.szdat.Properties.VariableNames)         
        lpass = app.ui.btn.lppls.Value * 0.5;        
        cfg = struct('chan', 0, 'sniplen__ms', sniplen, 'smooth__sec', lpass, 'hotkeys', 'hgvc[]');
        if isfieldT(app.szdat,'Pulse')
          cfg.pulso_mode = "stim";
        else
          cfg.pulso_mode   = "findpeaks";
          cfg.findpeaks_ch = 1;
          cfg.findpeaks_bandpass__hz = [12 60];
          cfg.snip_offset__ms = 10;
        end
        H = app.szplot.plotPulso(app.ui.ax.pls, cfg);
        app.ui.mnu.pls.mark = app.addMarkerContextMenus(app.ui.ax.pls);   
        if app.szplot.is_multichan
          yl = ylim(app.ui.ax.pls);
          if numel(H.ch_offset) > 2
            yl(1) = H.ch_offset(end-2);
          else
            yl(1) = H.ch_offset(end-1);
          end
          ylim(app.ui.ax.pls,yl);          
        end
        app.ui.lay.mainplots2.Heights(5) = -2;
        app.togglePulsoColormap();
%       else        
%         cla(app.ui.ax.pls);
%         app.ui.lay.mainplots.Heights(4) = 0;
%       end
      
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
    
    function setXrange(app, src, evt)
      xstart = app.ui.num.xstart.Value;
      xend   = app.ui.num.xend.Value;
      xlim(app.ui.ax.stim, [xstart xend]);
    end

    function updateXrangeCtrls(app, src, evt)
      app.ui.num.xstart.Value = evt.NewLimits(1);
      app.ui.num.xend.Value   = evt.NewLimits(2);
    end

    function setAxesHeights(app, src, evt)
      axheights = struct();
      axheights.Stim_Axis = app.ui.lay.mainplots2.Heights(2);
      axheights.EEG_Axis  = app.ui.lay.mainplots2.Heights(3);
      axheights.Photometry_Axis  = app.ui.lay.mainplots2.Heights(4);
      axheights.Pulsogram_Axis   = app.ui.lay.mainplots2.Heights(5);
      axheights.Spectrogram_Axis = app.ui.lay.mainplots2.Heights(6);
      axheights.PowerLines_Axis  = app.ui.lay.mainplots2.Heights(7);
      axheights.HFO_Axis         = app.ui.lay.mainplots2.Heights(8);
      axheights.Negative_Values  = 'Use negative values to set size by "proportions"';
      P = PropPane(axheights, 'Set Axes Heights');
      if ~P.isok, return; end

      app.ui.lay.mainplots2.Heights(2:8) = ...
        [P.Params.Stim_Axis, P.Params.EEG_Axis, P.Params.Photometry_Axis, ...
         P.Params.Pulsogram_Axis, P.Params.Spectrogram_Axis, ...
         P.Params.PowerLines_Axis, P.Params.HFO_Axis];
    end
    
  end
  
  
end