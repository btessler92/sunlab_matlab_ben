classdef SzViewer6 < handle
  
  properties (Constant)
    VERSION = 'SzViewer v6.3.4 2026.3.13';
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
    
    ONPLOT_STYLE    = {'FontWeight', 'bold',   'FontAngle', 'Italic', 'ForegroundColor', 'w', 'BackgroundColor', 'k'};
    OFFPLOT_STYLE   = {'FontWeight', 'normal', 'FontAngle', 'normal', 'ForegroundColor', 'k', 'BackgroundColor', [0.8 0.8 0.8]};
    
    DB_CHAN_LABEL   = {'Ch1','Ch2','Ch3','Ch4','Ch5','Ch6','Ch7','Ch8','Ch9','Ch10','Ch11','Ch12','Ch13','GCa','RCa','GCa2','RCa2'};
    
    RACINE_SCALE   = { ...
      '-9  - Keep, but not a seizure.', ...
      '-2  - Delete seizure.', ...
      '-1  - Not scored yet.', ...
      ' 0  - No behavioral change.', ...
      ' 1  - Sudden behavioral arrest or sudden motion.', ...
      ' 2  - Head nodding, severe jarring of head, chewing, mouth nibbling.', ...
      ' 3  - Tail extension, forelimb clonus, involuntary forelimb shake.' ...
      ' 4  - Rearing, bucking, strong hindlimb clonus.', ...
      ' 5  - Loss of balance, falling, clonus on side, short dashes, small jumps.', ...
      ' 6  - Running continuously, violent jumping, multiple rearing + falling.', ...
      ' 7  - Hindlimb extension.', ...
    };

    TAB_PANE_ENABLE = 0;
  end
    
  properties (SetAccess=protected)
    ui;
    db;
    szdat;
    szplot;
    szlock;   
    powcfg;
    pulsogram;
    linkaxesY;
    linkaxesX;
    is_valid logical = false;
    error    string  = "";
  end
  
  events
    SeizureUpdate
  end
  
  methods
    function app = SzViewer6(db, szid, varargin)
      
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
      app.toggleScoreBoardLock();
      app.is_valid = true;
      
    end
    
    function setScoreTag(app, tagname, ~)
      
      if ishandle(tagname)
        tagname = tagname.String{tagname.Value};
      end
      
      tagname = string(tagname);      
      
      BASE_FIELDS = ["SzOnsetType","SzEndType","SzNote","FoxtailChs","RacineScore","DivergentPoint__sec","ParoxysmalStart__sec","BehaviorStart__sec","BehaviorGeneralize__sec","EndTime__sec"];
      BASE_TYPE   = ["text",       "text",     "text",  "value",     "value",      "timing",             "timing",              "timing",            "timing",                 "timing"];
      szscore = table(BASE_FIELDS', BASE_TYPE', 'VariableNames', {'ScoreName','ScoreType'}, 'RowNames', BASE_FIELDS');
      szscore.ScoreText(:)      = "-";
      szscore.ScoreValue(:)     = nan;
      szscore.ScoreTime__sec(:) = -1;
      szscore.DBTABLE(:)        = false;
      szscore.ScoreValue('RacineScore') = -1;
%       szscore.ScoreValue('FoxtailChs')  = 001100110011;
      switch tagname
        case "_DBTABLE"
          szscore.ScoreText('SzOnsetType')  = app.szdat.SzOnsetType;
          szscore.ScoreText('SzEndType')    = app.szdat.SzEndType;
          szscore.ScoreValue('FoxtailChs')  = app.szdat.FoxtailChs;
          szscore.ScoreValue('RacineScore') = app.szdat.RacineScore;          
          szscore.ScoreTime__sec('DivergentPoint__sec')     = app.szdat.DivergentPoint__sec;
          szscore.ScoreTime__sec('ParoxysmalStart__sec')    = app.szdat.ParoxysmalStart__sec;
          szscore.ScoreTime__sec('BehaviorStart__sec')      = app.szdat.BehaviorStart__sec;
          szscore.ScoreTime__sec('BehaviorGeneralize__sec') = app.szdat.BehaviorGeneralize__sec;
          szscore.ScoreTime__sec('EndTime__sec')            = app.szdat.EndTime__sec;
          
          % All other fields
          szfields = setdiff(app.szdat.Properties.VariableNames,szscore.ScoreName);
          szfields = intersect(szfields, app.szdat.szviewerapp.ScoreBoard2.ScoreName);
          warning off
          for ff = 1:numel(szfields)
            if isstring(app.szdat.(szfields{ff}))
              szscore.ScoreName(end+1) = string(szfields{ff});
              szscore.ScoreType(end)   = "text";
              szscore.ScoreText(end)   = app.szdat.(szfields{ff});
            elseif isnumeric(app.szdat.(szfields{ff})) && isscalar(app.szdat.(szfields{ff})) && endsWith(szfields{ff},'__sec')
              szscore.ScoreName(end+1) = string(szfields{ff});
              szscore.ScoreType(end)   = "timing";
              szscore.ScoreTime__sec(end)  = app.szdat.(szfields{ff});
            elseif isnumeric(app.szdat.(szfields{ff})) && isscalar(app.szdat.(szfields{ff}))
              szscore.ScoreName(end+1) = string(szfields{ff});
              szscore.ScoreType(end)   = "value";
              szscore.ScoreValue(end)  = app.szdat.(szfields{ff});
            elseif isdatetime(app.szdat.(szfields{ff})) && isscalar(app.szdat.(szfields{ff}))
              szscore.ScoreName(end+1) = string(szfields{ff});
              szscore.ScoreType(end)   = "text";
              szscore.ScoreText(end)   = char(app.szdat.(szfields{ff}));
            end
          end
          warning on
          szscore.DBTABLE(:) = true;
          szscore.Properties.RowNames = szscore.ScoreName;
                    
        case "_BLINDSTART"
          
        otherwise    
          sb2 = app.szdat.szviewerapp.ScoreBoard2(app.szdat.szviewerapp.ScoreBoard2.UserID == tagname,:);
          sb2 = sortrows(sb2,'ModifiedDate','descend');
          [~,idx] = unique(sb2.ScoreName,'first');
          sb2 = sb2(idx,szscore.Properties.VariableNames);
          sb2.Properties.RowNames = sb2.ScoreName;
          missing_fields = setdiff(szscore.ScoreName, sb2.ScoreName);
          szscore = [sb2; szscore(missing_fields,:)];
      end
      
      % Corrections
      if isnan(szscore.ScoreTime__sec('ParoxysmalStart__sec'))
        szscore.ScoreTime__sec('ParoxysmalStart__sec') = szscore.ScoreTime__sec('DivergentPoint__sec');
      end      
      if isnan(szscore.ScoreValue('RacineScore'))
        szscore.ScoreValue('RacineScore') = -1;
      elseif szscore.ScoreValue('RacineScore') >= 7
        szscore.ScoreValue('RacineScore') = 7;
      end      
      if ismissing(szscore.ScoreText('SzOnsetType')) || szscore.ScoreText('SzOnsetType') == "" || szscore.ScoreText('SzOnsetType') == "Unclassified"
        szscore.ScoreText('SzOnsetType') = "-";
      end
      if ismissing(szscore.ScoreText('SzEndType')) || szscore.ScoreText('SzEndType') == ""
        szscore.ScoreText('SzEndType') = "-";
      end
      
      app.ui.lst.scoretag.Value      = find(strcmp(app.ui.lst.scoretag.String,tagname));
      app.ui.lst.sztype.SelectedItem = char(szscore.ScoreText('SzOnsetType'));
      app.ui.lst.szend.SelectedItem  = char(szscore.ScoreText('SzEndType'));
      app.ui.num.otime.Value         = szscore.ScoreTime__sec('DivergentPoint__sec');
      app.ui.num.ptime.Value         = szscore.ScoreTime__sec('ParoxysmalStart__sec');
      app.ui.num.etime.Value         = szscore.ScoreTime__sec('EndTime__sec');                       
      app.ui.lst.rscore.Value        = find(startsWith(strtrim(app.ui.lst.rscore.String),num2str(szscore.ScoreValue('RacineScore'))));
      
      if isnan(szscore.ScoreTime__sec('BehaviorStart__sec'))
        app.ui.num.btime.Value = Inf;
      else
        app.ui.num.btime.Value = szscore.ScoreTime__sec('BehaviorStart__sec');
      end
      if isnan(szscore.ScoreTime__sec('BehaviorGeneralize__sec'))
        app.ui.num.gtime.Value = Inf;
      else
        app.ui.num.gtime.Value = szscore.ScoreTime__sec('BehaviorGeneralize__sec');
      end

      fxchan = fliplr(num2str(szscore.ScoreValue('FoxtailChs')));
      fxchan = find(fxchan == '1');
      [app.ui.chk.foxtail.Value] = deal(0);
      [app.ui.chk.foxtail(fxchan).Value] = deal(1);
            
      % Update custom scores
      custom_fields = setdiff(szscore.ScoreName, BASE_FIELDS);
      szcustom = szscore(custom_fields,{'DBTABLE','ScoreName','ScoreTime__sec','ScoreValue','ScoreText','ScoreType'});
      szcustom = sortrows(szcustom,{'ScoreTime__sec','ScoreName'});
      szcustom.DBTABLE = szcustom.DBTABLE == 1;
      warning off
      szcustom = convertvars(szcustom, @isstring, 'char');
      warning on
      szcustom_ = table2cell(szcustom);
      app.ui.tbl.scorecustom.Data = szcustom_; 
      
      if app.ui.lay.scoretabs.SelectedTab == app.ui.tab.scoreedit
         app.plotUserCustomScores();
      end
      
      % Update plot
%       app.updatePowerRanges(szscore.DivergentPoint__sec);
    end
        
    function plotUserCustomScores(app)
      dat = app.ui.tbl.scorecustom.Data;
      dat = dat(:,[2,3,6]);
      
      % Filter out the following
      DO_NOT_PLOT = {'Duration__sec','Epoch1__sec'};
      mask = ismember(dat(:,1), DO_NOT_PLOT);
      mask = mask | startsWith(dat(:,1),'seg_');
      dat = dat(~mask,:);
      
      dat = [repmat({''}, size(dat,1), 1), dat];
      app.initCustomMarkers(dat);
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
%       app.setScoreTag("_DBTABLE");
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
    
    function loadSeizure(app, szdat, varargin)
      if isempty(szdat) || isempty(app.db), return; end
      
      if ischar(szdat) || isstring(szdat)
        szid  = szdat;
        szdat = app.db.loadSeizure(szid);
        if isempty(szdat)
          errordlg(sprintf('%s file cannot be found. See Spencer.',szid),'Load Seizure');
          return;
        end
      elseif isstruct(szdat)
        if isfield(szdat,'ScoreBoard')  % legacy field stuffing up struct2table
          szdat = rmfield(szdat,'ScoreBoard');
        end
        szdat = struct2table(szdat);
      end

      % Corrections
      if ~isfieldT(szdat, 'OnsetChan')
        szdat.OnsetChan = 0;
      end
      if isempty(szdat.SzOnsetType) && szdat.SzOnsetType == ""
        szdat.SzOnsetType = "Unclassified";
      else
        szdat.SzOnsetType = string(szdat.SzOnsetType);
      end
      if isempty(szdat.SzEndType) && szdat.SzEndType == ""
        szdat.SzEndType = "-";
      else
        szdat.SzEndType = string(szdat.SzEndType);
      end

      % % % strip Raw data
      % % EEG_FIELDS = {'EEG','EEG2','EEG3','EEG4','EEG5','EEG6','EEG7','EEG8','EEG9','EEG10','EEG11','EEG12'};
      % % eegfields = intersect(szdat.Properties.VariableNames, EEG_FIELDS);
      % % for ff = 1:numel(eegfields)
      % %   szdat.(eegfields{ff}) = szdat.(eegfields{ff})(:,{'EEG_filt'});
      % % end       
      
      app.szdat = szdat;   
    end
    
    function fillUISeizureInfo(app)
      app.ui.fig.Name            = [char(app.szdat.SeizureID), ' - ', app.VERSION, ' ', char(app.szplot.mode)];
      app.ui.txt.szid.String     = app.szdat.SeizureID; 
%       app.ui.txt.sznotes.String  = app.szdat.SzNotes;
      app.ui.lst.scoretag.Value  = 1;
      app.ui.lst.scoretag.String = ['_DBTABLE';'_BLINDSTART';cellstr(unique(app.szdat.szviewerapp.ScoreBoard2.UserID))]; 
      app.ui.lst.chan.Value      = app.szdat.OnsetChan+1;   

      if isfieldT(app.szdat,'Epoch') %|| (istable(app.szdat) && ismember('Epoch',app.szdat.Properties.VariableNames))
        app.ui.txt.epoch.String = ['Ep',num2str(app.szdat.Epoch)]; 
      else
        app.ui.txt.epoch.String = '';
      end
      
      % Score Notes and Table
      app.setSzNotes();
      app.setScoreTable();  % + Plots markers
      
      % Channel labels
      nchan = app.szplot.data.nChan;
      if app.szplot.mode == "PCA"
        chfields = "Ch" + (1:nchan)';
        chlabel  = "PC" + (1:nchan)';
        pclabel  = chlabel;

        % Workout PC representative channel
        pccoeff = app.szplot.data.PCAcoeff;
        pcch_match = matchpairs(abs(pccoeff),-1000,'max');
        plotorder  = pcch_match(:,1);
        match_     = sortrows(pcch_match);
        pcmap      = match_(:,2);
        for ii = 1:numel(chlabel)          
          if ismember(chfields(plotorder(ii)), app.szdat.Properties.VariableNames) && app.szdat.(chfields(plotorder(ii))) ~= ""
            chlabel(ii) = chlabel(ii) + " (" + app.szdat.(chfields(plotorder(ii))) + ")";
          else
            chlabel(ii) = chlabel(ii) + " (" + chfields(plotorder(ii)) + ")";
          end
          % Make coefficient sign always positive for the matched channel
          if pccoeff(plotorder(ii),ii) < 0
            pccoeff(:,ii) = -pccoeff(:,ii);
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
          B = bar(app.ui.ax.chcoeff(ii), 1:nchan, pccoeff(ii,:));
          B.FaceColor = 'flat';
          B.CData(pcmap(ii),:) = [1 0 0];
          ylabel(app.ui.ax.chcoeff(ii), chlabel3(ii));          
          if ii == numel(chlabel2)
            set(app.ui.ax.chcoeff(ii), 'XTick', 1:nchan, 'XTickLabel', pclabel, 'YTickLabel', []);
          else
            set(app.ui.ax.chcoeff(ii), 'XTick', 1:nchan, 'XTickLabel', [], 'YTickLabel', []);
          end
          B = barh(app.ui.ax.pccoeff(ii), 1:nchan, pccoeff(:,pcmap(ii)));
          B.FaceColor = 'flat';
          B.CData(ii,:) = [1 0 0];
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
      cmap = num2cell(app.szplot.chlabel.cmap(app.szplot.chlabel.plotorder,:),2);
      [app.ui.btn.eegch(1:nchan).BackgroundColor] = deal(cmap{1:nchan});
      [app.ui.btn.eegch(nchan+1:end).Visible] = deal('off');
      app.ui.lay.Vbtns_eeg.Heights(nchan+2:12) = 0;
      
      % raw eeg
      app.ui.btn.raweeg.Value = 0;
      if app.szplot.has_raweeg
        app.ui.btn.raweeg.Enable = 'on';
      else
        app.ui.btn.raweeg.Enable = 'off';
      end

   end
    
    function initUI(app)
      
      sunlabroot = which('sunlab.app.SzViewer6');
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
      ui.lay.main       = uix.HBoxFlex('Parent', ui.fig,            'Padding', 15, 'Spacing', 10);
      ui.lay.sideplots  = uix.VBox    ('Parent', ui.lay.main,       'Padding',  0, 'Spacing', 10);
      ui.lay.mainplots  = uix.VBox    ('Parent', ui.lay.main,       'Padding',  0, 'Spacing',  0);
      ui.lay.mainplotsH = uix.GridFlex('Parent', ui.lay.mainplots,  'Padding',  0, 'Spacing',  5);
      ui.lay.mainplotsV = uix.VBoxFlex('Parent', ui.lay.mainplots,  'Padding',  0, 'Spacing',  5);
      ui.lay.axcontrol  = uix.HBox    ('Parent', ui.lay.mainplots,  'Padding',  0, 'Spacing',  3);
      ui.lay.scorepane0 = uix.HBox    ('Parent', ui.lay.main,       'Padding',  0, 'Spacing', 10);
                          uix.Empty   ('Parent', ui.lay.scorepane0);
      ui.lay.scorepane  = uix.VBox    ('Parent', ui.lay.scorepane0, 'Padding',  0, 'Spacing', 10);
      ui.lay.scorepane0.Widths = [5, -1];
      ui.lay.mainplots.Heights = [0, -1, 22];           
      ui.lay.main.Widths       = [0, -1, 330];           
      
      app.ui = ui;
%       app.initUITop();
      app.initUIScorePane();
      app.initUIPlots();
      if app.szplot.mode == "PCA"
        app.initUI_PCAplots();
      end
      
      warning on;
    end
            
    
    function initUIScorePane(app)
      ui = app.ui;

      % Main Panel
      ui.lay.szinfo      = uix.HBox ('Parent',ui.lay.scorepane);
      ui.lay.scorenotes  = uix.VBox ('Parent',ui.lay.scorepane);
                           uicontrol('Parent',ui.lay.scorepane, 'Style', 'edit', 'BackgroundColor', 'k');                           
      ui.lay.scoretabs   = uitabgroup('Parent',ui.lay.scorepane, 'SelectionChangedFcn', @app.changeScoreTab);
      ui.tab.scoresall   = uitab(ui.lay.scoretabs,'Title','All Scores');
      ui.tab.scoreedit   = uitab(ui.lay.scoretabs,'Title','Edit Scores');
      ui.lay.scorepane.Heights = [28,100,1,-1];
            
      % Disable all Score Tabs at start to prevent change focus
      % (enable in toggleScoreBoardLock-->setScoreLock())
      if app.TAB_PANE_ENABLE
        drawnow;
        jtabgroup = findjobj(ui.lay.scoretabs,'class','MJTabbedPane');
        jtabgroup.setEnabledAt(0,0);
        jtabgroup.setEnabledAt(1,0);
      end
      
      % Header
      ui.btn.delsz   = uicontrol('Parent', ui.lay.szinfo, 'Style', 'pushbutton', 'CData',  app.loadicon('trash_16.png'), 'Callback', @app.deleteSeizure, 'Enable', 'off'); 
                       uix.Empty('Parent', ui.lay.szinfo); 
      ui.txt.szid    = uicontrol('Parent', ui.lay.szinfo, 'Style', 'edit',       'String', 'SeizureID', 'Enable', 'inactive', 'FontWeight', 'bold', 'FontSize', 10, 'ForegroundColor', 'w', 'BackgroundColor', 'k'); 
      ui.txt.epoch   = uicontrol('Parent', ui.lay.szinfo, 'Style', 'edit',       'String', 'Ep00',      'Enable', 'inactive', 'FontWeight', 'bold'); 
      ui.lay.szinfo.Widths = [30, 4, -1, 40];
      
      % Notes table
      ui.tbl.scorenotes  = uitable  ('Parent',ui.lay.scorenotes, 'FontSize', 7, 'CellSelectionCallback', @app.selectSzNotesCell);
      ui.lay.scorenotes2 = uix.HBox ('Parent',ui.lay.scorenotes);
      ui.lay.scorenotes.Heights = [-1 22];

                          uix.Empty('Parent', ui.lay.scorenotes2);
      ui.btn.addnote    = uicontrol('Parent', ui.lay.scorenotes2, 'Style', 'pushbutton', 'String', 'Add Note',    'Callback', @app.addSzNote,    'Enable', 'off');
      ui.btn.editnote   = uicontrol('Parent', ui.lay.scorenotes2, 'Style', 'pushbutton', 'String', 'Edit Note',   'Callback', @app.editSzNote,   'Enable', 'off');
      ui.btn.deletenote = uicontrol('Parent', ui.lay.scorenotes2, 'Style', 'pushbutton', 'String', 'Delete Note', 'Callback', @app.deleteSzNote, 'Enable', 'off');
      ui.lay.scorenotes2.Widths = [-1 70 70 70];
      
      ui.tbl.scorenotes.ColumnName   = {' ','Notes'};
      ui.tbl.scorenotes.ColumnFormat = {'char','char'};
      ui.tbl.scorenotes.ColumnWidth  = {30, 282};
      ui.tbl.scorenotes.RowName      = {};
      ui.tbl.scorenotes.Data = {'ABC','Seizure notes';
                                'DEF', '-';};      
      app.ui = ui;
      app.initUIScoreEditPane();
      app.initUIAllScoresPane();
    end
    
    function initUIScoreEditPane(app)
      ui = app.ui;
            
      % Single user Tab
      ui.lay.scoreedit   = uix.VBox ('Parent',ui.tab.scoreedit, 'Padding',10, 'Spacing',7);
      ui.lay.scorectrls1 = uix.HBox ('Parent',ui.lay.scoreedit, 'Padding',0, 'Spacing',5);
                           uicontrol('Parent',ui.lay.scoreedit, 'Style', 'edit', 'BackgroundColor', 'k');
      ui.lay.scorectrls2 = uix.HBox ('Parent',ui.lay.scoreedit, 'Padding',0, 'Spacing',5);
      ui.lay.scorectrls3 = uix.Grid ('Parent',ui.lay.scoreedit, 'Padding',0, 'Spacing',5);
                           uicontrol('Parent',ui.lay.scoreedit, 'Style', 'edit', 'BackgroundColor', 'k');
      ui.lay.scorectrls4 = uix.Grid ('Parent',ui.lay.scoreedit, 'Padding',0, 'Spacing',5);
      ui.lay.scorectrls5 = uix.HBox ('Parent',ui.lay.scoreedit, 'Padding',0, 'Spacing',5);
                           uicontrol('Parent',ui.lay.scoreedit, 'Style', 'edit', 'BackgroundColor', 'k');
      ui.lay.scorectrls6 = uix.HBox ('Parent',ui.lay.scoreedit, 'Padding',0, 'Spacing',5);
      ui.tbl.scorecustom = uitable  ('Parent',ui.lay.scoreedit, 'CellSelectionCallback', @app.selectCustomScoreCell, 'CellEditCallback', @app.editCustomScoreCell);
      ui.lay.scoreedit.Heights = [22 1 22 34 1 49 22 1 22 -1];
            
      % User drop-down
      ui.lab.scoretag   = uicontrol  ('Parent', ui.lay.scorectrls1, 'Style', 'text',         'String', 'Scorer:', app.LABEL_STYLE{:}); 
      ui.lst.scoretag   = uicontrol  ('Parent', ui.lay.scorectrls1, 'Style', 'popupmenu',    'String', {'Tag1','Tag2'},               'Callback', @app.setScoreTag); 
      ui.btn.szlock     = uicontrol  ('Parent', ui.lay.scorectrls1, 'Style', 'togglebutton', 'CData',  app.loadicon('locked_16.png'), 'Callback', @app.toggleScoreBoardLock); 
      ui.btn.savescore  = uicontrol  ('Parent', ui.lay.scorectrls1, 'Style', 'pushbutton',   'CData',  app.loadicon('file_save.png'), 'Callback', @app.saveScore); 
                          uix.Empty  ('Parent', ui.lay.scorectrls1);
      ui.btn.delscore   = uicontrol  ('Parent', ui.lay.scorectrls1, 'Style', 'pushbutton',   'CData',  app.loadicon('delete.png'),    'Callback', @app.deleteScoreTag);      
      ui.lay.scorectrls1.Widths = [45,100,25,25,-1,25];      
      
      % Seizure Type drop-down
      ui.lab.sztype     = uicontrol  ('Parent', ui.lay.scorectrls2, 'Style', 'text',         'String', 'Type:',  app.LABEL_STYLE{:}); 
      ui.lst.sztype     = uicomponent('Parent', ui.lay.scorectrls2, 'Style', 'JComboBox'); 
      ui.lab.szend      = uicontrol  ('Parent', ui.lay.scorectrls2, 'Style', 'text',         'String', 'End:',  app.LABEL_STYLE{:}); 
      ui.lst.szend      = uicomponent('Parent', ui.lay.scorectrls2, 'Style', 'JComboBox'); 
      ui.lay.scorectrls2.Widths  = [45, -1, 30 -1];      

      % Set up Seizure Type JCombo
      sztypelist = unique(["-"; string(app.SZTYPELIST(:)); app.db.szdb.SzOnsetType]);
      sztypelist = sztypelist(sztypelist ~= "");
      ui.lst.sztype.Model    = javax.swing.DefaultComboBoxModel(sztypelist);
      ui.lst.sztype.Editable = 1;

      % Set up Seizure End Type JCombo
      sztypelist = unique(["-"; string(app.SZENDLIST(:)); app.db.szdb.SzEndType]);
      sztypelist = sztypelist(sztypelist ~= "");
      ui.lst.szend.Model    = javax.swing.DefaultComboBoxModel(sztypelist);
      ui.lst.szend.Editable = 1;
      
      % Foxtail channel selection
      ui.lab.foxtail     = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'text',         'String', 'Foxtail:',  app.LABEL_STYLE{:}); 
                           uix.Empty ('Parent', ui.lay.scorectrls3);
      ui.chk.foxtail(1)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(2)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(3)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(4)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(5)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(6)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(7)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(8)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(9)  = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(10) = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(11) = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.chk.foxtail(12) = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'checkbox'); 
      ui.lab.foxtail1    = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'text', 'String', 'Ch1-6',  'HorizontalAlignment','left'); 
      ui.lab.foxtail2    = uicontrol ('Parent', ui.lay.scorectrls3, 'Style', 'text', 'String', 'Ch7-12', 'HorizontalAlignment','left'); 
      ui.lay.scorectrls3.Widths  = [45, 15*ones(1,6) -1];      
      ui.lay.scorectrls3.Heights = [15, 15];   
      ui.chk.foxtail = ui.chk.foxtail([1 3 5 7 9 11 2 4 6 8 10 12]);
      
      % Timing 
      ui.lab.otime      = uicontrol  ('Parent', ui.lay.scorectrls4, 'Style', 'text',         'String', 'D:', 'BackgroundColor', [0.7 0.7 0.7], app.LABEL_STYLE{:}, 'Tooltip', 'Divergent Point'); 
      ui.lab.btime      = uicontrol  ('Parent', ui.lay.scorectrls4, 'Style', 'text',         'String', 'B:', 'BackgroundColor', 'm', app.LABEL_STYLE{:}, 'Tooltip', 'Behavior Start'); 
      ui.num.otime      = uicomponent('Parent', ui.lay.scorectrls4, 'Style', 'JSpinner');
      ui.num.btime      = uicomponent('Parent', ui.lay.scorectrls4, 'Style', 'JSpinner');
      
      ui.lab.ptime      = uicontrol  ('Parent', ui.lay.scorectrls4, 'Style', 'text',         'String', 'P:', 'BackgroundColor', 'g', app.LABEL_STYLE{:}, 'Tooltip', 'Paroxysmal Point'); 
      ui.lab.gtime      = uicontrol  ('Parent', ui.lay.scorectrls4, 'Style', 'text',         'String', 'G:', 'BackgroundColor', 'r', app.LABEL_STYLE{:}, 'Tooltip', 'Behavior Generalization Point'); 
      ui.num.ptime      = uicomponent('Parent', ui.lay.scorectrls4, 'Style', 'JSpinner'); 
      ui.num.gtime      = uicomponent('Parent', ui.lay.scorectrls4, 'Style', 'JSpinner');

      ui.lab.etime      = uicontrol  ('Parent', ui.lay.scorectrls4, 'Style', 'text',         'String', 'E:',  app.LABEL_STYLE{:}); 
                          uix.Empty  ('Parent', ui.lay.scorectrls4);
      ui.num.etime      = uicomponent('Parent', ui.lay.scorectrls4, 'Style', 'JSpinner');
      
      ui.lay.scorectrls4.Heights = 22*ones(2,1);
      ui.lay.scorectrls4.Widths  = [20, -1, 20, -1, 15, -1];
      
      app.formatJSpinner(ui.num.otime, 999999, -1, Inf, 0.1, '.00', {@app.updateTimeMarker, 'otime'});
      app.formatJSpinner(ui.num.ptime, 0, -1, Inf, 0.1, '.00', {@app.updateTimeMarker, 'ptime'});
      app.formatJSpinner(ui.num.btime, 0, -1, Inf, 0.1, '.00', {@app.updateTimeMarker, 'btime'});
      app.formatJSpinner(ui.num.gtime, 0, -1, Inf, 0.1, '.00', {@app.updateTimeMarker, 'gtime'});
      app.formatJSpinner(ui.num.etime, 0, -1, Inf, 0.1, '.00', {@app.updateTimeMarker, 'etime'});
      
      % Racine score
      rs_tooltip = join(app.RACINE_SCALE,char(10));
      ui.lab.rscore     = uicontrol  ('Parent', ui.lay.scorectrls5, 'Style', 'text',       'String', 'Rs:', 'Tooltip', rs_tooltip, app.LABEL_STYLE{:}); 
      ui.lst.rscore     = uicontrol  ('Parent', ui.lay.scorectrls5, 'Style', 'popupmenu',  'String', app.RACINE_SCALE, 'Tooltip', rs_tooltip);      
      ui.btn.getvid     = uicontrol  ('Parent', ui.lay.scorectrls5, 'Style', 'pushbutton', 'CData',  app.loadicon('To_Video_Display_16.png'), 'Callback', @app.openVideo); 
      ui.lay.scorectrls5.Widths = [20,-1,25];      
                  
      % Custom marker table
      ui.lab.timestep   = uicontrol  ('Parent', ui.lay.scorectrls6, 'Style', 'text', 'String', 'Selected Score:', 'HorizontalAlignment', 'right');
      ui.num.timestep   = uicomponent('Parent', ui.lay.scorectrls6, 'Style', 'JSpinner'); 
      ui.lab.timestep2  = uicontrol  ('Parent', ui.lay.scorectrls6, 'Style', 'text', 'String', 'sec', 'HorizontalAlignment', 'left');
                          uix.Empty  ('Parent', ui.lay.scorectrls6);
      ui.btn.addcustom  = uicontrol  ('Parent', ui.lay.scorectrls6, 'Style', 'pushbutton', 'CData', app.loadicon('add_event_listener_16.png'), 'Tooltip', 'Add Score Item', 'Callback', @app.addCustomScore);
      ui.btn.delcustom  = uicontrol  ('Parent', ui.lay.scorectrls6, 'Style', 'pushbutton', 'CData', app.loadicon('remove_child_16.png'),       'Tooltip', 'Delete Selected Items',    'Callback', @app.deleteCustomScore);
      ui.lay.scorectrls6.Widths = [105, 75, 20, -1 22 22];

      app.formatJSpinner(ui.num.timestep, 0, -1, Inf, 0.1, '.00', {@app.stepCustomScoreTime});
      
      
      ui.tbl.scorecustom.ColumnName   = {'DB','Name','Time','Value','Text','Type'};
      ui.tbl.scorecustom.ColumnFormat = {'logical','char','long g','numeric','char',{'text','value','timing'}};
      ui.tbl.scorecustom.ColumnWidth  = {20, 90, 50, 40, 60, 35};
      ui.tbl.scorecustom.ColumnEditable = false;
      ui.tbl.scorecustom.RowName      = {};
      ui.tbl.scorecustom.Data = {true,'CustomText',        0, 0, 'custom', 'text';
                                 true,'CustomValue',       0,-9, '',       'value';
                                 true,'CustomTime', 333333.3, 0, '',       'timing';};
                                         
      app.ui = ui;
    end
    
    function initUIAllScoresPane(app)
      ui = app.ui;
      
      ui.lay.scoresall   = uix.VBox ('Parent',ui.tab.scoresall, 'Padding',10, 'Spacing',5);
      ui.lay.allscores1  = uix.HBox ('Parent',ui.lay.scoresall, 'Padding',0, 'Spacing',5);
      ui.tbl.scoretable  = uitable  ('Parent',ui.lay.scoresall, 'FontSize', 7, 'CellEditCallback', @app.plotSelectedScores, 'CellSelectionCallback', @app.selectScoreTableCells);
      ui.lay.scoresall.Heights  = [22 -1];
      
      % Controls
      ui.btn.sbmakedb  = uicontrol('Parent', ui.lay.allscores1, 'Style', 'pushbutton', 'String', '*DB', 'Tooltip', 'Make selected items _DBTABLE values', 'Callback', @app.setDbtableFlag, 'Enable', 'off'); 
                         uix.Empty('Parent', ui.lay.allscores1);
      ui.lab.sbshow    = uicontrol('Parent', ui.lay.allscores1, 'Style', 'text',       'String', 'Show:', app.LABEL_STYLE{:}); 
      ui.lst.sbshow    = uicontrol('Parent', ui.lay.allscores1, 'Style', 'popupmenu',  'String', {'<hide all>','<custom>','_ALL','_DBTABLE'}, 'Value', 4, 'Callback', @app.showAllScorePlots, 'Enable', 'off'); 
      ui.lst.marklbl   = uicontrol('Parent', ui.lay.allscores1, 'Style', 'popupmenu',  'String', {'no labels','V labels','H labels'}, 'Value', 1, 'Callback', @app.showAllScorePlots, 'Enable', 'on'); 
      ui.lay.allscores1.Widths = [30 -1 40 80 67];
      
      % Score table
      ui.tbl.scoretable.ColumnName   = {' ',' ','Name','Time','Value','Text','Type'};
      ui.tbl.scoretable.ColumnFormat = {'char','logical','char','long g','numeric','char',{'text','value','timing'}};
      ui.tbl.scoretable.ColumnWidth  = {30, 15, 90, 50, 40, 60, 35};
      ui.tbl.scoretable.ColumnEditable = [false, true, false, false, false, false, false];
      ui.tbl.scoretable.RowName      = {};
      ui.tbl.scoretable.Data = {'*ABC',true,'SzOnsetType', 0,0,'LVF',   'text';
                                '*ABC',true,'SzEndType',   0,0,'abrupt','text';
                                '*ABC',true,'OnsetChan',   0,12,'',     'value';
                                '*ABC',true,'RacineScore', 0,-9,'',     'value';
                                '*ABC',true,'DivergentPoint__sec',    999999.9,0,'','timing';
                                '*ABC',true,'ParoxysmalStart__sec',   888888.8,0,'','timing';
                                '*ABC',true,'BehaviorStart__sec',     777777.7,0,'','timing';
                                '*ABC',true,'BehaviorGeneralize__sec',666666.6,0,'','timing';
                                '*ABC',true,'EndTime__sec',           555555.5,0,'','timing';};   
                              
      app.ui = ui;
    end
    
    function initUIPlots(app)
      ui = app.ui;
      
      % Horizontal layout
      for ii = 1:5
        ui.lay.plotsH(1,ii) = uix.VBox('Parent', ui.lay.mainplotsH, 'Padding', 0, 'Spacing', 0);
        ui.lay.plotsH(2,ii) = uix.VBox('Parent', ui.lay.mainplotsH, 'Padding', 0, 'Spacing', 0);
        ui.lay.plotsH(3,ii) = uix.VBox('Parent', ui.lay.mainplotsH, 'Padding', 0, 'Spacing', 0);
        ui.lay.plotsH(3,ii).ContextMenu = uicontextmenu(app.ui.fig);
        uimenu(ui.lay.plotsH(3,ii).ContextMenu, 'Text', 'Move Photometry Here', 'MenuSelectedFcn', {@app.movePhotomAx, ii});
      end
      ui.lay.mainplotsH.Widths  = [-1 -1 -1 -1 -1];
      ui.lay.mainplotsH.Heights = [12 -2 0];
      
      % Plot sections
      ui.lay.plot_stim  = uix.Grid('Parent', ui.lay.mainplotsV, 'Padding', 0, 'Spacing', 7, 'Tag', 'stm');
      ui.lay.plot_eeg   = uix.Grid('Parent', ui.lay.mainplotsV, 'Padding', 0, 'Spacing', 7, 'Tag', 'eeg');
      ui.lay.plot_phm   = uix.Grid('Parent', ui.lay.mainplotsV, 'Padding', 0, 'Spacing', 7, 'Tag', 'phm');
      ui.lay.plot_pls   = uix.Grid('Parent', ui.lay.mainplotsV, 'Padding', 0, 'Spacing', 7, 'Tag', 'pls');
      ui.lay.plot_spc   = uix.Grid('Parent', ui.lay.mainplotsV, 'Padding', 0, 'Spacing', 7, 'Tag', 'spc');
      ui.lay.plot_pow   = uix.Grid('Parent', ui.lay.mainplotsV, 'Padding', 0, 'Spacing', 7, 'Tag', 'pow');
      ui.lay.plot_hfo   = uix.Grid('Parent', ui.lay.mainplotsV, 'Padding', 0, 'Spacing', 7, 'Tag', 'hfo');      
            
      % Axis control
      ui.lab.xctrl       = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'text', 'String', 'X:'); 
      ui.num.xstart      = uicomponent('Parent', ui.lay.axcontrol, 'Style', 'JSpinner'); 
      ui.lab.xctrl2      = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'text', 'String', '-'); 
      ui.num.xend        = uicomponent('Parent', ui.lay.axcontrol, 'Style', 'JSpinner'); 
                           uix.Empty  ('Parent', ui.lay.axcontrol);
      ui.btn.showStim    = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'togglebutton', 'Value', 1, 'String', 'Stim',         'Tooltip', 'Hide/Show Stimulation Plot',   'Callback', {@app.hideshowPlot,"stm"}, app.ONPLOT_STYLE{:});
      ui.btn.showEEG     = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'togglebutton', 'Value', 1, 'String', 'EEG',          'Tooltip', 'Hide/Show EEG Plot',           'Callback', {@app.hideshowPlot,"eeg"}, app.ONPLOT_STYLE{:});
      ui.btn.showPhotom  = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'togglebutton', 'Value', 1, 'String', 'Photometry',   'Tooltip', 'Hide/Show Photometry Plot',    'Callback', {@app.hideshowPlot,"phm"}, app.ONPLOT_STYLE{:});
      ui.btn.showPulso   = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'togglebutton', 'Value', 1, 'String', 'Pulsogram',    'Tooltip', 'Hide/Show Pulsogram Plot',     'Callback', {@app.hideshowPlot,"pls"}, app.ONPLOT_STYLE{:});
      ui.btn.showSpectro = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'togglebutton', 'Value', 1, 'String', 'Spectrogram',  'Tooltip', 'Hide/Show Spectrogram Plot',   'Callback', {@app.hideshowPlot,"spc"}, app.ONPLOT_STYLE{:});
      ui.btn.showPower   = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'togglebutton', 'Value', 1, 'String', 'Power Ranges', 'Tooltip', 'Hide/Show Power Ranges Plot',  'Callback', {@app.hideshowPlot,"pow"}, app.ONPLOT_STYLE{:});
      ui.btn.showHFO     = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'togglebutton', 'Value', 1, 'String', 'HFO',          'Tooltip', 'Hide/Show HFO Plot',           'Callback', {@app.hideshowPlot,"hfo"}, app.ONPLOT_STYLE{:});
      ui.btn.Vaxes       = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'pushbutton', 'CData', app.loadicon('plotpicker-spa.png'),   'Tooltip', 'Configure Vertical Plot Arrangement',   'Callback', @app.setVAxes);
      ui.btn.Haxes       = uicontrol  ('Parent', ui.lay.axcontrol, 'Style', 'pushbutton', 'CData', app.loadicon('plotpicker-slice.png'), 'Tooltip', 'Configure Horizontal Plot Arrangement', 'Callback', @app.setHAxes);
      ui.lay.axcontrol.Widths = [15, 60, 5, 60, -1, 40, 40, 80, 80, 80, 90, 40, 30, 30];
      
      app.formatJSpinner(ui.num.xstart, 100000, -1, Inf, 10, '0', {@app.setXrange});
      app.formatJSpinner(ui.num.xend,   100000, -1, Inf, 10, '0', {@app.setXrange});
      
      % Axis and controls
      for ii = 1:size(ui.lay.plotsH,2)
        [ui.ax.stimH(ii), ui.lay.axstimH(ii)] = app.initax(ui.lay.plotsH(1,ii), 0, 0, 9, 'Tag', 'StimAxes');
        ui.lay.axstimH(ii).Visible = 'off';
      end
      [ui.ax.stim, ui.lay.axstim] = app.initax(ui.lay.plot_stim, 75, 0, 0, 'Tag', 'StimAxes');
      ui.lay.Hbtns_stim = uix.HBox('Parent', ui.lay.plot_stim, 'Padding',  0, 'Spacing', 2);
      ui.lay.Vbtns_stim = uix.VBox('Parent', ui.lay.plot_stim, 'Padding',  0, 'Spacing', 2);
      ui.lay.plot_stim.Widths  = [-1,30];
      ui.lay.plot_stim.Heights = [-1,0];

      [ui.ax.eeg, ui.lay.axeeg]   = app.initax(ui.lay.plot_eeg, 75, 15, 0, 'Tag', 'EEGAxes');
      ui.lay.Hbtns_eeg = uix.HBox('Parent', ui.lay.plot_eeg, 'Padding',  0, 'Spacing', 2);
      ui.lay.Vbtns_eeg = uix.VBox('Parent', ui.lay.plot_eeg, 'Padding',  0, 'Spacing', 2);
      ui.lay.plot_eeg.Widths  = [-1,30];
      ui.lay.plot_eeg.Heights = [-1,0];
      
      [ui.ax.phm, ui.lay.axphm]   = app.initax(ui.lay.plot_phm, 75, 5,  0, 'Tag', 'PhotomAxes', 'XTickLabel', {});
      ui.lay.Hbtns_phm = uix.HBox('Parent', ui.lay.plot_phm, 'Padding',  0, 'Spacing',  2);
      ui.lay.Vbtns_phm = uix.VBox('Parent', ui.lay.plot_phm, 'Padding',  0, 'Spacing',  2);
      ui.lay.plot_phm.Widths  = [-1,30];
      ui.lay.plot_phm.Heights = [-1,0];

      [ui.ax.pls, ui.lay.axpls]   = app.initax(ui.lay.plot_pls, 75, 5,  0, 'Tag', 'PulsoAxes', 'XTickLabel', {}, 'Color', 'k');
      ui.lay.Hbtns_pls = uix.HBox('Parent', ui.lay.plot_pls, 'Padding',  0, 'Spacing',  2);
      ui.lay.Vbtns_pls = uix.VBox('Parent', ui.lay.plot_pls, 'Padding',  0, 'Spacing',  2);
      ui.lay.plot_pls.Widths  = [-1,30];
      ui.lay.plot_pls.Heights = [-1,0];
      
      [ui.ax.spc, ui.lay.axspc]   = app.initax(ui.lay.plot_spc, 75, 5,  0, 'Tag', 'SpectroAxes', 'XTickLabel', {});
      ui.lay.Hbtns_spc = uix.HBox('Parent', ui.lay.plot_spc, 'Padding',  0, 'Spacing',  2);
      ui.lay.Vbtns_spc = uix.VBox('Parent', ui.lay.plot_spc, 'Padding',  0, 'Spacing',  2);
      ui.lay.plot_spc.Widths  = [-1,30];
      ui.lay.plot_spc.Heights = [-1,0];

      [ui.ax.pow, ui.lay.axpow]   = app.initax(ui.lay.plot_pow, 75, 5, 0, 'Tag', 'PowerAxes', 'XTickLabel', {});
      ui.lay.Hbtns_pow = uix.HBox('Parent', ui.lay.plot_pow,  'Padding',  0, 'Spacing',  2);
      ui.lay.Vbtns_pow = uix.VBox('Parent', ui.lay.plot_pow,  'Padding',  0, 'Spacing',  2);
      ui.lay.plot_pow.Widths = [-1,30];
      ui.lay.plot_pow.Heights = [-1,0];

      [ui.ax.hfo, ui.lay.axhfo]   = app.initax(ui.lay.plot_hfo, 75, 1, 0);
      ui.lay.Hbtns_hfo = uix.HBox('Parent', ui.lay.plot_hfo, 'Padding',  0, 'Spacing',  2);
      ui.lay.Vbtns_hfo = uix.VBox('Parent', ui.lay.plot_hfo, 'Padding',  0, 'Spacing',  2);
      ui.lay.plot_hfo.Widths  = [-1,30];
      ui.lay.plot_hfo.Heights = [-1,0];
            
      % Set up layout sizes
      ui.cfg.mainplots = table();
      ui.cfg.mainplots.Tag    = ["stm","eeg","phm","pls","spc","pow","hfo"]';
      ui.cfg.mainplots.Height = [   22,   -3,   -1,   -2,   -2,   -1,   -1]';
      ui.cfg.mainplots.Width  = [   12, -1.2,   -1,   -1,   -1,   -1,   -1]';      
      ui.cfg.mainplots.Show   = [ true, true, true, true, true, true, true]';      
      ui.cfg.mainplots.Handle = [ui.lay.plot_stim, ui.lay.plot_eeg, ui.lay.plot_phm, ui.lay.plot_pls, ui.lay.plot_spc, ui.lay.plot_pow, ui.lay.plot_hfo]';
      ui.cfg.mainplots.AxLay  = [ui.lay.axstim, ui.lay.axeeg, ui.lay.axphm, ui.lay.axpls, ui.lay.axspc, ui.lay.axpow, ui.lay.axhfo]';
      ui.cfg.mainplots.Ax     = [ui.ax.stim, ui.ax.eeg, ui.ax.phm, ui.ax.pls, ui.ax.spc, ui.ax.pow, ui.ax.hfo]';
      ui.cfg.mainplots.Properties.RowNames = ui.cfg.mainplots.Tag;
      ui.lay.mainplotsV.Heights = ui.cfg.mainplots.Height;
      
      app.ui = ui;
%       app.initUIScoreTable();
      app.initUIPlotCtrl();
    end    
    
    function initUIPlotCtrl(app)
      ui = app.ui;
      
      % EEG controls
      ui.btn.raweeg    = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'togglebutton', 'String', 'Filt', 'Tooltip', 'Toggle to show Raw TDT EEG', 'BackgroundColor', 'w', 'Callback', @app.toggleRawEEG);
      ui.btn.eegch(1)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch1',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(1,:),  'Callback', {@app.toggleEEG, 'Ch1'});
      ui.btn.eegch(2)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch2',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(2,:),  'Callback', {@app.toggleEEG, 'Ch2'});
      ui.btn.eegch(3)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch3',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(3,:),  'Callback', {@app.toggleEEG, 'Ch3'});
      ui.btn.eegch(4)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch4',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(4,:),  'Callback', {@app.toggleEEG, 'Ch4'});
      ui.btn.eegch(5)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch5',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(5,:),  'Callback', {@app.toggleEEG, 'Ch5'});
      ui.btn.eegch(6)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch6',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(6,:),  'Callback', {@app.toggleEEG, 'Ch6'});
      ui.btn.eegch(7)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch7',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(7,:),  'Callback', {@app.toggleEEG, 'Ch7'});
      ui.btn.eegch(8)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch8',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(8,:),  'Callback', {@app.toggleEEG, 'Ch8'});
      ui.btn.eegch(9)  = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch9',  'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(9,:),  'Callback', {@app.toggleEEG, 'Ch9'});
      ui.btn.eegch(10) = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch10', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(10,:), 'Callback', {@app.toggleEEG, 'Ch10'});
      ui.btn.eegch(11) = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch11', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(11,:), 'Callback', {@app.toggleEEG, 'Ch11'});
      ui.btn.eegch(12) = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch12', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(12,:), 'Callback', {@app.toggleEEG, 'Ch12'});
      ui.btn.eegch(13) = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'pushbutton', 'String', 'Ch13', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.eeg(13,:), 'Callback', {@app.toggleEEG, 'Ch13'});
      ui.spc.btns_eeg  = uix.Empty('Parent', ui.lay.Vbtns_eeg);
      ui.btn.lpeeg     = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'togglebutton', 'String', 'lp', 'Tooltip', 'Activate 100Hz low-pass', 'Callback', @app.toggleEEGlpass);
      ui.btn.hpeeg     = uicontrol('Parent', ui.lay.Vbtns_eeg, 'Style', 'togglebutton', 'String', 'hp', 'Tooltip', 'Activate 20Hz high-pass', 'Callback', @app.toggleEEGhpass);
      ui.spc.btns_eegb = uix.Empty('Parent', ui.lay.Vbtns_eeg); 
      ui.lay.Vbtns_eeg.Heights = [22, 18*ones(1,13) -1 22 22 11];
      
      % Photometry controls
      ui.btn.gcamp1    = uicontrol('Parent', ui.lay.Vbtns_phm, 'Style', 'pushbutton', 'String', 'G1', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.gcamp,  'Tooltip', 'GCaMP1', 'Callback', {@app.togglePhotometry, 'GCaMP'});
      ui.btn.gcamp2    = uicontrol('Parent', ui.lay.Vbtns_phm, 'Style', 'pushbutton', 'String', 'G2', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.gcamp2, 'Tooltip', 'GCaMP2', 'Callback', {@app.togglePhotometry, 'GCaMP2'});
      ui.btn.rcamp1    = uicontrol('Parent', ui.lay.Vbtns_phm, 'Style', 'pushbutton', 'String', 'R1', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.rcamp,  'Tooltip', 'RCaMP1', 'Callback', {@app.togglePhotometry, 'RCaMP'});
      ui.btn.rcamp2    = uicontrol('Parent', ui.lay.Vbtns_phm, 'Style', 'pushbutton', 'String', 'R2', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.rcamp2, 'Tooltip', 'RCaMP2', 'Callback', {@app.togglePhotometry, 'RCaMP2'});
      ui.lay.Vbtns_phm.Heights = [18 18 18 18];
      ui.btn.gcamp1.ContextMenu = app.getPhotometryContextMenu('gcamp');
      ui.btn.gcamp2.ContextMenu = app.getPhotometryContextMenu('gcamp2');
      ui.btn.rcamp1.ContextMenu = app.getPhotometryContextMenu('rcamp');
      ui.btn.rcamp2.ContextMenu = app.getPhotometryContextMenu('rcamp2');

      % Pulsogram controls
      ui.spc.btns_pls  = uix.Empty('Parent', ui.lay.Vbtns_pls);
      ui.btn.mspls     = uicontrol('Parent', ui.lay.Vbtns_pls, 'Style', 'pushbutton',   'String', '50', 'BackgroundColor', 'w', 'Callback', @app.setPulsoLength, 'Tooltip', 'Toggle pulse snippet length (ms)');
      ui.btn.onsetpls  = uicontrol('Parent', ui.lay.Vbtns_pls, 'Style', 'togglebutton', 'String', '><', 'Callback', @app.drawPulsoRespDelay, 'Tooltip', 'Estimate Puls Response Delay');
%       ui.btn.refpls    = uicontrol('Parent', ui.lay.Vbtns_pls, 'Style', 'togglebutton', 'String', '--', 'Callback', @app.drawPulsoRef, 'Tooltip', 'Show horizontal reference line');
      ui.spc.btns_plsb = uix.Empty('Parent', ui.lay.Vbtns_pls); 
      ui.btn.lppls     = uicontrol('Parent', ui.lay.Vbtns_pls, 'Style', 'togglebutton', 'String', 'lp',   app.UNTOGGLED_STYLE{:}, 'Callback', @app.togglePulsolpass,    'Tooltip', 'Activate Pulsogram lowpass');
      ui.btn.cmappls   = uicontrol('Parent', ui.lay.Vbtns_pls, 'Style', 'togglebutton', 'String', 'abs',  app.UNTOGGLED_STYLE{:}, 'Callback', @app.togglePulsoColormap, 'Tooltip', 'Plot Pulsogram magnitude');
      ui.spc.btns_plsc = uix.Empty('Parent', ui.lay.Vbtns_pls); 
      ui.lay.Vbtns_pls.Heights = [-1 22 22 -1 22 22 1];
      ui.line.pls = [];
      
      ui.btn.onsetpls.ContextMenu = uicontextmenu(app.ui.fig);
      uimenu(ui.btn.onsetpls.ContextMenu, 'Text', 'Recalculate Response Delay', 'MenuSelectedFcn', {@app.drawPulsoRespDelay, true});
      uimenu(ui.btn.onsetpls.ContextMenu, 'Text', 'Adjust Response Delay',      'MenuSelectedFcn', @app.adjustPulsoRespDelay);
      ui.mnu.savedelay = uimenu(ui.btn.onsetpls.ContextMenu, 'Text', 'Save Response Delay',        'MenuSelectedFcn', @app.savePulsoRespDelay, 'separator', 'on');      
      
      % Spectrogram controls
      ui.spc.btns_spc  = uix.Empty  ('Parent', ui.lay.Vbtns_spc);
      ui.btn.hzspc     = uicontrol  ('Parent', ui.lay.Vbtns_spc, 'Style', 'pushbutton',   'String', '200', 'BackgroundColor', 'w', 'Callback', @app.setSpectroHz, 'Tooltip', 'Toggle max frequency (Hz)');
%       ui.btn.refspc    = uicontrol  ('Parent', ui.lay.Vbtns_spc, 'Style', 'togglebutton', 'String', '--',  'Callback', @app.drawSpectroRef, 'Tooltip', 'Show horizontal reference line');
      ui.spc.btns_spc2 = uix.Empty  ('Parent', ui.lay.Vbtns_spc);
      ui.sld.gamspc    = uicomponent('Parent', ui.lay.Vbtns_spc, 'Style', 'slider',       'Value',  55, 'Minimum', 30, 'Maximum', 70, 'Paintlabels', 0, 'PaintTicks', 1, 'Orientation', 1, 'StateChangedCallback', @app.toggleSpectroGamma, 'Tooltip', 'Adjust colormap gamma');
      ui.btn.cmapspc   = uicontrol  ('Parent', ui.lay.Vbtns_spc, 'Style', 'pushbutton',   'UserData', "jet", 'CData', app.loadicon('hotmap.png'), 'Callback', @app.toggleSpectroColormap, 'Tooltip', 'Change to HOT spectromap');
      ui.btn.normspc   = uicontrol  ('Parent', ui.lay.Vbtns_spc, 'Style', 'togglebutton', 'String', 'N',    app.TOGGLED_STYLE{:}, 'Callback', @app.toggleNormSpectro, 'Tooltip', 'Show original Spectrogram');
      ui.spc.btns_spcc = uix.Empty  ('Parent', ui.lay.Vbtns_spc); 
      ui.lay.Vbtns_spc.Heights = [-1 22 22 -2 22 22 1];
      ui.line.spc = [];
      
      % Power lines controls
      ui.spc.btns_pow  = uix.Empty('Parent', ui.lay.Vbtns_pow);
      for ii = 1:9
        ui.btn.powcfg{ii} = uicontrol('Parent', ui.lay.Vbtns_pow, 'Style', 'pushbutton', 'UserData', 2, 'BackgroundColor', app.szplot.cmap.power(ii,:), 'Callback', {@app.togglePowerRange, ii});
      end
      ui.btn.powcfg{1}.ForegroundColor = 'w';
      ui.spc.btns_powb = uix.Empty('Parent', ui.lay.Vbtns_pow); 
      ui.lay.Vbtns_pow.Heights = [-1 18*ones(1,9) 5];
      
      % HFO controls
      ui.spc.btns_hfo  = uix.Empty('Parent', ui.lay.Vbtns_hfo);
      ui.lay.Vbtns_hfo.Heights = [-1];          
      
      app.ui = ui;
    end
    
    function initUI_PCAplots(app)
      ui = app.ui;
      
      % Title and plots
      ui.lay.pcatitle = uicontrol('Parent',ui.lay.sideplots,'style','edit','String','PCA Coefficients','Enable','inactive');
      ui.lay.pcaplots = uix.Grid ('Parent',ui.lay.sideplots,'Padding',0,'Spacing',5);
      ui.lay.sideplots.Heights  = [22 -1];
      ui.lay.main.Widths(1) = 300;
      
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
      refreshdata();
      drawnow();
    end
    
    function arrangePlotsVertical(app, reset)

      if ~exist('reset','var')
        reset = false;
      end
      
      % Switching from H to V arrangement
      new_switch = false || reset;
      if app.ui.lay.mainplots.Heights(1) ~= 0
        tags = [app.ui.lay.plotsH(2,:).Children];
        if ~isempty(tags)
          tags = string({tags.Tag});
          app.ui.cfg.mainplots.Width(tags) = app.ui.lay.mainplotsH.Widths(1:numel(tags));
        end
        if app.ui.lay.mainplotsH.Heights(1) > 0
          app.ui.cfg.mainplots.Width("stm") = app.ui.lay.mainplotsH.Heights(1);
        end
        if app.ui.lay.mainplotsH.Heights(3) > 0
          app.ui.cfg.mainplots.Width("phm") = app.ui.lay.mainplotsH.Heights(3);
        end
        new_switch = true;
      else
        tags = string({app.ui.lay.mainplotsV.Children.Tag});
        app.ui.cfg.mainplots.Height(tags) = flipud(app.ui.lay.mainplotsV.Heights);
      end            
      
      % Move plots
%       app.ui.lay.plot_stim.Parent = app.ui.lay.plotsH(1,1);
      app.ui.lay.mainplots.Heights = [0, -1, 22];

      PLOTS = ["stm","eeg","phm","pls","spc","pow","hfo"];
      pos   = 1;
      for ii = 1:numel(PLOTS)
        if app.ui.cfg.mainplots.Show(PLOTS(ii))
          hh = app.ui.cfg.mainplots.Handle(PLOTS(ii));
          hh.Parent = app.ui.lay.mainplotsV;
          pos = pos + 1;
        end
      end
      tags = string({app.ui.lay.mainplotsV.Children.Tag});
      app.ui.lay.mainplotsV.Heights = flipud(app.ui.cfg.mainplots.Height(tags));
      
      if app.szplot.has_pulse      
        [app.ui.lay.axstim.Visible]  = deal('on');        
      end
      [app.ui.lay.axstimH.Visible] = deal('off');        
      % drawnow();
      
      % Adjust ax labels
%       app.ax.stim
%       set(app.ui.ax.phm,'YTickLabel',[],'XTickLabelMode','auto');
%       set(app.ui.ax.hfo,'YTickLabel',[],'XTickLabelMode','auto');   
      app.ui.ax.eeg.UserData.setChannelLabel();
      app.ui.ax.pls.UserData.setChannelLabel();
      app.ui.ax.spc.UserData.setChannelLabel();
      % app.ui.ax.pow.UserData.setChannelLabel();
            
      % Adjust axes padding      
%       app.ui.lay.axstim.Heights = [-1 0];
      app.ui.lay.axeeg.Heights  = [-1 15];
      app.ui.lay.axphm.Heights  = [-1 5];
      app.ui.lay.axpls.Heights  = [-1 5];
      app.ui.lay.axspc.Heights  = [-1 5];
      app.ui.lay.axpow.Heights  = [-1 5];
      app.ui.lay.axhfo.Heights  = [-1 1];

      app.ui.lay.axstimH(1).Widths = [75 -1 0];
      app.ui.lay.axeeg.Widths  = [75 -1 0];
      app.ui.lay.axphm.Widths  = [75 -1 0];
      app.ui.lay.axpls.Widths  = [75 -1 0];
      app.ui.lay.axspc.Widths  = [75 -1 0];
      app.ui.lay.axpow.Widths  = [75 -1 0];
      app.ui.lay.axhfo.Widths  = [75 -1 0];
      
      % X and Y-range
      try 
        delete(app.linkaxesY)
        delete(app.linkaxesX)
        app.linkaxesY = [];
      end
      
      if new_switch
        offset = app.ui.ax.eeg.UserData.ch_offset(:)';
        spacer = abs(median(diff(offset))/2);
        nchan  = numel(offset);
        switch nchan
          case 1
            maxchan = 1;
          case {2 3}
            maxchan = 2;
          case {4 6 7 12 13}
            maxchan = 4;
          otherwise
            maxchan = nchan;
        end
        if maxchan ~= 1
          ylim(app.ui.ax.eeg,offset([end 1])     + spacer*[-1.9 1.9]);
          ylim(app.ui.ax.pls,offset([maxchan 1]) + spacer*[-1 1]);
          ylim(app.ui.ax.spc,offset([maxchan 1]) + spacer*[-1 1]);
          ylim(app.ui.ax.pow,offset([maxchan 1]) + spacer*[-1.4 1.9]);
          drawnow();
        end
      end
      
      xl = xlim(app.ui.ax.eeg);
      app.linkaxesX = linkprop([app.ui.ax.stim, app.ui.ax.eeg, app.ui.ax.pls, app.ui.ax.spc, app.ui.ax.pow, app.ui.ax.phm], 'XLim');
      xlim(app.ui.ax.eeg,xl);
      
      % Move conrol buttons
%       app.move2layout(app.ui.lay.Hbtns_stim, app.ui.lay.Vbtns_stim);
%       app.ui.lay.plot_stim.Widths  = [-1,0];
      app.ui.lay.plot_stim.Heights = [-1,5];
      
      app.move2layout(app.ui.lay.Hbtns_eeg, app.ui.lay.Vbtns_eeg);
      app.ui.lay.plot_eeg.Widths  = [-1,30];
      app.ui.lay.plot_eeg.Heights = [-1,0];
      app.ui.lay.Vbtns_eeg.Heights(app.ui.lay.Vbtns_eeg.Heights==25) = 22;
      app.ui.lay.Vbtns_eeg.Heights(app.ui.lay.Vbtns_eeg.Heights==30) = 18;
      
      app.move2layout(app.ui.lay.Hbtns_phm, app.ui.lay.Vbtns_phm);
      app.ui.lay.plot_phm.Widths  = [-1,30];
      app.ui.lay.plot_phm.Heights = [-1,0];
      app.ui.lay.Vbtns_phm.Heights(app.ui.lay.Vbtns_phm.Heights==30) = 18;
      
      app.move2layout(app.ui.lay.Hbtns_pls, app.ui.lay.Vbtns_pls);
      app.ui.lay.plot_pls.Widths  = [-1,30];
      app.ui.lay.plot_pls.Heights = [-1,0];
      app.ui.lay.Vbtns_eeg.Heights(app.ui.lay.Vbtns_eeg.Heights==25) = 22;
      
      app.move2layout(app.ui.lay.Hbtns_spc, app.ui.lay.Vbtns_spc);
      app.ui.lay.plot_spc.Widths  = [-1,30];
      app.ui.lay.plot_spc.Heights = [-1,0];
      app.ui.lay.Vbtns_eeg.Heights(app.ui.lay.Vbtns_eeg.Heights==25) = 22;
      app.ui.sld.gamspc.Orientation = 1;
      
      app.move2layout(app.ui.lay.Hbtns_pow, app.ui.lay.Vbtns_pow);
      app.ui.lay.plot_pow.Widths  = [-1,30];
      app.ui.lay.plot_pow.Heights = [-1,0];
      app.ui.lay.Vbtns_pow.Heights(app.ui.lay.Vbtns_pow.Heights==30) = 18;
      
      app.move2layout(app.ui.lay.Hbtns_hfo, app.ui.lay.Vbtns_hfo);
      app.ui.lay.plot_hfo.Widths  = [-1,30];
      app.ui.lay.plot_hfo.Heights = [-1,0];
      
      drawnow();

    end

    function arrangePlotsHorizontal(app)
      
      % Store width and heights before making changes
      new_switch = false;
      if app.ui.lay.mainplots.Heights(2) ~= 0
        tags = string({app.ui.lay.mainplotsV.Children.Tag});
        app.ui.cfg.mainplots.Height(tags) = flipud(app.ui.lay.mainplotsV.Heights);
        new_switch = true;
      else
        tags = [app.ui.lay.plotsH(2,:).Children];
        if ~isempty(tags)
          tags = string({tags.Tag});
          app.ui.cfg.mainplots.Width(tags) = app.ui.lay.mainplotsH.Widths(1:numel(tags));
        end
        if app.ui.lay.mainplotsH.Heights(1) > 0
          app.ui.cfg.mainplots.Width("stm") = app.ui.lay.mainplotsH.Heights(1);
        end
        if app.ui.lay.mainplotsH.Heights(3) > 0
          app.ui.cfg.mainplots.Width("phm") = app.ui.lay.mainplotsH.Heights(3);
        end
      end
      
      % Move plots
      app.ui.lay.plot_phm.Parent  = app.ui.lay.plotsH(3,1);
      app.ui.lay.mainplots.Heights = [-1, 0, 22];

      PLOTS = ["eeg","pls","spc","pow","hfo"];
      pos   = 1;
      for ii = 1:numel(PLOTS)
        if app.ui.cfg.mainplots.Show(PLOTS(ii))
          app.ui.cfg.mainplots.Handle(PLOTS(ii)).Parent = app.ui.lay.plotsH(2,pos);
          pos = pos + 1;
        end
      end
      tags = [app.ui.lay.plotsH(2,:).Children];
      tags = string({tags.Tag});
      app.ui.lay.mainplotsH.Widths(:) = 0;
      app.ui.lay.mainplotsH.Widths(1:numel(tags)) = app.ui.cfg.mainplots.Width(tags);
      if app.ui.cfg.mainplots.Show("stm")
        app.ui.cfg.mainplotsH.Heights(1) = app.ui.cfg.mainplots.Width("stm");
      else
        app.ui.cfg.mainplotsH.Heights(1) = 0;
      end
      if app.ui.cfg.mainplots.Show("phm")
        app.ui.cfg.mainplotsH.Heights(3) = app.ui.cfg.mainplots.Width("phm");
      else
        app.ui.cfg.mainplotsH.Heights(3) = 0;
      end
      
      if app.szplot.has_pulse      
        [app.ui.lay.axstimH.Visible] = deal('on');        
      end
      [app.ui.lay.axstim.Visible]  = deal('off');        
      drawnow();
      
      % Adjust ax labels
%       app.ax.stim
%       app.ax.eeg
%       set(app.ui.ax.phm,'YTickLabel',[],'XTickLabelMode','auto');
      set(app.ui.ax.pls,'YTickLabel',[],'XTickLabelMode','auto');
      set(app.ui.ax.spc,'YTickLabel',[],'XTickLabelMode','auto');
      set(app.ui.ax.pow,'YTickLabel',[],'XTickLabelMode','auto');
      set(app.ui.ax.hfo,'YTickLabel',[],'XTickLabelMode','auto');   
      ylabel(app.ui.ax.eeg,'');
      ylabel(app.ui.ax.phm,'');
      ylabel(app.ui.ax.pls,'');
      ylabel(app.ui.ax.spc,'');
      ylabel(app.ui.ax.pow,'');
      ylabel(app.ui.ax.hfo,'');
            
      % Link Y-range
      try 
        delete(app.linkaxesY)
        delete(app.linkaxesX);
      end
            
      app.linkaxesY = linkprop([app.ui.ax.eeg, app.ui.ax.pls, app.ui.ax.spc, app.ui.ax.pow], 'YLim');
      if new_switch
        offset = app.ui.ax.eeg.UserData.ch_offset(:)';
        spacer = abs(median(diff(offset))/2);
        ylim(app.ui.ax.eeg,offset([end 1]) + spacer*[-1.4 3.4]);
      end
      
      xl = xlim(app.ui.ax.eeg);
      app.linkaxesX = linkprop([app.ui.ax.stimH, app.ui.ax.eeg, app.ui.ax.pls, app.ui.ax.spc, app.ui.ax.pow, app.ui.ax.phm], 'XLim');
      xlim(app.ui.ax.eeg,xl);
            
      % Adjust axes padding
%       app.ui.lay.axstim.Heights = [-1 0];
      app.ui.lay.axeeg.Heights  = [-1 15];
      app.ui.lay.axpls.Heights  = [-1 15];
      app.ui.lay.axspc.Heights  = [-1 15];
      app.ui.lay.axpow.Heights  = [-1 15];
      app.ui.lay.axhfo.Heights  = [-1 15];
      app.ui.lay.axphm.Heights  = [-1 0];

      app.ui.lay.axstimH(1).Widths = [75 -1 9];
      app.ui.lay.axeeg.Widths  = [75 -1 0];
      app.ui.lay.axphm.Widths  = [75 -1 0];
      app.ui.lay.axpls.Widths  = [0 -1 0];
      app.ui.lay.axspc.Widths  = [0 -1 0];
      app.ui.lay.axpow.Widths  = [0 -1 0];
      app.ui.lay.axhfo.Widths  = [0 -1 0];    
      set(app.ui.lay.plotsH(2,1).Children, 'Widths', [75 -1 0]);
      
      % Move conrol buttons
%       app.move2layout(app.ui.lay.Vbtns_stim, app.ui.lay.Hbtns_stim);
%       app.ui.lay.plot_stim.Widths  = [-1,0];
%       app.ui.lay.plot_stim.Heights = [-1,0];
      
      app.move2layout(app.ui.lay.Vbtns_eeg, app.ui.lay.Hbtns_eeg);
      app.ui.lay.plot_eeg.Widths  = [-1,0];
      app.ui.lay.plot_eeg.Heights = [-1,22];
      app.ui.lay.Hbtns_eeg.Widths(app.ui.lay.Hbtns_eeg.Widths==22) = 25;
      app.ui.lay.Hbtns_eeg.Widths(app.ui.lay.Hbtns_eeg.Widths==18) = 30;
      
      app.move2layout(app.ui.lay.Vbtns_phm, app.ui.lay.Hbtns_phm);
      app.ui.lay.plot_phm.Widths  = [-1,0];
      app.ui.lay.plot_phm.Heights = [-1,22];
      app.ui.lay.Hbtns_phm.Widths(app.ui.lay.Hbtns_phm.Widths==18) = 30;
      
      app.move2layout(app.ui.lay.Vbtns_pls, app.ui.lay.Hbtns_pls);
      app.ui.lay.plot_pls.Widths  = [-1,0];
      app.ui.lay.plot_pls.Heights = [-1,22];
      app.ui.lay.Hbtns_eeg.Widths(app.ui.lay.Hbtns_eeg.Widths==22) = 25;
      
      app.move2layout(app.ui.lay.Vbtns_spc, app.ui.lay.Hbtns_spc);
      app.ui.lay.plot_spc.Widths  = [-1,0];
      app.ui.lay.plot_spc.Heights = [-1,22];
      app.ui.lay.Hbtns_eeg.Widths(app.ui.lay.Hbtns_eeg.Widths==22) = 25;
      app.ui.sld.gamspc.Orientation = 0;
      
      app.move2layout(app.ui.lay.Vbtns_pow, app.ui.lay.Hbtns_pow);
      app.ui.lay.plot_pow.Widths  = [-1,0];
      app.ui.lay.plot_pow.Heights = [-1,22];
      app.ui.lay.Hbtns_pow.Widths(app.ui.lay.Hbtns_pow.Widths==18) = 30;
      
      app.move2layout(app.ui.lay.Vbtns_hfo, app.ui.lay.Hbtns_hfo);
      app.ui.lay.plot_hfo.Widths  = [-1,0];
      app.ui.lay.plot_hfo.Heights = [-1,22];
      
      drawnow();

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
    
    function [markeritem, xhairitem] = addMarkerContextMenus(app, ax, xcfg)
      cm = ax.ContextMenu;
      markeritem(1) = uimenu(cm, 'Text', 'Set Divergent',   'MenuSelectedFcn', {@app.setTimeMarker, ax, 'otime'}, 'Enable', 'off', 'Separator', 'on');
      markeritem(2) = uimenu(cm, 'Text', 'Set Paroxysmal',  'MenuSelectedFcn', {@app.setTimeMarker, ax, 'ptime'}, 'Enable', 'off');
%       markeritem(3) = uimenu(cm, 'Text', 'Set Behavior',   'MenuSelectedFcn', {@app.setTimeMarker, ax, 'btime'}, 'Enable', 'off');
      markeritem(3) = uimenu(cm, 'Text', 'Set End',         'MenuSelectedFcn', {@app.setTimeMarker, ax, 'etime'}, 'Enable', 'off');            
      markeritem(4) = uimenu(cm, 'Text', 'Set Custom Time Marker',  'Separator', 'on', 'MenuSelectedFcn', {@app.setTimeMarker, ax, 'custom'}, 'Enable', 'off');
      xhairitem(1)  = uimenu(cm, 'Text', 'Set Reference Crosshair', 'Separator', 'on', 'MenuSelectedFcn', {@app.drawCrosshair, ax, xcfg});
      xhairitem(2)  = uimenu(cm, 'Text', 'Clear Crosshair', 'MenuSelectedFcn', {@app.clearCrosshair, ax, xcfg});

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
    
    function [ax, axpad] = initax(app, parent, leftpad, botpad, rightpad, varargin)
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
      
      if ~isempty(app.ui.lay.scoreedit.UserData) && app.ui.lay.scoreedit.UserData == "dirty"
        
        warning off
        sb = app.szdat.szviewerapp.ScoreBoard2;

        % Empty Scoreboard
        if isempty(sb)
%           ScoreType	ScoreName	ScoreValue	ScoreTime__sec	ScoreText	SeizureID	UserID	ModifiedDate	DBTABLE
%           text	SzOnsetType	0	0	ChR2-Intense	SZ_4614_D180206-1428_T2414	FT		0
          sb = table();
          sb.ScoreName = ["SzOnsetType","SzEndType","FoxtailChs","RacineScore",...
                          "DivergentPoint__sec","ParoxysmalStart__sec","EndTime__sec",...
                          "BehaviorStart__sec","BehaviorGeneralize__sec"]';
          sb.ScoreType = ["text","text","value","value",...
                          "timing","timing","timing","timing","timing"]';
          sb.UserID(:)         = "_DBTABLE";
          sb.DBTABLE(:)        = 1;
          sb.ScoreText(:)      = "-";
          sb.ScoreValue(:)     = 0;
          sb.ScoreTime__sec(:) = -1;
          
          sb.Properties.RowNames = sb.ScoreName;
          sb.ScoreText('SzOnsetType')  = app.szdat.SzOnsetType;
          sb.ScoreText('SzEndType')    = app.szdat.SzEndType;
          sb.ScoreValue('FoxtailChs')  = app.szdat.FoxtailChs;
          sb.ScoreValue('RacineScore') = app.szdat.RacineScore;          
          sb.ScoreTime__sec('DivergentPoint__sec')     = app.szdat.DivergentPoint__sec;
          sb.ScoreTime__sec('ParoxysmalStart__sec')    = app.szdat.ParoxysmalStart__sec;
          sb.ScoreTime__sec('BehaviorStart__sec')      = app.szdat.BehaviorStart__sec;
          sb.ScoreTime__sec('BehaviorGeneralize__sec') = app.szdat.BehaviorGeneralize__sec;
          sb.ScoreTime__sec('EndTime__sec')            = app.szdat.EndTime__sec;       
        end
        
        % Add in common _DBTABLE items
        warning off
        if isfield(app.szdat,'Pulse')
          sb.ScoreName(end+1)    = "EpochStart__sec";
          sb.UserID(end)         = "_DBTABLE";
          sb.DBTABLE(end)        = 1;
          sb.ScoreType(end)      = "timing";
          sb.ScoreTime__sec(end) = app.szdat.EpochStart__sec;
          sb.ScoreText(end)      = "";
          sb.ScoreValue(end)     = app.szdat.Epoch;

          sb.ScoreName(end+1)    = "EpochEnd__sec";
          sb.UserID(end)         = "_DBTABLE";
          sb.DBTABLE(end)        = 1;
          sb.ScoreType(end)      = "timing";
          sb.ScoreTime__sec(end) = app.szdat.EpochStart__sec + app.szdat.StimDuration__sec;
          sb.ScoreText(end)      = "";
          sb.ScoreValue(end)     = app.szdat.Epoch;        
        end
        
        sb = sortrows(sb,'ScoreTime__sec');
        old_selection = app.ui.lst.sbshow.String{app.ui.lst.sbshow.Value};
        app.ui.lst.sbshow.String = ['<hide all>','<custom>','_ALL',unique(["_DBTABLE";sb.UserID])'];
        new_selection = find(strcmp(old_selection,app.ui.lst.sbshow.String));
        if isempty(new_selection)
          new_selection = find(strcmp('_DBTABLE',app.ui.lst.sbshow.String));
        end
        app.ui.lst.sbshow.Value = new_selection;

        sb.UserID_DBFlag = sb.UserID;
        sb.UserID_DBFlag(sb.DBTABLE==1) = "*" + sb.UserID(sb.DBTABLE==1);
        sb.Plot(:) = false;
        sb = sb(sb.ScoreName ~= "SzNote", {'UserID_DBFlag','Plot','ScoreName','ScoreTime__sec','ScoreValue','ScoreText','ScoreType'});
        sb = convertvars(sb,@isstring,'char');
        app.ui.tbl.scoretable.Data = table2cell(sb);      
        warning on          
        
        app.ui.lay.scoreedit.UserData = [];
      end
      
      app.plotAllScores();
    end
    
    function setSzNotes(app)
      sb = app.szdat.szviewerapp.ScoreBoard2;
      sb = sortrows(sb,'ScoreTime__sec');
      notes = sb(sb.ScoreName == "SzNote",{'UserID','ScoreText'});
      notes = sortrows(notes,'UserID');
      warning off
      notes = convertvars(notes,@isstring,'char');
      warning om
      app.ui.tbl.scorenotes.Data = table2cell(notes);
    end
    
    function plotSeizure(app)

      try
      
        % plot stim signal
        if app.szplot.has_pulse
          app.szplot.plotStim([app.ui.ax.stim, app.ui.ax.stimH]);
        else
          app.ui.lay.mainplotsV.Heights(1) = 0;
        end          
        
        % plot eeg signal
        app.szplot.plotEEG(app.ui.ax.eeg, struct('hotkeys','hgvc[]'));
        
        xcfg = struct('name','eeg','color','k');
        app.ui.mnu.eeg.mark = app.addMarkerContextMenus(app.ui.ax.eeg, xcfg);   
        app.ui.ax.eeg.XAxis.Exponent = 0;
        app.ui.ax.eeg.XAxis.LimitsChangedFcn = @app.updateXrangeCtrls;
        xtickformat(app.ui.ax.eeg,'%g');
                
        if any(app.szplot.has_gcamp) || any(app.szplot.has_rcamp)
          app.szplot.plotPhotometry(app.ui.ax.phm, "all", struct('hotkeys','hgvc[]'));
          xcfg = struct('name','phm','color','k');
          app.ui.mnu.phm.mark = app.addMarkerContextMenus(app.ui.ax.phm, xcfg);   
          app.hideshowPlot([], 1, "phm");
        else
          app.hideshowPlot([], 0, "phm");
        end

        % plot pulsogram
        sniplen = str2double(app.ui.btn.mspls.String);
        pcfg  = app.plotPulso(sniplen);

        % plot spectrogram
        maxhz = str2double(app.ui.btn.hzspc.String);
        scfg  = app.plotSpectro(maxhz);

        % plot power signal
        % powcfg = app.plotPowerRanges(scfg, pcfg);   
        app.hideshowPlot([], 0, "pow");

        % Plot HFO
        hcfg = struct('binsz__s', 0.5, 'seizurerange__s', app.szdat.cfg.seizurerange__sec);
        app.szplot.plotHFOHist(app.ui.ax.hfo, hcfg);
        if app.szplot.has_hfo
          app.hideshowPlot([], 1, "hfo");
        else
          app.hideshowPlot([], 0, "hfo");
        end

        % line up axis
        ax = [app.ui.ax.stim app.ui.ax.eeg app.ui.ax.phm app.ui.ax.pls app.ui.ax.spc app.ui.ax.pow app.ui.ax.hfo];
        for aa = 1:numel(ax)
          enableDefaultInteractivity(ax(aa));
          axtoolbar(ax(aa),'default');
          ax(aa).Interactions = [panInteraction zoomInteraction dataTipInteraction];       
        end
        app.ui.cfg.mainplotsV_Heights = app.ui.lay.mainplotsV.Heights;
        if app.szdat.nChan <= 7
          app.arrangePlotsVertical(true);
        else
          app.arrangePlotsHorizontal();
        end
%         linkaxes(ax,'x');
        xl(1) = app.szdat.DivergentPoint__sec - 20;
        if xl(1) < 0 
          if ismember('EpochStart__sec',app.szdat.Properties.VariableNames)
            xl(1) = app.szdat.EpochStart__sec - 20;
          else
            xl(1) = app.szdat.ParoxysmalStart__sec - 20;
          end
        end
        xl(2) = max(app.szdat.DivergentPoint__sec + 30, app.szdat.EndTime__sec + 20);
        xlim(app.ui.ax.eeg,xl);      
        
        % Plot custom markers
        app.ui.lay.scoreedit.UserData = "dirty";
        app.ui.lst.scoretag
        app.changeScoreTab();
                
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
        else
          switch key
            case 'q'
              if strcmp(tag,'PulsoAxes')
                ch = app.ui.ax.pls.CurrentPoint(1,2);
                ch = find(ch >= app.ui.ax.pls.UserData.ch_offset, 1, 'first');
                if isnan(app.pulsogram.respdelay__ms(ch))
                  app.pulsogram.respdelay__ms(ch) = 5;
                else
                  app.pulsogram.respdelay__ms(ch) = app.pulsogram.respdelay__ms(ch) + 0.5;
                end
                app.ui.mnu.savedelay.Enable  = 'on';
                app.ui.mnu.savedelay.Checked = 'off';
                app.drawPulsoRespDelay();
              end
            case 'a'
              if strcmp(tag,'PulsoAxes')
                ch = app.ui.ax.pls.CurrentPoint(1,2);
                ch = find(ch >= app.ui.ax.pls.UserData.ch_offset, 1, 'first');
                if isnan(app.pulsogram.respdelay__ms(ch))
                elseif app.pulsogram.respdelay__ms(ch) <= 0
                  app.pulsogram.respdelay__ms(ch) = nan;
                else
                  app.pulsogram.respdelay__ms(ch) = app.pulsogram.respdelay__ms(ch) - 0.5;                
                end
                app.ui.mnu.savedelay.Enable  = 'on';
                app.ui.mnu.savedelay.Checked = 'off';
                app.drawPulsoRespDelay();
              end
          end          
        end
        
      end
    end    
         
    % Value changed function: SzRawEEGButton
    function toggleRawEEG(app, src, event)
      if app.ui.btn.raweeg.Value
        app.ui.btn.raweeg.Tooltip = 'Toggle to show Filtered TDT EEG';
        app.ui.btn.raweeg.String  = 'Raw';
      else
        app.ui.btn.raweeg.Tooltip = 'Toggle to show Raw TDT EEG';
        app.ui.btn.raweeg.String  = 'Filt';
      end         
      app.toggleFiltEEG();
    end
    
    function toggleFiltEEG(app, src, event)
      if app.ui.btn.raweeg.Value
        eegsrc = 'raweeg';
      else
        eegsrc = 'filteeg';
      end
      app.szplot.showEEG(app.ui.ax.eeg, eegsrc, ...
        app.ui.btn.hpeeg.Value * 20, ...
        app.ui.btn.lpeeg.Value * 100);
    end    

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

    
    function togglePowerRange(app, src, event, label)
      mode  = src.UserData;
%       color = src.BackgroundColor;
      
      switch mode
        case 0    % Next mode = normal (2)
          app.szplot.showPowerRanges(app.ui.ax.pow, label);
          src.UserData = 2;
        case 2    % Next mode = hide (1)
          app.szplot.hidePowerRanges(app.ui.ax.pow, label);
          src.UserData = 0;
          % line only
%           app.szplot.setPowerRangeWidth(app.ui.ax.pow, 2, label, 1);
%           app.szplot.setPowerRangeAlpha(app.ui.ax.pow, 0, label);
%           src.UserData = 1;
      end      
%       value = src.Value;
%       app.szplot.setPowerRangeWidth(app.ui.ax.pow, 0.5 + 3*value, label, value);      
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
    
    function updatePowerRanges(app, starttime)
      if isfieldT(app.szdat,'Burst') % || ismember('Burst',app.szdat.Properties.VariableNames)
        bidx = find(app.szdat.Burst.onset < starttime,1,'last');
        if ~isempty(bidx)
          starttime = app.szdat.Burst.onset(bidx)-5;
        end
      end
      app.szplot.anchorPowerRanges(app.ui.ax.pow, starttime);
      
      % Update PowerRange labels and tooltips
      for ii = 1:numel(app.powcfg.settings)
        settings = app.powcfg.settings{ii};
        if ~isfield(settings,'stimlocked')
          settings.stimlocked = 0;
        end
        if settings.stimlocked == 1
          stimlocked = ' (stim-locked)';
        elseif settings.stimlocked == -1
          stimlocked = ' (stim-subtracted)';
        else
          stimlocked = '';
        end
        switch settings.mode
          case "hfo_fast_ripple"
            label   = 'fr';
            tooltip = ['Fast Ripple: 250 - 500 Hz',stimlocked];
          case "hfo_ripple"
            label   = 'r';
            tooltip = ['Ripple: 80 - 200 Hz',stimlocked];
          case "hfo_combined"
            label   = 'hfo';
            tooltip = ['HFO range: 80 - 500 Hz',stimlocked];
          case "gamma"
            label   = 'g';
            tooltip = ['Gamma band: 40 - 80 Hz',stimlocked];
          case "betagamma"
            label   = 'bs';
            tooltip = ['Beta-gamma band: 10 - 60 Hz',stimlocked];
          case "beta"
            label   = 'b';
            tooltip = ['Beta band: 10 - 40 Hz',stimlocked];
          case "theta"
            label   = 'th';
            tooltip = ['Theta band: 0 - 10 Hz',stimlocked];
          case "spectral_band"
            label   = 'S';
            tooltip = sprintf('Spectral band: %.f - %.f Hz%s', settings.frange(1), settings.frange(2), stimloacked);
          case "total_spectral_power"
            if settings.stimlocked == 1
              label   = 'St';
              tooltip = 'Total Stim-locked Spectral Power';
            elseif settings.stimlocked == -1
              label   = 'Ts';
              tooltip = 'Total Non-Stim Spectral Power';
            else
              label   = 'TS';
              tooltip = 'Total Spectral Power';
            end            
          case "total_coastline"
            label   = 'TL';
            tooltip = 'Total Coastline';
          case "pulso_band_coastline"
            label   = 'L';
            tooltip = sprintf('Coastline band: %.f - %.f ms pulsogram', settings.trange(1), settings.trange(2));
          case "immediate_coastline"
            label   = 'i';
            tooltip = 'Immediate discharge: 0 - 20 ms pulsogram from resp onset';
          case "secondary_coastline"          
            label   = '2';
            tooltip = 'Secondary discharge: 20 - 60 ms pulsogram from resp onset';
          case "dc"          
            label   = 'DC';
            tooltip = 'DC response';
          otherwise
            label   = '?';
            tooltip = '';
        end
        app.ui.btn.powcfg{ii}.String  = label;
        app.ui.btn.powcfg{ii}.Tooltip = tooltip;
        app.ui.btn.powcfg{ii}.Enable  = 'on';
      end
      for ii = (numel(app.powcfg.settings)+1):numel(app.ui.btn.powcfg{ii})
        app.ui.btn.powcfg{ii}.String  = '';
        app.ui.btn.powcfg{ii}.Tooltip = '';
        app.ui.btn.powcfg{ii}.Enable  = 'off';
      end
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
      end
      drawnow();
    end
    
% % %     % Value changed function: SzScoreBoardButton
% % %     function toggleScoreTable(app, src, event)
% % %       height = 40 + 18*(size(app.ui.tbl.scoretable.Data,1));
% % %       app.ui.lay.mainplotsV.Heights(1) = height * app.ui.btn.scoretable.Value;        
% % %     end
    
    function selectScoreTableCells(app, src, event)
      app.ui.tbl.scoretable.UserData = event.Indices;
      rows = unique(event.Indices(:,1));
      dat  = app.ui.tbl.scoretable.Data;
      labels = cell(1,numel(rows));
      for rr = 1:numel(rows)
        labels{rr} = app.getScoreLabel(dat{rows(rr),1},dat{rows(rr),3});
      end
      app.szplot.highlightCustomMarkers(labels);
    end

    function selectCustomScoreCell(app, src, event)
      if isempty(event.Indices), return; end
              
      dat  = app.ui.tbl.scorecustom.Data;      
      
      % Update special time marker spinner
      app.ui.lab.timestep.String   = [dat{event.Indices(1,1),2},':'];
      app.ui.lab.timestep.UserData = dat{event.Indices(1,1),2};
      
      % disable callback while updating
      cb = app.ui.num.timestep.StateChangedCallback;
      app.ui.num.timestep.StateChangedCallback = [];
      app.ui.num.timestep.Value = dat{event.Indices(1,1),3};      
      app.ui.num.timestep.StateChangedCallback = cb;
      
      % Update plot
      app.ui.tbl.scorecustom.UserData = event.Indices;
      rows  = unique(event.Indices(:,1));      
      label = app.trimCustomTimeMarker(dat(rows,2));
      app.szplot.highlightCustomMarkers(label);
    end

    function selectSzNotesCell(app, src, event)
      app.ui.tbl.scorenotes.UserData = event.Indices;
    end
    
    function deleteScoreTag(app, src, event)
          
      tagname = app.ui.lst.scoretag.String{app.ui.lst.scoretag.Value};
      
      % Cannot delete this tag
      if startsWith(tagname,'_')
        errordlg(sprintf('"%s" tag entry cannot be deleted.',tagname),'Delete Score');
        return;
      end
      
      % User confirmation
      resp = questdlg( ...
        sprintf('Are you sure you want to permanently delete "%s" Scoreboard entries (includes notes)?',tagname), 'Delete', ...
        'Yes','No','No');
      if ~strcmp(resp,'Yes'), return; end
      
      % Lock seizure file and delete score
%       isok = app.lockSeizureFile(app.szdat.SeizureID);
      pbar = waitbar(0.5, 'Saving ScoreBoard update ...', 'WindowStyle', 'modal');
      app.szdat = app.db.deleteScore(app.szdat, tagname); 
%         app.getOldScoreBoard();
      app.ui.lst.scoretag.String = [app.ui.lst.scoretag.String(1:2); cellstr(unique(app.szdat.szviewerapp.ScoreBoard2.UserID))];
      app.setScoreTag('_DBTABLE');
      app.ui.lay.scoreedit.UserData = "dirty";
      app.setScoreTable();
      app.setSzNotes();
%         app.unlockSeizureFile();
      notify(app, 'SeizureUpdate');
      close(pbar);
      
    end
    
    % Button pushed function: SzReviewVideoButton
    function openVideo(app, src, event)
      
      if isfieldT(app.szdat,'EpochStart__sec') && app.szdat.EpochStart__sec ~= 0
        starttime = app.szdat.EpochStart__sec;
      else
        starttime = app.szdat.DivergentPoint__sec;
      end      
      tdtfolder = app.db.getSeizureBlockPath(app.szdat.SeizureID);
      isok = app.db.openVideo(tdtfolder, starttime);      
      if ~isok
        errordlg(sprintf('Unable to find any videos in "%s".', tdtfolder), 'Open Video', 'modal');
      end
      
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

        % Unlock for scoring
        case 1
          isok = app.lockSeizureFile(app.szdat.SeizureID);
          if isok
            app.loadSeizure(app.db.reloadSeizure(app.szdat));  % reload latest file content

            app.setScoreLock(false);
            app.ui.btn.szlock.CData    = app.loadicon('Reset_16.png');
            app.ui.btn.szlock.Tooltip  = 'Reset Scoreboard values and Lock';
            app.ui.btn.szlock.UserData = 1;
            
            % Clear custom scores table if _DBTABLE selected
            if strcmp(app.ui.lst.scoretag.String{app.ui.lst.scoretag.Value},'_DBTABLE')
              app.ui.tbl.scorecustom.Data = {};
            end
            
          else
            app.ui.btn.szlock.Value = 0;
          end
          
        % Reset
        case 0
          process = true;
          if ~isempty(app.ui.btn.szlock.UserData)
            resp = questdlg( ...
              'Scoreboard values will be reset. Continue?', 'Reset', ...
              'Continue', 'Cancel', 'Cancel');
            process = strcmp(resp,'Continue');
          end
          if process
            app.unlockSeizureFile();
            if isempty(app.ui.lst.scoretag.Value), app.ui.lst.scoretag.Value = 1; end
            app.setScoreTag(app.ui.lst.scoretag.String{app.ui.lst.scoretag.Value})            
            app.ui.btn.szlock.CData    = app.loadicon('locked_16.png');
            app.ui.btn.szlock.Tooltip  = 'Unlock to edit ScoreBoard';
            app.ui.btn.szlock.UserData = [];
            app.setScoreLock(true);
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
%       app.ui.lst.chan.Enable      = app.ENABLE(unlock);
%       app.ui.txt.sznotes.Enable   = app.ENABLE(unlock);

      app.ui.btn.savescore.Enable = app.ENABLE(unlock);
      app.ui.btn.addcustom.Enable = app.ENABLE(unlock);
      app.ui.btn.delcustom.Enable = app.ENABLE(unlock);
      app.ui.btn.delsz.Enable     = 'on';
      app.ui.btn.addnote.Enable   = 'on';
      app.ui.btn.editnote.Enable  = 'on';
      app.ui.btn.deletenote.Enable= 'on';
      app.ui.btn.sbmakedb.Enable  = app.ENABLE(lock);
      app.ui.lst.sbshow.Enable    = app.ENABLE(lock);
      app.ui.lst.rscore.Enable    = app.ENABLE(unlock);
      app.ui.lst.sztype.Enabled   = unlock;
      app.ui.lst.szend.Enabled    = unlock;
      app.ui.num.otime.Enabled    = unlock;
      app.ui.num.ptime.Enabled    = unlock;
      app.ui.num.btime.Enabled    = unlock;
      app.ui.num.gtime.Enabled    = unlock;
      app.ui.num.etime.Enabled    = unlock;
      app.ui.num.timestep.Enabled = unlock;
      app.ui.tbl.scorecustom.ColumnEditable = unlock;

      [app.ui.chk.foxtail.Enable] = deal(app.ENABLE(unlock));
      
      % Context menu items
      [app.ui.mnu.eeg.mark.Enable] = deal(unlock);
      [app.ui.mnu.phm.mark.Enable] = deal(unlock);
      [app.ui.mnu.pls.mark.Enable] = deal(unlock);
      [app.ui.mnu.spc.mark.Enable] = deal(unlock);
      [app.ui.mnu.pow.mark.Enable] = deal(unlock);

      % Score Tabs
      if app.TAB_PANE_ENABLE
        disp('setScoreLock ....');
        jtabgroup = [];
        while isempty(jtabgroup)
          drawnow; pause(0.01);
          jtabgroup = findjobj(app.ui.lay.scoretabs,'class','MJTabbedPane')
          if ~isempty(jtabgroup)  % FIXME: error not finding MJTabbedPane???, race condition?
              jtabgroup.setEnabledAt(0,lock);
              jtabgroup.setEnabledAt(1,1);
          else
            warning('SzViewer6:: Cannot find MJTabbedPane. Get Spencer to Debug.');
          end
        end
      end
      
    end
    
    function saveScore(app, src, event)
      
      persistent last_tag;

      % Save score
      if isempty(app.ui.lst.scoretag.Value)
        tagname = app.ui.lst.scoretag.String{app.ui.lst.scoretag.Value};
      else
        tagname = last_tag;
      end
      if isempty(tagname) || strcmp(tagname, '_DBTABLE')
        if isempty(last_tag)
          tagname = 'YOUR_INITIALS';
        else
          tagname = last_tag;
        end
      end

      dbflag = isempty(app.szdat.szviewerapp.ScoreBoard2);
      resp = inputdlg({'Save as ScoreBoard Tag:','Replace "_DBTABLE" values (1=Yes):'}, 'Save', 1, {tagname,num2str(dbflag)});
      if isempty(resp) || isempty(resp{1}), return; end

      pbar = waitbar(0.5, 'Saving ScoreBoard update ...', 'WindowStyle', 'modal');
      
      % Interpreting Racine score
      rs = app.ui.lst.rscore.String{app.ui.lst.rscore.Value};
      rs = str2double(strtok(rs));
      
      % Interpresting Foxtail channels
      fxchans = [app.ui.chk.foxtail.Value];
      fxchans = 10.^(0:numel(fxchans)-1) * fxchans(:);
      
      % Format score for SB2
      BASE_FIELDS = ["SzOnsetType","SzEndType","FoxtailChs","RacineScore","DivergentPoint__sec","ParoxysmalStart__sec","BehaviorStart__sec","BehaviorGeneralize__sec","EndTime__sec"];
      BASE_TYPE   = ["text",       "text",     "value",     "value",      "timing",             "timing",              "timing",            "timing",                 "timing"];
      score = table(BASE_FIELDS', BASE_TYPE', 'VariableNames', {'ScoreName','ScoreType'}, 'RowNames', BASE_FIELDS');
      score.ScoreText(:)      = "-";
      score.ScoreValue(:)     = 0;
      score.ScoreTime__sec(:) = 0;
      score.DBTABLE(:)        = ~isempty(resp{2}) && resp{2}(1) == '1';
      
      % Add custom fields
      if ~isempty(app.ui.tbl.scorecustom.Data)
        custom_score = cell2table(app.ui.tbl.scorecustom.Data, 'VariableNames', {'DBTABLE','ScoreName','ScoreTime__sec','ScoreValue','ScoreText','ScoreType'});
        custom_score = custom_score(:,score.Properties.VariableNames);
        score = [score; custom_score];      
      end
      
      tagname = upper(resp{1});
      score.SeizureID(:)      = string(app.szdat.SeizureID);
      score.UserID(:)         = string(tagname);
      score.ModifiedDate(:)   = datetime();
      score.Properties.RowNames = score.ScoreName;
       
      score.ScoreText('SzOnsetType')  = string(app.ui.lst.sztype.SelectedItem);
      score.ScoreText('SzEndType')    = string(app.ui.lst.szend.SelectedItem);
      score.ScoreValue('FoxtailChs')  = fxchans;
      score.ScoreValue('RacineScore') = rs;
      score.ScoreTime__sec('DivergentPoint__sec')     = app.ui.num.otime.Value;
      score.ScoreTime__sec('ParoxysmalStart__sec')    = app.ui.num.ptime.Value;
      score.ScoreTime__sec('BehaviorStart__sec')      = app.ui.num.btime.Value;
      score.ScoreTime__sec('BehaviorGeneralize__sec') = app.ui.num.gtime.Value;
      score.ScoreTime__sec('EndTime__sec')            = app.ui.num.etime.Value;
                  
      if score.ScoreValue('RacineScore') <= 0
        score.ScoreTime__sec('BehaviorStart__sec') = -1;
      end
      if score.ScoreValue('RacineScore') <= 2
        score.ScoreTime__sec('BehaviorGeneralize__sec') = -1;
      end      
      
      isok = app.lockSeizureFile(app.szdat.SeizureID);
      if ~isok, return; end
      try
        overwrite_sztable = ~isempty(resp{2}) && resp{2}(1) == '1';
        [app.szdat, isok] = app.db.addSzDatScore(app.szdat, score, overwrite_sztable);
        if ~isok
          errordlg('addScore failed.','Add Score');
        end          
%         app.getOldScoreBoard();
      catch Error
        Error.getReport()
        errordlg('Error occurred when saving ScoreBoard. What do I do?? Maybe Spencer knows ...','Save Score');
        close(pbar);
        return;
      end              
      
      % Finalize
      app.ui.lst.scoretag.String = [app.ui.lst.scoretag.String(1:2); cellstr(unique(app.szdat.szviewerapp.ScoreBoard2.UserID))];
      app.setScoreTag(score.UserID(end));      
      app.ui.lay.scoreedit.UserData = "dirty";
      app.setScoreTable();
      
      app.ui.btn.szlock.UserData = [];
      app.ui.btn.szlock.Value    = 0;
      app.toggleScoreBoardLock();
      
      notify(app, 'SeizureUpdate');
      
      close(pbar);  
      last_tag = tagname;
    end
    
    function setTimeMarker(app, src, event, ax, marker)
      curpt = get(ax,'CurrentPoint');
      if isfield(app.ui.num,marker)
        app.ui.num.(marker).Value = curpt(1);
      else  % custom markers
        app.addCustomScore([],[],'','timing',curpt(1));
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
      
      scfg = struct('spwin__s',4/3,'spovl__pc',15/16*100,'movwin__s',1,'getnew',false, 'hotkeys', 'hgvc[]');
      scfg.maxhz  = maxhz;
      scfg.wfilt2 = [2,1];
      H = app.szplot.plotSpectro(app.ui.ax.spc, scfg);
      app.ui.ax.spc.Color = [0.2 0.2 0.2];
      
      xcfg = struct('name','spc','color','k');
      app.ui.mnu.spc.mark = app.addMarkerContextMenus(app.ui.ax.spc, xcfg);   
      
      if app.szplot.is_multichan
        yl = ylim(app.ui.ax.spc);
        ylim(app.ui.ax.spc,yl);          
      end      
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
      % app.changeScoreTab();  % show/hide time markers properly
      app.updateTimeMarker();
    end
    
    function cfg = plotPulso(app, sniplen)            
      
      % Plot pulsogram
%       if isfieldT(app.szdat,'Pulse')  % ismember('Pulse',app.szdat.Properties.VariableNames)         
        lpass = app.ui.btn.lppls.Value * 0.5;        
        cfg = struct('chan', 0, 'sniplen__ms', sniplen, 'smooth__sec', lpass, 'hotkeys', 'hgvc[]', 'marker_visible', false);
        if isfieldT(app.szdat,'Pulse')
          cfg.pulso_mode = "stim";
        else
          cfg.pulso_mode   = "findpeaks";
          cfg.findpeaks_ch = 1;
          cfg.findpeaks_bandpass__hz = [12 60];
          cfg.snip_offset__ms = 20;
        end
       
        old_pulso = app.pulsogram;
        % if ~isempty(app.linkaxesY)
          yl = ylim(app.ui.ax.pls);
        % end
        [H, app.pulsogram]  = app.szplot.plotPulso(app.ui.ax.pls, cfg);
        app.ui.ax.pls.Color = [0.2 0.2 0.2];
        
        xcfg = struct('name','pls','color','w');
        app.ui.mnu.pls.mark = app.addMarkerContextMenus(app.ui.ax.pls, xcfg);  
        
        % Response Delay
        if ndims(app.pulsogram.psnip) == 2
          app.pulsogram.psnip = reshape(app.pulsogram.psnip,[1 size(app.pulsogram.psnip)]);
        end
        DFIELDS = arrayfun(@(x) sprintf('RespDelay_Ch%d__ms',x), 1:size(app.pulsogram.psnip,1), 'UniformOutput', false);
        delays  = nan(size(DFIELDS));
        datmask = isfieldT(app.szdat,DFIELDS);
        delays(datmask)  = app.szdat{:,DFIELDS(datmask)};
        if ~isempty(old_pulso) && isfield(old_pulso,'respdelay__ms')
          app.pulsogram.respdelay__ms = old_pulso.respdelay__ms;
        elseif all(delays==0) && isfieldT(app.szdat,'Pulse')
          app.pulsogram.respdelay__ms = app.estimatePulsoRespDelay(app.pulsogram);
          app.ui.mnu.savedelay.Enable  = 'on';
          app.ui.mnu.savedelay.Checked = 'off';
        else
          app.pulsogram.respdelay__ms = delays;
          app.ui.mnu.savedelay.Enable  = 'off';
          app.ui.mnu.savedelay.Checked = 'on';
        end
        app.drawPulsoRespDelay();
        
        % if ~isempty(app.linkaxesY)
          ylim(app.ui.ax.pls,yl);          
        % end
        app.hideshowPlot([], 1, "pls");
        app.togglePulsoColormap();
      
    end
   
    function replotPowerRanges(app)
      if isempty(app.powcfg) || ~isfield(app.powcfg,'settings'), return; end

%       if isnumeric(mode)
%         replot_ids = mode;
%       else
        replot_ids = 1:numel(app.powcfg.settings);          
%       end

      for ii = replot_ids(:)'        
        switch app.powcfg.settings{ii}.type
          case "coastline"
            app.powcfg.settings{ii}.onset__ms = app.pulsogram.respdelay__ms;
          case "spectro"
        end
      end      
      
      app.szplot.replotRowerRanges(app.ui.ax.pow, app.powcfg, replot_ids);  
      app.updatePowerRanges(app.szdat.DivergentPoint__sec);
    end
    
    function powcfg = plotPowerRanges(app, spectralcfg, pulsocfg)
      
      % plot power signal
      powcfg = struct();
      powcfg.spectralcfg = spectralcfg;
      powcfg.pulsocfg    = pulsocfg;

      powcfg.hotkeys     = 'hgvc[]';
      powcfg.settings    = cell(8,1);
      powcfg.settings{1} = struct('mode',"dc",                  'type',"dc");
      powcfg.settings{2} = struct('mode',"total_coastline",     'type',"coastline", 'movwin__s',1, 'use_onset',1, 'onset__ms',app.pulsogram.respdelay__ms);
      powcfg.settings{3} = struct('mode',"immediate_coastline", 'type',"coastline", 'movwin__s',1, 'use_onset',1, 'onset__ms',app.pulsogram.respdelay__ms);
      powcfg.settings{4} = struct('mode',"secondary_coastline", 'type',"coastline", 'movwin__s',1, 'use_onset',1, 'onset__ms',app.pulsogram.respdelay__ms);
      powcfg.settings{5} = struct('mode',"total_spectral_power",'type',"spectral",  'movwin__s',1, 'stimlocked',0);
      powcfg.settings{6} = struct('mode',"total_spectral_power",'type',"spectral",  'movwin__s',1, 'stimlocked',1,'units',"%total");
      powcfg.settings{7} = struct('mode',"theta",               'type',"spectral",  'movwin__s',1, 'stimlocked',-1);
      powcfg.settings{8} = struct('mode',"betagamma",           'type',"spectral",  'movwin__s',1, 'stimlocked',-1);
      powcfg.settings{9} = struct('mode',"hfo_combined",        'type',"spectral",  'movwin__s',1, 'stimlocked',-1);
      [~, powcfg] = app.szplot.plotPowerRanges(app.ui.ax.pow, powcfg);

      xcfg = struct('name','pow','color','k');
      app.ui.mnu.pow.mark = app.addMarkerContextMenus(app.ui.ax.pow,xcfg);
      app.powcfg = powcfg;
      app.updatePowerRanges(app.szdat.DivergentPoint__sec);
      app.ui.ax.pow.XAxis.Exponent = 0;
      xtickformat(app.ui.ax.pow,'%g');
      
      % If there's is no raw eeg, then disable DC button
      if app.szplot.has_raweeg
        app.ui.btn.powcfg{1}.Enable = 'on';
      else
        app.ui.btn.powcfg{1}.Enable = 'off';
      end

    end
    
    function savePulsoRespDelay(app, src, evt)
      if isempty(app.pulsogram) || ~isfield(app.pulsogram,'respdelay__ms')
        return;
      end
      % save to db
      % save to szdat
      
%       szid = updateSzDb(me, szinfo, backup_on_save)
      pbar = waitbar(0, 'Updating Database ...', 'WindowStyle', 'modal');

      for ii = 1:numel(app.pulsogram.respdelay__ms)
        label = sprintf('RespDelay_Ch%d__ms',ii);
        app.szdat.(label) = app.pulsogram.respdelay__ms(ii);
      end
      
      waitbar(0.5, pbar);
      szid = app.db.updateSzDb(app.szdat, false);
      waitbar(1, pbar);

      app.ui.mnu.savedelay.Checked = 'on';
%       app.ui.mnu.savedelay.Enable  = 'off';
      close(pbar);
    end
    
    function delay = estimatePulsoRespDelay(app, pulso)
      % Examine the first 5 seconds of the pulsogram
      % - Look for the first peak
      % - Look for the last tuning point (2nd deriv) before first peak
      % - dT = Calculate time for turning point to 1st peak
      % - Set onset to be 2x dT before first peak
      
      ONSET_WINDOW__s    = 5;
      MOVMEAN__ms        = 2;
      MIN_PEAK_DELAY__ms = 5;
            
      nchan   = size(pulso.psnip,1);
      delay   = zeros(1,nchan);
      pulseon = pulso.pulseOn__sec(pulso.pulseOn__real);
      if ~isempty(pulseon)
        pmask   = pulso.pulseOn__real & pulso.pulseOn__sec <= pulseon(1) + ONSET_WINDOW__s;
        refmask = ~pulso.pulseOn__real & pulso.pulseOn__sec >= pulseon(1) - ONSET_WINDOW__s & pulso.pulseOn__sec < pulseon(1);
        resp    = pulso.psnip(:,:,pmask);
        ref     = mean(pulso.psnip(:,:,refmask),   3);
        var_ref = var (pulso.psnip(:,:,refmask),[],3);

        resp     = mean(resp,3);
        var_resp = var (pulso.psnip(:,:,pmask),[],3);
        std_comb = sqrt((var_resp + var_ref)/2);
        resp     = (resp-ref) ./ std_comb;

        dT    = median(diff(pulso.pulseT__ms));
        resp  = smoothdata(resp, 2, 'movmean', round(MOVMEAN__ms/dT));            
        % delay = nan(1,size(resp,1));           
        warning off
        for cc = 1:size(resp,1)       
          absresp   = abs(resp(cc,:));
          absresp   = absresp / max(rms(absresp),1);
          [~, locs] = findpeaks(absresp, 'MinPeakHeight', 0.7);

          if ~isempty(locs)
            loc1 = locs(find(locs > floor(MIN_PEAK_DELAY__ms / dT),1));
            if ~isempty(loc1)
            
%             [~, locs] = findpeaks(diff(resp(cc,1:loc1),1) > 0);
%             loc0 = locs(end);
%             delay(cc) = pulso.pulseT__ms(2*loc0 - loc1 + 1);

              resp_ = resp(cc,1:loc1) * sign(resp(cc,loc1));
              mresp = movmedian(resp_,2*round(MOVMEAN__ms/dT));
              loc01 = find(resp_ <= mresp, 1,'last');
              loc02 = find(diff(resp_,1) <= 0,1,'last');
              loc0  = max([loc01, loc02]);
              delay(cc) = pulso.pulseT__ms(loc0 + 1);
            end
          end
        end
        warning on
      end
    end
    
    function adjustPulsoRespDelay(app, src, evt)
      % Popup menu to adjust delay values
      delays = struct();
      for ii = 1:min(height(app.szplot.chlabel),numel(app.pulsogram.respdelay__ms))
        delays.(app.szplot.chlabel.ChannelID{ii}) = app.pulsogram.respdelay__ms(ii);
      end
      P = PropPane(delays, 'Adjust Pulso Response Delay');
      if ~P.isok, return; end
      
      app.pulsogram.respdelay__ms = cell2mat(struct2cell(P.Params))';
      app.ui.mnu.savedelay.Enable  = 'on';
      app.ui.mnu.savedelay.Checked = 'off';
      if app.ui.btn.onsetpls.Value
        app.drawPulsoRespDelay();
      end
      
      % Recalculate power lines      
      app.replotPowerRanges();
    end
    
    function drawPulsoRespDelay(app, src, evt, recalculate)

      if exist('recalculate','var') && recalculate
        app.pulsogram.respdelay__ms = app.estimatePulsoRespDelay(app.pulsogram);
        app.ui.mnu.savedelay.Enable  = 'on';
        app.ui.mnu.savedelay.Checked = 'off';        
        % Recalculate power lines
        app.replotPowerRanges();
      else
        recalculate = false;
      end
      
      % Toggle line visibility
      if recalculate || app.ui.btn.onsetpls.Value
        
        if ~isempty(app.ui.btn.onsetpls.UserData)
          try, delete(app.ui.btn.onsetpls.UserData.ylines); end
        end

        respdelay = app.pulsogram.respdelay__ms;
        yy = app.ui.ax.pls.UserData.ch_offset + ...
             respdelay.*app.ui.ax.pls.UserData.ch_scale;
        labels = arrayfun(@(x) sprintf('%dms',round(x)), respdelay, 'UniformOutput', false);
        onsetS.ylines = yline(app.ui.ax.pls, yy(~isnan(yy)), 'w', labels(~isnan(yy)), ...
          'FontSize', 6, 'LabelHorizontalAlignment', 'left');
        app.ui.btn.onsetpls.UserData = onsetS;
        app.ui.btn.onsetpls.Value    = 1;

      elseif ~isempty(app.ui.btn.onsetpls.UserData)
        delete(app.ui.btn.onsetpls.UserData.ylines);
      end
      
    end
    
    

    function drawCrosshair(app, src, evt, ax, xcfg)

      if isfield(app.ui.line, xcfg.name) && ~isempty(app.ui.line.(xcfg.name))
        try delete(app.ui.line.(xcfg.name)); end
        app.ui.line.(xcfg.name) = [];
      end
      if ~isempty(ax.UserData)
        curpt = get(ax,'CurrentPoint');
        if ax.UserData.ch_offset(end) > 0
          ch = find(-ax.UserData.ch_offset <= curpt(1,2), 1, 'first');
          yy = (curpt(1,2)+ax.UserData.ch_offset(ch)) / ax.UserData.ch_scale(ch);
        else
          ch = find(ax.UserData.ch_offset <= curpt(1,2), 1, 'first');
          yy = (curpt(1,2)-ax.UserData.ch_offset(ch)) / ax.UserData.ch_scale(ch);
        end
        xlabel = sprintf('%d%s',round(curpt(1,1)),ax.UserData.xunits);
        ylabel = sprintf('%d%s',round(round(yy)), ax.UserData.yunits);
        app.ui.line.(xcfg.name)(1) = xline(ax, curpt(1,1), '-', xlabel, 'Color', xcfg.color);
        app.ui.line.(xcfg.name)(2) = yline(ax, curpt(1,2), '-', ylabel, 'Color', xcfg.color);
      end
      
    end
    
    function clearCrosshair(app, src, evt, ax, xcfg)      
      if isfield(app.ui.line, xcfg.name) && ~isempty(app.ui.line.(xcfg.name))
        set(app.ui.line.(xcfg.name),'Visible','off');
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

    function setVAxes(app, src, evt)

      app.arrangePlotsVertical();
      
      axheights = struct();
      axheights.Stim_Axis        = app.ui.cfg.mainplots.Height("stm") * app.ui.cfg.mainplots.Show("stm");
      axheights.EEG_Axis         = app.ui.cfg.mainplots.Height("eeg") * app.ui.cfg.mainplots.Show("eeg");
      axheights.Photometry_Axis  = app.ui.cfg.mainplots.Height("phm") * app.ui.cfg.mainplots.Show("phm");
      axheights.Pulsogram_Axis   = app.ui.cfg.mainplots.Height("pls") * app.ui.cfg.mainplots.Show("pls");
      axheights.Spectrogram_Axis = app.ui.cfg.mainplots.Height("spc") * app.ui.cfg.mainplots.Show("spc");
      axheights.PowerRanges_Axis = app.ui.cfg.mainplots.Height("pow") * app.ui.cfg.mainplots.Show("pow");
      axheights.HFO_Axis         = app.ui.cfg.mainplots.Height("hfo") * app.ui.cfg.mainplots.Show("hfo");
      axheights.SIZE_NOTES       = {'Use negative values to set size by "proportions"',{1}};

%       channels = struct();
%       channels.EEG_Axis           = -1;
%       channels.Pulsogram_Axis     = 3;
%       channels.Spectrogram_Axis   = 3;
%       channels.PowerRanges_Axis    = -1;
%       channels.CHANNEL_COUNT_NOTE = {'-1 = show all',{1}};
      
      plotcfg = struct();
      plotcfg.Ax_Heights        = axheights;      
%       plotcfg.Viewable_Channels = channels;
      
      P = PropPane(plotcfg, 'Set Axes Heights');
      if ~P.isok, return; end

      AX = ["stm","eeg","phm","pls","spc","pow","hfo"];
      axheights = P.Params.Ax_Heights;
      app.ui.cfg.mainplots.Height(AX) = ...
        [axheights.Stim_Axis, axheights.EEG_Axis, axheights.Photometry_Axis, ...
         axheights.Pulsogram_Axis, axheights.Spectrogram_Axis, ...
         axheights.PowerRanges_Axis, axheights.HFO_Axis]';
      app.ui.cfg.mainplots.Show(AX) = ...
        [axheights.Stim_Axis, axheights.EEG_Axis, axheights.Photometry_Axis, ...
         axheights.Pulsogram_Axis, axheights.Spectrogram_Axis, ...
         axheights.PowerRanges_Axis, axheights.HFO_Axis]' ~= 0;
       
      for ii = 1:numel(AX)
        app.hideshowPlot([],app.ui.cfg.mainplots.Show(AX(ii)),AX(ii));
      end
       
%       tags = string({app.ui.lay.mainplotsV.Children.Tag});
%       app.ui.lay.mainplotsV.Heights = app.ui.cfg.mainplots.Height(tags);
       
%       channel_counts = P.Params.Viewable_Channels;
%       app.szplot.setAxViewableChannels(app.ui.ax.eeg, channel_counts.EEG_Axis);       
%       axs = [app.ui.ax.eeg, app.ui.ax.pls, app.ui.ax.phm, app.ui.ax.spc];
       
    end
    
    function setHAxes(app, src, evt)

      app.arrangePlotsHorizontal();
      
      axwidths = struct();
      axwidths.EEG_Axis         = app.ui.cfg.mainplots.Width("eeg") * app.ui.cfg.mainplots.Show("eeg");
      axwidths.Pulsogram_Axis   = app.ui.cfg.mainplots.Width("pls") * app.ui.cfg.mainplots.Show("pls");
      axwidths.Spectrogram_Axis = app.ui.cfg.mainplots.Width("spc") * app.ui.cfg.mainplots.Show("spc");
      axwidths.PowerRanges_Axis = app.ui.cfg.mainplots.Width("pow") * app.ui.cfg.mainplots.Show("pow");
      axwidths.HFO_Axis         = app.ui.cfg.mainplots.Width("hfo") * app.ui.cfg.mainplots.Show("hfo");
      axwidths.SIZE_NOTES       = {'Use negative values to set size by "proportions"',{1}};

      axheights = struct();
      axheights.Stim_Axis       = app.ui.cfg.mainplots.Width("stm") * app.ui.cfg.mainplots.Show("stm");
      axheights.Multichan_Axes  = app.ui.lay.mainplotsH.Heights(2);
      axheights.Photometry_Axis = app.ui.cfg.mainplots.Width("phm") * app.ui.cfg.mainplots.Show("phm");
      axheights.SIZE_NOTES       = {'Use negative values to set size by "proportions"',{1}};
      
%       channels = struct();
%       channels.EEG_Axis           = -1;
%       channels.Pulsogram_Axis     = 3;
%       channels.Spectrogram_Axis   = 3;
%       channels.PowerRanges_Axis    = -1;
%       channels.CHANNEL_COUNT_NOTE = {'-1 = show all',{1}};
      
      plotcfg = struct();
      plotcfg.Ax_Widths  = axwidths;      
      plotcfg.Ax_Heights = axheights;      
%       plotcfg.Viewable_Channels = channels;
      
      P = PropPane(plotcfg, 'Set Axes Heights');
      if ~P.isok, return; end

      AX = ["stm","eeg","phm","pls","spc","pow","hfo"];
      axwidths  = P.Params.Ax_Widths;
      axheights = P.Params.Ax_Heights;
      app.ui.cfg.mainplots.Width(AX) = ...
        [axheights.Stim_Axis, axwidths.EEG_Axis, axheights.Photometry_Axis, axwidths.Pulsogram_Axis, axwidths.Spectrogram_Axis, ...
         axwidths.PowerRanges_Axis, axwidths.HFO_Axis]';
      app.ui.cfg.mainplots.Show(AX) = ...
        [axheights.Stim_Axis, axwidths.EEG_Axis, axheights.Photometry_Axis, axwidths.Pulsogram_Axis, axwidths.Spectrogram_Axis, ...
         axwidths.PowerRanges_Axis, axwidths.HFO_Axis]' ~= 0;
      
      app.ui.lay.mainplotsH.Heights(2) = axheights.Multichan_Axes;
      for ii = 1:numel(AX)
        app.hideshowPlot([],app.ui.cfg.mainplots.Show(AX(ii)),AX(ii));
      end            
      
    end
    
    
    function deleteCustomScore(app, src, evt)
      idx = unique(app.ui.tbl.scorecustom.UserData(:,1));
      scorename = app.ui.tbl.scorecustom.Data(idx,2);
      resp = questdlg(['Deleted Score Items: ', strjoin(scorename,', '),' ?'],'Delete Scores','Yes','No','No');
      if strcmp(resp,'Yes')
        scorename = app.trimCustomTimeMarker(scorename);
        for ii = 1:numel(scorename)
          app.szplot.deleteCustomMarker(scorename{ii});
        end
        app.ui.tbl.scorecustom.Data(idx,:) = [];
      end
    end

    function addCustomScore(app, src, evt, scorename, scoretype, value)
      
      if ~exist('scorename','var'), scorename = ' ';      end
      if ~exist('scoretype','var'), scoretype = 'timing'; end
      if ~exist('value','var')
        if strcmp(scoretype,'text')
          value = '';
        else
          value = 0;
        end
      end

      NON_CUSTOM_SCORES = {'BehaviorGeneralize__sec','BehaviorStart__sec','DivergentPoint__sec','EndTime__sec',...
        'FoxtailChs','ParoxysmalStart__sec','RacineScore','SzEndType','SzNote','SzOnsetType'};

      scorenamelist = cellstr(unique(app.db.scoreboard.ScoreName)');
      scorenamelist = setdiff(scorenamelist, NON_CUSTOM_SCORES);

      [~,scoreidx] = ismember(scorename,scorenamelist);
      if scoreidx == 0
        scoreidx = numel(scorenamelist) + 1;
      end

      % User dialog
      newscore = struct();
      newscore.Name = [scorenamelist, scorename, {''}, {{scoreidx}}];
      newscore.Naming_Convention = '(Add "__sec" to end of timing scores)';
      newscore.Type = {'text','timing','value',scoretype};
      newscore.Value  = struct();
      newscore.Value.Time  = 0;
      newscore.Value.Value = 0;
      newscore.Value.Text  = '';
      switch scoretype
        case {'timing'}
          newscore.Value.Time  = value;
        case {'value'}
          newscore.Value.Value = value;
        case {'text'}
          newscore.Value.Text  = value;
      end
      P = PropPane(newscore, 'New Custom Score');
      if ~P.isok, return; end

      storename = strtrim(P.Params.Name);
      storetype = P.Params.Type;
      if isempty(storename), errordlg('Score name cannot be empty','Error','modal'); return; end

      % Check for overlaps with existing
      existing_names = NON_CUSTOM_SCORES;
      if ~isempty(app.ui.tbl.scorecustom.Data)
        existing_names = [existing_names'; app.ui.tbl.scorecustom.Data(:,2)];
      end
      if ismember(storename,existing_names), errordlg(sprintf('Score item "%s" already exists',storename), 'Error','modal'); return; end

      % Add to table
      newitem = {false, storename, P.Params.Value.Time, P.Params.Value.Value, P.Params.Value.Text, storetype};      
      app.ui.tbl.scorecustom.Data = [newitem; app.ui.tbl.scorecustom.Data];      

      % Add time line
      if strcmp(scoretype,'timing')
        axs = [app.ui.ax.eeg, app.ui.ax.pls, app.ui.ax.phm, app.ui.ax.spc];
        label = app.trimCustomTimeMarker(newitem{2});
        linespecs = {newitem{3}, 'LineWidth',1, 'Color',app.szplot.cmap.custommarker, 'Alpha',0.4, 'Label', label, 'FontSize', 6}; %, 'interpreter', 'none'};
        app.szplot.addCustomMarker(axs, linespecs);
      end
      
    end

    function addSzNote(app, src, evt)
      resp = inputdlg({'New Seizure Note:','User ID:'},'Add Seizure Note',[1 100; 1 10]);
      if isempty(resp), return; end
      if isempty(resp{2}), errordlg('User ID cannot be empty', 'Error','modal'); return; end

      existing_users = upper(app.ui.tbl.scorenotes.Data(:,1));
      if ismember(upper(resp{2}),existing_users), errordlg(sprintf('Note from "%s" already exists',resp{2}), 'Error','modal'); return; end
      
      app.ui.tbl.scorenotes.Data = [{upper(resp{2}), resp{1}}; app.ui.tbl.scorenotes.Data];      
      app.saveSzNotes(app.ui.tbl.scorenotes.Data(1,:));
    end

    function editSzNote(app, src, evt)
      idx = unique(app.ui.tbl.scorenotes.UserData(:,1));
      if isempty(idx), return; end
      idx = idx(1);
      
      userid = upper(app.ui.tbl.scorenotes.Data{idx,1});
      sznote = app.ui.tbl.scorenotes.Data(idx,2);
      resp = inputdlg([userid,' Note:'],'Edit Seizure Note',1,sznote);
      if isempty(resp), return; end

      app.ui.tbl.scorenotes.Data{idx,2} = resp{1};
      app.saveSzNotes(app.ui.tbl.scorenotes.Data{idx,2});
    end

    function deleteSzNote(app, src, evt)
      idx = unique(app.ui.tbl.scorenotes.UserData(:,1));
      users = app.ui.tbl.scorenotes.Data(idx,1);
      resp = questdlg(['Deleted notes from: ', strjoin(users,', '),' ?'],'Delete Notes','Yes','No','No');
      if strcmp(resp,'Yes')
        deleted_score = app.ui.tbl.scorenotes.Data(idx,:);
        app.ui.tbl.scorenotes.Data(idx,:) = [];
        deleted_score{:,2} = {''};
        app.saveSzNotes(deleted_score);
      end
    end
        
    function saveSzNotes(app, scorenotes)
      score = struct();
      score.UserID    = string(scorenotes(:,1));
      score.ScoreText = string(scorenotes(:,2));
      score = struct2table(score);
      score.SeizureID(:)      = app.szdat.SeizureID;
      score.ScoreName(:)      = "SzNote";
      score.ScoreType(:)      = "text";
      score.ScoreValue(:)     = 0;
      score.ScoreTime__sec(:) = 0;
      score.ModifiedDate(:)   = datetime();
      score.DBTABLE(:)        = false;
      
      pbar = waitbar(0.5, 'Updating Database ...', 'WindowStyle', 'modal');
      [app.szdat, isok] = app.db.addSzDatScore(app.szdat, score, [], false);      
      close(pbar);
    end
    
    function plotAllScores(app)
      dat = app.ui.tbl.scoretable.Data;
      app.initCustomMarkers(dat(:,[1 3 4 7]));      
      app.showAllScorePlots();
    end
    
    function initCustomMarkers(app, dat)

      DEFAULT_LINESPEC = {'Alpha',0.4, 'FontSize', 8, 'interpreter', 'none'};
      
      linespecs = {};
      for ii = 1:size(dat,1)
        if ~strcmp(dat{ii,4},'timing'), continue; end
        ltag = app.getScoreLabel(dat{ii,1},dat{ii,2});
        switch dat{ii,2}
          case {'DivergentPoint__sec'}
            ls_ = {dat{ii,3}, 'LineWidth',1, 'Color',app.szplot.cmap.szstart, 'Label',ltag};
          case {'ParoxysmalStart__sec'}
            ls_ = {dat{ii,3}, 'LineWidth',1, 'Color',app.szplot.cmap.parox,   'Label',ltag};
          case {'BehaviorStart__sec'}
            ls_ = {dat{ii,3}, 'LineWidth',1, 'Color',app.szplot.cmap.behav,   'Label',ltag};
          case {'BehaviorGeneralize__sec'}
            ls_ = {dat{ii,3}, 'LineWidth',1, 'Color',app.szplot.cmap.begen,   'Label',ltag};
          case {'EndTime__sec'}            
            ls_ = {dat{ii,3}, 'LineWidth',2, 'Color',app.szplot.cmap.szend,   'Label',ltag};    
            
          otherwise
            ls_ = {dat{ii,3}, 'LineWidth',1, 'Color',app.szplot.cmap.custommarker, 'Label',ltag};
        end        
        linespecs{end+1} = [ls_, DEFAULT_LINESPEC];        
      end      
      
      axs = [app.ui.ax.eeg, app.ui.ax.phm, app.ui.ax.pls, app.ui.ax.spc, app.ui.ax.pow];
      app.szplot.plotCustomMarkers(axs, linespecs);
      
    end    
    
    function showAllScorePlots(app, src, evt)
      
      if app.ui.lay.scoretabs.SelectedTab ~= app.ui.tab.scoresall
        mode = '<hide all>';
      else
        mode = app.ui.lst.sbshow.String{app.ui.lst.sbshow.Value};
      end

      % Label mode
      label_mode = app.ui.lst.marklbl.String{app.ui.lst.marklbl.Value};
      switch label_mode
        case 'V labels'
          label_mode = "vertical";
        case 'H labels'
          label_mode = "horizontal";
        otherwise
          label_mode = "none";
      end
      
      switch mode
        case {'<hide all>'}
          app.szplot.hideCustomMarkers();
          app.ui.tbl.scoretable.Data(:,2) = {false};

        case {'_ALL'}
          app.szplot.showCustomMarkers('*', label_mode);          
          app.ui.tbl.scoretable.Data(:,2) = {true};
          
        case {'_DBTABLE'}
          app.szplot.hideCustomMarkers();
          dat = app.ui.tbl.scoretable.Data;
          labels = {};
          for ii = 1:size(dat,1)
            if startsWith(dat{ii,1},'*')
              labels = [labels, app.getScoreLabel(dat{ii,1},dat{ii,3})];
              app.ui.tbl.scoretable.Data{ii,2} = true;
            else
              app.ui.tbl.scoretable.Data{ii,2} = false;
            end
          end
          app.szplot.showCustomMarkers(labels, label_mode);
          
        case {'<custom>'}
          app.szplot.hideCustomMarkers();
          dat = app.ui.tbl.scoretable.Data;
          labels = {};
          for ii = 1:size(dat,1)
            if dat{ii,2}
              labels = [labels, app.getScoreLabel(dat{ii,1},dat{ii,3})];
            end
          end
          app.szplot.showCustomMarkers(labels, label_mode);
          
        otherwise
          app.szplot.hideCustomMarkers();
          app.szplot.showCustomMarkers([mode,'*'], label_mode);
          app.ui.tbl.scoretable.Data(:,2) = num2cell(endsWith(app.ui.tbl.scoretable.Data(:,1), mode));
      end
      
    end
    
    function hideAllScorePlots(app)
      app.szplot.hideCustomMarkers();
    end
    
    function changeScoreTab(app, src, evt)   
      if exist('evt','var')
        if evt.OldValue == app.ui.tab.scoreedit && ~isempty(app.szlock)
          errordlg('Please save your scores before changing tabs.','Error','modal');
          app.ui.lay.scoretabs.SelectedTab = app.ui.tab.scoreedit;
          return;
        end
      end
      
      selectedTab = app.ui.lay.scoretabs.SelectedTab;
      if selectedTab == app.ui.tab.scoresall
        app.szplot.showMarker([],false);
        app.setScoreTable();
      else
        app.hideAllScorePlots();
      end
      if selectedTab == app.ui.tab.scoreedit
        scoretag = app.ui.lst.scoretag.String{app.ui.lst.scoretag.Value};
        app.setScoreTag(scoretag);
        app.szplot.showMarker([],true);
      end
    end
    
    function label = getScoreLabel(app, userid, scorename)
      if ~isempty(userid)
        label = [userid,'::',scorename];
        if label(1) == '*'
          label = label(2:end);
        end
      else
        label = scorename;
      end
      if endsWith(label,'__sec')
        label = label(1:end-5);
      end      
    end   
    
    function plotSelectedScores(app, src, evt)
      app.ui.lst.sbshow.Value = find(strcmp(app.ui.lst.sbshow.String,'<custom>'));
      app.showAllScorePlots();
    end
    
    function setDbtableFlag(app, src, evt)
      rows = unique(app.ui.tbl.scoretable.UserData(:,1));
      dat  = app.ui.tbl.scoretable.Data(rows,:);
      if isempty(dat)
        msgbox('Please highlight the table rows to make then _DBTABLE default values.', ...
          'Set DB scores');
        return; 
      end
            
      % Confirm before proceeding ... this takes time
      resp = questdlg('This will set the selected items to be the default _DBTABLE score. Proceed?', ...
        'Set DB scores', 'Proceed','Cancel','Proceed');
      if ~strcmp(resp,'Proceed'), return; end
      
      score = struct();
      score.UserID         = string(dat(:,1));
      score.ScoreName      = string(dat(:,3));
      score.ScoreType      = string(dat(:,7));
      score.ScoreText      = string(dat(:,6));
      score.ScoreValue     = cell2mat(dat(:,5));
      score.ScoreTime__sec = cell2mat(dat(:,4));
      score = struct2table(score);
      
      score.SeizureID(:)      = app.szdat.SeizureID;
      score.ModifiedDate(:)   = datetime();
      score.DBTABLE(:)        = true;
      
      starred = startsWith(score.UserID,'*');
      score.UserID(starred) = extractAfter(score.UserID(starred),'*');
      score = score(score.UserID ~= "_DBTABLE",:);
      
      pbar = waitbar(0.5, 'Updating Database ...', 'WindowStyle', 'modal');
      [app.szdat, isok] = app.db.addSzDatScore(app.szdat, score, [], false);      
      app.ui.lay.scoreedit.UserData = "dirty";
      app.setScoreTable();
      close(pbar);
    end
    
    function editCustomScoreCell(app, src, evt)
      dat = app.ui.tbl.scorecustom.Data(evt.Indices(1,1),:);      
      if ~strcmp(dat{6},'timing'), return; end

      if evt.Indices(1,2) == 3
        % Change position
        app.szplot.updateCustomMarkerX(dat{2}, evt.NewData);
        
      elseif evt.Indices(1,2) == 2
        % Change name
        labels = app.trimCustomTimeMarker({evt.PreviousData, evt.NewData});
        app.szplot.updateCustomMarkerID(labels{1}, labels{2});
        
      end
    end

    function stepCustomScoreTime(app, src, evt)
      scorename = app.ui.lab.timestep.UserData;
      if isempty(scorename), return; end
      
      [~,idx] = ismember(scorename, app.ui.tbl.scorecustom.Data(:,2));
      if isempty(idx), return; end
      
      app.ui.tbl.scorecustom.Data{idx,3} = src.Value;
      label = app.trimCustomTimeMarker(scorename);
      app.szplot.updateCustomMarkerX(label, src.Value);
    end
    
    function hideshowPlot(app, src, mode, target)
      
      if ~isempty(src)
        mode = src.Value;
        
        % Save existing sizes
        if app.ui.lay.mainplots.Heights(2) ~= 0
          if ~isempty(app.ui.lay.mainplotsV.Children)
            tags = string({app.ui.lay.mainplotsV.Children.Tag});
            app.ui.cfg.mainplots.Height(tags) = flipud(app.ui.lay.mainplotsV.Heights);
          end
        elseif app.ui.lay.mainplots.Heights(1) ~= 0
          tags = [app.ui.lay.plotsH(2,:).Children];
          if ~isempty(tags)
            tags = string({tags.Tag});
            app.ui.cfg.mainplots.Width(tags) = app.ui.lay.mainplotsH.Widths(1:numel(tags));
          end
          if app.ui.lay.mainplotsH.Heights(1) > 0
            app.ui.cfg.mainplots.Width("stm") = app.ui.lay.mainplotsH.Heights(1);
          end
          if app.ui.lay.mainplotsH.Heights(3) > 0
            app.ui.cfg.mainplots.Width("phm") = app.ui.lay.mainplotsH.Heights(3);
          end
        end
        
      else        
        switch target
          case "stm"
            src = app.ui.btn.showStim;
          case "eeg"              
            src = app.ui.btn.showEEG;
          case "phm"
            src = app.ui.btn.showPhotom;
          case "pls"
            src = app.ui.btn.showPulso;
          case "spc"
            src = app.ui.btn.showSpectro;
          case "pow"
            src = app.ui.btn.showPower;
          case "hfo"
            src = app.ui.btn.showHFO;
          otherwise
            return;
        end        
        src.Value = mode;
      end
      
      % Update button look
      if mode
        set(src, app.ONPLOT_STYLE{:});
      else
        set(src, app.OFFPLOT_STYLE{:});
      end

      % Hide:
      % 1. Make invisible
      % 2. Unset Parent
      % 3. Remove Layout 
      
      % view = "vertical";
      if app.ui.lay.mainplots.Heights(2) ~= 0
        
        % Show or hide plots
        switch target
          case "stm"
            target_plot = app.ui.lay.plot_stim;
          case "eeg"              
            target_plot = app.ui.lay.plot_eeg;
          case "phm"
            target_plot = app.ui.lay.plot_phm;
          case "pls"
            target_plot = app.ui.lay.plot_pls;
          case "spc"
            target_plot = app.ui.lay.plot_spc;
          case "pow"
            target_plot = app.ui.lay.plot_pow;
          case "hfo"
            target_plot = app.ui.lay.plot_hfo;
          otherwise
            return;
        end
              
        if mode
          target_plot.Visible  = 'on';
          target_plot.Parent   = app.ui.lay.mainplotsV;
          app.ui.cfg.mainplots.Show(target) = true;
        else
          target_plot.Visible  = 'off';
          target_plot.Parent   = [];
          app.ui.cfg.mainplots.Show(target) = false;
        end

        if isempty(app.ui.lay.mainplotsV.Children), return; end
        
        % Rearrange plots in pre-determined order        
        PLOT_ORDER    = fliplr({'stm','eeg','phm','pls','spc','pow','hfo'});
        visible_plots = {app.ui.lay.mainplotsV.Children.Tag};
        [mem,loc]     = ismember(PLOT_ORDER, visible_plots);
        app.ui.lay.mainplotsV.Children = app.ui.lay.mainplotsV.Children(loc(mem));

        visible_plots = string({app.ui.lay.mainplotsV.Children.Tag});
        app.ui.lay.mainplotsV.Heights  = flipud(app.ui.cfg.mainplots.Height(visible_plots));

        if visible_plots{end} == "stm" && numel(visible_plots) > 1
          xtick = visible_plots(end-1);
          visible_plots = visible_plots(1:end-2);         
          app.ui.cfg.mainplots.AxLay("stm").Heights = [-1 0];
        else
          xtick = visible_plots(end);
          visible_plots = visible_plots(1:end-1);
        end
        app.ui.cfg.mainplots.AxLay(xtick).Heights = [-1 15];
        set(app.ui.cfg.mainplots.Ax(xtick), 'XTickLabelMode', 'auto');
        xtickformat(app.ui.cfg.mainplots.Ax(xtick),'%g');
        
        for ii = visible_plots
          app.ui.cfg.mainplots.AxLay(ii).Heights = [-1 5];
          set(app.ui.cfg.mainplots.Ax(ii), 'XTickLabel', []);          
        end
        
      % view = "horizontal";
      elseif app.ui.lay.mainplots.Heights(1) ~= 0
        
        % Show or hide plots
        switch target
          case "eeg"              
            target_plot = app.ui.lay.plot_eeg;
          case "pls"
            target_plot = app.ui.lay.plot_pls;
          case "spc"
            target_plot = app.ui.lay.plot_spc;
          case "pow"
            target_plot = app.ui.lay.plot_pow;
          case "hfo"
            target_plot = app.ui.lay.plot_hfo;
            
          case "stm"
            if mode
              [app.ui.lay.axstimH.Visible]      = deal('on');
              app.ui.cfg.mainplots.Show(target) = true;
              app.ui.lay.mainplotsH.Heights(1)  = app.ui.cfg.mainplots.Width(target);
            else
              [app.ui.lay.axstimH.Visible]      = deal('off');
              app.ui.cfg.mainplots.Show(target) = false;            
              app.ui.lay.mainplotsH.Heights(1)  = 0;
            end          
            return;
            
          case "phm"
            if mode
              app.ui.lay.plot_phm.Visible       = 'on';
              app.ui.cfg.mainplots.Show(target) = true;
              app.ui.lay.mainplotsH.Heights(3)  = app.ui.cfg.mainplots.Width(target);
            else
              app.ui.lay.plot_phm.Visible       = 'off';
              app.ui.cfg.mainplots.Show(target) = false;            
              app.ui.lay.mainplotsH.Heights(3)  = 0;
            end          
            return;
            
          otherwise
            return;
        end
              
        if mode
          target_plot.Visible  = 'on';
          app.ui.cfg.mainplots.Show(target) = true;
        else
          target_plot.Visible  = 'off';
          target_plot.Parent   = [];
          app.ui.cfg.mainplots.Show(target) = false;
        end
        
        % Rearrange plots in pre-determined order
        PLOT_ORDER = ["eeg","pls","spc","pow","hfo"];
        pos = 1;
        for ii = 1:numel(PLOT_ORDER)
          if app.ui.cfg.mainplots.Show(PLOT_ORDER(ii))
            app.ui.cfg.mainplots.Handle(PLOT_ORDER(ii)).Parent = app.ui.lay.plotsH(2,pos);
            if pos == 1
              app.ui.cfg.mainplots.AxLay(PLOT_ORDER(ii)).Widths = [75 -1 0];
              ytick = app.ui.ax.eeg.YTick;
              yticklabel = app.ui.ax.eeg.YTickLabel;
              set(app.ui.cfg.mainplots.Ax(PLOT_ORDER(ii)), 'YTick', ytick, 'YTickLabel', yticklabel);
            else
              app.ui.cfg.mainplots.AxLay(PLOT_ORDER(ii)).Widths = [0 -1 0];
              set(app.ui.cfg.mainplots.Ax(PLOT_ORDER(ii)), 'YTickLabel', []);
            end
            if app.ui.cfg.mainplots.Width(PLOT_ORDER(ii)) == 0
              app.ui.cfg.mainplots.Width(PLOT_ORDER(ii)) = -1;
            end
            pos = pos + 1;
          end
        end
        tags = [app.ui.lay.plotsH(2,:).Children];
        tags = string({tags.Tag});
        app.ui.lay.mainplotsH.Widths(:) = 0;
        app.ui.lay.mainplotsH.Widths(1:numel(tags)) = app.ui.cfg.mainplots.Width(tags);
        
      end      
      
    end
    
    function movePhotomAx(app, src, evt, idx)
      if app.ui.lay.mainplots.Heights(1) == 0, return; end
      app.ui.lay.plot_phm.Parent = app.ui.lay.plotsH(3,idx);
      if idx == 1
        app.ui.lay.axphm.Widths  = [75 -1 0];
      else
        app.ui.lay.axphm.Widths  = [0 -1 0];
      end
    end
    
  end
  
  
  methods (Static)
    function move2layout(lay1, lay2)
      class1 = class(lay1);
      class2 = class(lay2);
      
      switch class1
        case {'uix.VBox','uix.VBoxFlex'}
          axsize = lay1.Heights;
        case {'uix.HBox','uix.HBoxFlex'}
          axsize = lay1.Widths;
        case {'uix.Grid','uix.GridFlex'}
          axsize{1} = lay1.Widths;
          axsize{2} = lay1.Heights;
        otherwise
          axsize = [];
      end
      
      for ii = numel(lay1.Children):-1:1
        hh = lay1.Children(ii);
        hh.Parent = lay2;
      end
      
      if ~iscell(axsize)
        switch class2
          case {'uix.VBox','uix.VBoxFlex'}
            lay2.Heights(1:numel(axsize)) = axsize;
          case {'uix.HBox','uix.HBoxFlex'}
            lay2.Widths(1:numel(axsize))  = axsize;
        end
      else
        switch class2
          case {'uix.Grid','uix.GridFlex'}
            % swap widths and height?
            lay2.Heights(1:numel(axsize{1})) = axsize{1};
            lay2.Widths(1:numel(axsize{2}))  = axsize{2};
        end
      end
    end

    function markerNames = trimCustomTimeMarker(markerNames)
      if ~iscell(markerNames)
        if endsWith(markerNames,'__sec')
          markerNames = markerNames(1:end-5);
        end
      else
        for ii = 1:numel(markerNames)
          if endsWith(markerNames{ii},'__sec')
            markerNames{ii} = markerNames{ii}(1:end-5);
          end
        end
      end
    end

  end
  
end