classdef SunLabExcelDb4 < handle
  
  %% VERSION 4 changes
  % - New flexible scoreboard2 backend
  % - New mixed epoch/seziure backend
  % - Automatic archival deletion
  
  properties (Constant)    
    VERSION  = 'v4.4.13, 2026.2.3';
    TEMPLATE_DB sunlab.szdb.SunLabExcelDb4 = sunlab.szdb.SunLabExcelDb4();
  
    WORKSHEETS = ["README", "Settings",   "Mouse",   "Recordings", "RecEvents", "Seizures", "ScoreBoard2", "Epochs",  "DBHistory"];
    DBPROPS    = ["README", "dbsettings", "mousedb", "recdb",      "recevtdb",  "szdb",     "scoreboard",  "epochdb", "dbhistory"];
  end
  
  properties (SetAccess=protected)
    excelfile
    is_valid  logical = false;
    readonly  logical = true;
    has_excel logical = false;

    dbsettings
    recdb
    recevtdb
    epochdb
    szdb
    scoreboard
    mousedb
    dbhistory   
    
    % Separate mouse database
    mousemaster
    
    % Joint tables for easy data access
    grandsztable
    grandrectable
    grandmousetable
    
    README    
  end

  properties (Access=protected)
    template_check logical = true;
  end
  
  methods
    
    function me = SunLabExcelDb4(excelfile, mode)
      
      % Empty input, load template
      if ~exist('excelfile','var')
        tmppath   = fileparts(mfilename('fullpath'));
        excelfile = fullfile(tmppath,'SunLabExcelDb_template.xls');
        mode      = "AS-IS";
        try
          writetable(table(),excelfile,'Sheet','Test','UseExcel',true);
          me.has_excel = true;
        end    
      else
        me.has_excel = me.TEMPLATE_DB.has_excel;
      end
      
      me.excelfile = excelfile;
      if ~isfile(excelfile)
        warning('SunLabExcelDb4::SunLabExcelDb4() File "%s" not found.',excelfile);
        return; 
      end
      if exist('mode','var')
        if islogical(mode) && mode
          me.readonly = false;
        elseif isstring(mode) && mode == "AS-IS"
          me.template_check = false;
        end
      end

      me.is_valid = me.loadDb();
    end
    
    function isok = loadDb(me, sheets)

      if ~exist('sheets','var') || isempty(sheets)
        sheets = {'Settings','Mouse','Recordings','RecEvents','Epochs','Seizures','ScoreBoard','README'};
      elseif ~iscell(sheets)
        sheets = {sheets};
      end
      
      isok = false;
      try
        for ss = 1:numel(sheets)
          switch sheets{ss}
            case {'Mouse'}
              me.mousedb  = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Mouse','TextType','string'),'UseExcel',false);
              if isfield(me.dbsettings,'MouseDb')
                me.mousemaster = sunlab.szdb.SunLabMouseExcelDb(me.dbsettings.MouseDb, ~me.readonly);           
              else
                me.mousemaster = sunlab.szdb.SunLabMouseExcelDb();
              end
            case {'Recordings'}
              me.recdb      = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Recordings','TextType','string'),'UseExcel',false);
            case {'RecEvents'}
              me.recevtdb   = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','RecEvents','TextType','string'),'UseExcel',false);
            case {'Epochs'}
              try
                me.epochdb  = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Epochs','TextType','string'),'UseExcel',false);
              catch
                me.epochdb  = me.TEMPLATE_DB.epochdb([],:);
              end
            case {'Seizures'}
              me.szdb       = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Seizures','TextType','string'),'UseExcel',false);
            case {'ScoreBoard'}
              me.scoreboard = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','ScoreBoard2','TextType','string'),'UseExcel',false);
            case {'Settings'}
              opts = detectImportOptions(me.excelfile,'Sheet','Settings');
              opts = setvartype(opts, 2, 'char');
              opts.DataRange = 'A2';
              me.dbsettings = readtable(me.excelfile,opts,'ReadRowNames',true,'UseExcel',false);
              me.dbsettings = rows2vars(me.dbsettings);
              me.dbsettings.Properties.VariableNames{1} = 'SettingName';
              me.dbsettings = table2struct(me.dbsettings);
              me.dbsettings = me.normalizeDbSettings(me.dbsettings);
            case {'README'}
              try
                readme = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','README','TextType','string'),'UseExcel',false);
                me.README = struct();
                % split by worksheet
                [uidx,usheet] = findgroups(readme.Worksheet);
                for ii = 1:numel(usheet)
                  dbname = me.DBPROPS(string(usheet(ii))==me.WORKSHEETS);
                  if ~isempty(dbname)
                    readme_ = readme{uidx==ii,{'Field','Description'}};
                    me.README.(dbname) = cell2struct(cellstr(readme_(:,2)),readme_(:,1));
                  end
                end
              catch E
%                 E.getReport
                me.README = me.TEMPLATE_DB.README;
              end
          end
        end
        me.dbhistory = readtable(me.excelfile,'Sheet','DBHistory');
        
        % Check against template file
        if me.template_check
          dbchanged = me.align2template();
        end
        
        % Clean up bad data
        me.mousedb    = me.mousedb(me.mousedb.Mouse  ~= "" & ~ismissing(me.mousedb.Mouse),  :);
        me.recdb      = me.recdb  (me.recdb.EXPID    ~= "" & ~ismissing(me.recdb.EXPID),    :);
        me.szdb       = me.szdb   (me.szdb.SeizureID ~= "" & ~ismissing(me.szdb.SeizureID), :);
        
        % review keys
        me.reviewKeys();
        
        % Fill in empty strings properly
        me.mousedb    = fillmissing(me.mousedb,   'constant',"",'DataVariables',@isstring);
        me.recdb      = fillmissing(me.recdb,     'constant',"",'DataVariables',@isstring);
        me.recevtdb   = fillmissing(me.recevtdb,  'constant',"",'DataVariables',@isstring);
        me.epochdb    = fillmissing(me.epochdb,   'constant',"",'DataVariables',@isstring);
        me.szdb       = fillmissing(me.szdb,      'constant',"",'DataVariables',@isstring);
        me.scoreboard = fillmissing(me.scoreboard,'constant',"",'DataVariables',@isstring);
        me.scoreboard.UserID = upper(me.scoreboard.UserID);
        me.recdb      = me.normalizeDbTablePaths(me.recdb, ["TankPath"], true);
        me.szdb       = me.normalizeDbTablePaths(me.szdb, ["TankPath"], true);

        % Set up row names
        me.mousedb   .Properties.RowNames = me.mousedb.Mouse;
        me.recdb     .Properties.RowNames = me.recdb.EXPID;
%         me.recevtdb  .Properties.RowNames = me.recevtdb.EVID;
        me.epochdb   .Properties.RowNames = me.epochdb.EXPID;
        me.szdb      .Properties.RowNames = me.szdb.SeizureID;
        me.scoreboard.Properties.RowNames = me.scoreboard.SeizureID + "::" + me.scoreboard.UserID + "::" + me.scoreboard.ScoreName;
        
        % Create combined tables for easy ccess 
        me.updateGrandTables();

        % Trim backup copies every 1 month, doesn't matter if fails
        try 
          currdate = datetime();
          if days(currdate - datetime(me.dbsettings.ArchivalReview)) > 30
            me.trimBackup();
            me.dbsettings.ArchivalReview = char(currdate);
            me.saveDbSettings();
          end 
        end
        
        isok = true;
      catch Error
        Error.getReport()
      end
    end


    function dbchanged = align2template(me)
%       dbtables = {'mousedb', 'recdb',      'epochdb',    'szdb', 'coordb', 'scoreboard', 'dbhistory'};
%       wsnames  = {'Mouse',   'Recordings', 'Epochs', 'Seizures', 'Coords', 'ScoreBoard', 'DBHistory'};
      dbtables = {'recdb',      'recevtdb',  'epochdb',    'szdb', 'scoreboard',  'dbhistory'};
      wsnames  = {'Recordings', 'RecEvents', 'Epochs', 'Seizures', 'ScoreBoard2', 'DBHistory'};
      dbchanged = false;

      % FIXME: Check data type
      
      % Check all tables contains the template fields (or add template fields)
      for tt = 1:numel(dbtables)                
        tmpvars = me.TEMPLATE_DB.(dbtables{tt}).Properties.VariableNames;
        if isempty(me.(dbtables{tt}))   
          % replace empty table with template, 
          % this will set up the correponding data type for each column
          diffvars = setdiff(me.(dbtables{tt}).Properties.VariableNames, tmpvars);
          newtable = me.TEMPLATE_DB.(dbtables{tt})([],:);
          me.(dbtables{tt}) = [newtable, me.(dbtables{tt})(:,diffvars)];
        else
          missing_vars = ~ismember(tmpvars, me.(dbtables{tt}).Properties.VariableNames);
          if any(missing_vars)
            missing_vars = tmpvars(missing_vars);
            for vv = 1:numel(missing_vars)
              me.(dbtables{tt}).(missing_vars{vv})(:) = me.TEMPLATE_DB.(dbtables{tt}).(missing_vars{vv})(1);
            end
            warning('New variable added to %s Worksheet: %s', wsnames{tt}, strjoin(missing_vars,', '));
            disp(' ');
            dbchanged = true;
          end
        end
      end
            
      % Check all dbsettings are in place (or add template fields)
      tmpvars = fieldnames(me.TEMPLATE_DB.dbsettings);
      missing_vars = ~ismember(tmpvars, fieldnames(me.dbsettings));
      if any(missing_vars)
        missing_vars = tmpvars(missing_vars);
        for vv = 1:numel(missing_vars)
          me.dbsettings.(missing_vars{vv}) = me.TEMPLATE_DB.dbsettings.(missing_vars{vv});
        end
        warning('New fields added to Settings Worksheet: %s', strjoin(missing_vars,', '));
        disp(' ');
        dbchanged = true;
      end
      
      % Update settings version to template
      % This will be saved if settings is saved.
      me.dbsettings.Version = me.TEMPLATE_DB.dbsettings.Version;

    end
    
    function reviewKeys(me)
      
      % Seizures and EXPID
      szexp = unique(me.szdb.EXPID);
      szexp = szexp(szexp ~= "" & ~ismissing(szexp));
      if ~isempty(szexp)
        missing = szexp(~ismember(szexp, me.recdb.EXPID));
        if ~isempty(missing)
          warning off
          idx = height(me.recdb) + (1:numel(missing));
          [mouse, tdtfolder]      = cellfun(@(x) strtok(x(4:end),'_'), cellstr(missing), 'UniformOutput', false);
          [expdate, exptime]      = cellfun(@(x) strtok(x(3:end),'-'), tdtfolder,        'UniformOutput', false);
          me.recdb.EXPID(idx)     = missing;
          me.recdb.Mouse(idx)     = string(mouse);
          me.recdb.TDTFolder(idx) = missing;
          try
          me.recdb.ExperimentDate(idx) = datetime(string(expdate)+string(exptime),'InputFormat','yyMMdd-HHmm');
          catch E
            E
          end
          warning on
        end
      end

      % review mousedb
      recmouse = unique(me.recdb.Mouse);
      recmouse = recmouse(recmouse ~= "" & ~ismissing(recmouse));
      if ~isempty(recmouse)
        missing  = recmouse(~ismember(recmouse, me.mousedb.Mouse));
        if ~isempty(missing)
          warning off
          me.mousedb.Mouse(end+(1:numel(missing))) = missing;
          warning on
        end
      end
      
      % Add new mice to mousemaster
      if ~isempty(me.mousemaster) && ~isempty(me.mousemaster.mousedb)
        missing = me.mousedb.Mouse(~ismember(me.mousedb.Mouse, me.mousemaster.mousedb.Mouse));
        if ~isempty(missing)
          me.mousemaster.addMousePlaceholders(missing);
        end
      end
      
      % Identify and remove any repeated rows in ScoreBoard
      if ~isempty(me.scoreboard)
        sb = sortrows(me.scoreboard,'ModifiedDate','ascend','MissingPlacement','first');
        [~,idx] = unique(sb(:,{'SeizureID','UserID','ScoreName'}), 'rows', 'last');
        if numel(idx) ~= height(me.scoreboard)  % avoid reassignment to speed up
          me.scoreboard = sb(idx,:);
        end
      end
    end
    
    
    function [expid, standad_id] = findExpID(me, expdat)
      
      % Identify experiment ID
      standad_id = me.buildExpID(expdat.info.blockname, expdat.info.mouse);
      exprec     = find(me.recdb.EXPID == standad_id, 1);
      if ~isempty(exprec)
        expid = standad_id;
        return;
      end
      
      % Look harder by matching tdt folder information
      % Maybe EXPID did not follow naming convention
      matfolder = expdat.tdtfolder;
      mouse     = extract(expdat.info.mouse, digitsPattern);      
      exprec    = arrayfun(@(x,y) contains(matfolder,x) && contains(y,mouse), ...
                  me.recdb.TDTFolder, me.recdb.Mouse);
      exprec    = find(exprec,1);
      if ~isempty(exprec)
        expid = me.recdb.EXPID(exprec);  
        return;
      end
      
      % Exhausted all options
      expid = '';
    end    
    
    function rec = buildRecDbRow(me, expid, expdat)
            
      rec = struct();
      rec.EXPID    = expid;
      rec.Mouse    = expdat.info.mouse;
      rec.Bank     = expdat.info.bank;
      rec.TEVFile  = expdat.info.TEV;
      rec.ExpNotes = expdat.notes;
      
      % Recording date
      expdate = split(expdat.tdtfolder,'-');
      rec.ExperimentDate = datetime(expdate(end-1)+"-"+expdate(end),'InputFormat','yyMMdd-HHmmss');
      
      % relative path for tdtfolder
      [tankpath, tdtfolder] = fileparts(expdat.tdtfolder);
      if startsWith(tankpath, me.dbsettings.BackupTDTSource)
        tankpath = extractAfter(tankpath, me.dbsettings.BackupTDTSource);
      else
        tankpath = extractAfter(tankpath, me.dbsettings.TDTSource);
      end
      rec.TankPath  = tankpath;
      rec.TDTFolder = tdtfolder;
            
      % MATFile	
      [~, matfile] = fileparts(expdat.matfile);
      if endsWith(matfile, lettersPattern)
        matfile = extractBefore(matfile, strlength(matfile));
      end
      rec.MATFile = matfile;
      
      % Recording duration
      if ~isfield(expdat.info,'duration')
        % find the latest epoc time
        maxT = structfun(@(x) x.onset(end), expdat.epocs);
        if isempty(maxT)
          rec.RecordingDuration__hrs = 0;
        else
          rec.RecordingDuration__hrs = max(maxT)/3600;
        end        
      else
        rec.RecordingDuration__hrs = hours(duration(expdat.info.duration));      
      end            

      % Segment times
      rec.nSegments = 1;
      if isfield(expdat.info,'segtimes')
        rec.nSegments = size(expdat.info.segtimes,1);
        for ii = 2:size(expdat.info.segtimes,1)
          segstr = ['seg_',char((ii-1)+'a'),'_start__sec'];
          rec.(segstr) = expdat.info.segtimes(ii,1);
        end
      end
      
      % Experiment protocol
      [protocol, stim] = sunlab.tdt.getExpProtocol(expdat);
      if ~isempty(stim)
        rec.nEpochs     = stim.nbursts;
        rec.Epoch1__sec = stim.burststart;
        if isfield(expdat,'reviewtag') && strcmp(expdat.reviewtag,'.bad')
          rec.nEpochs = -rec.nEpochs;
        end
      end
      
      rec.ExpProtocol  = expdat.info.Experiment;
      rec.StimProtocol = protocol;
      if isfield(expdat,'expcfg_ini') 
        expdat.expcfg_ini.epocs = expdat.epocs;
        rec = me.updateExpCfg(rec, expdat.expcfg_ini);
      end
              
      % Convert to table format
      rec = struct2table(rec,'AsArray',true);
      rec = convertvars(rec, @iscellstr, 'string');
      
    end
    
    function rec = updateExpCfg(me, rec, expcfg)
            
      if isempty(expcfg), return; end
      
      if isfield(expcfg, 'ExpInfo')
        if isfield(expcfg.ExpInfo,'ExpProtocol')
          rec.ExpProtocol  = expcfg.ExpInfo.ExpProtocol;
        end
        rec.StimProtocol = expcfg.ExpInfo.StimProtocol;
      else
        if isfield(expcfg,'ExpProtocol')
          rec.ExpProtocol  = expcfg.ExpProtocol;
        end
        rec.StimProtocol = expcfg.StimProtocol;
      end
      if isempty(rec.ExpProtocol)
        rec.ExpProtocol  = '';  % make sure it's char
        rec.StimProtocol = '';  % make sure it's char
      end
      
      % Optostim parameters
      if isfield(expcfg, 'OptostimInfo')
        optoinfo = expcfg.OptostimInfo;
      elseif isfield(expcfg,'LightSource')
        optoinfo = expcfg;
      else
        optoinfo = [];  
      end
      if ~isempty(optoinfo)       
        optoinfo = renameStructField(optoinfo, 'MeasuredPower_as_displayed__mW', 'MeasuredPower__mW');

        rec.LightSource        = optoinfo.LightSource;
        rec.MeasuredPower__mW  = optoinfo.MeasuredPower__mW;
        if startsWith(optoinfo.LightSource,'Lx')
          rec.LightSource = [rec.LightSource,'-Drv',num2str(optoinfo.DriverPort)];
        end
        
        % Estimate delivered power
        if isfield(expcfg,'epocs')
          if isfield(expcfg.epocs,'Prb_')
            pulse__ms = 1000*mean(expcfg.epocs.Prb_.offset - expcfg.epocs.Prb_.onset);
          else
            pulse__ms = 1000*mean(expcfg.epocs.Pls_.offset - expcfg.epocs.Pls_.onset);
          end
          power__V  = optoinfo.MeasuredPower__percent/10;
          rec.DeliveredPower__mW = sunlab.powermap.powermap(optoinfo, pulse__ms, power__V);
        else
          rec.DeliveredPower__mW = nan;
        end
      end

      % Channel labels
      if isfield(expcfg, 'ChannelLabel') && isstruct(expcfg.ChannelLabel)
        rec = copyStruct(rec, expcfg.ChannelLabel);
      end
        
    end
    
    function [expid, newrec] = addExperiments(me, expdat, overwrite, backup)
      expid = '';
      if ~me.is_valid || me.readonly || isempty(expdat); return; end
      
      if ~exist('overwrite','var')
        overwrite = false;
      end

      if ~exist('backup','var')
        backup = true;
      end
      
      if ~iscell(expdat)
        expdat = {expdat}; 
      end
            
      % Create new records
      newrec = cell(size(expdat));
      expid  = cell(size(expdat));
      for xx = 1:numel(expdat)      
        if ischar(expdat{xx}) || isstring(expdat{xx})
          expdat_ = me.loadExperiment(expdat{xx},'info','epocs');
        else
          expdat_ = expdat{xx};
        end
        [expid{xx}, standard_id] = me.findExpID(expdat_);
        if ~isempty(expid{xx}) && ~overwrite
          break; 
        end
        newrec{xx} = me.buildRecDbRow(standard_id, expdat_);
        expid{xx}  = standard_id;
      end
      mask   = ~cellfun(@isempty, newrec);
      expid  = string(expid);
      if isempty(newrec) || isempty(newrec{1}), return; end
      
      % Merge newrec: We have variable segment information for each experiment
      allprops = cellfun(@(x) x.Properties.VariableNames, newrec, 'UniformOutput', false);
      allprops = unique(cat(2, allprops{:}));
      for ii = 1:numel(newrec)
        recprops = newrec{ii}.Properties.VariableNames;
        xprops   = setdiff(allprops, recprops);
        z0 = zeros(height(newrec{ii}), numel(xprops));
        newrec{ii} = [newrec{ii}, array2table(z0, 'VariableNames', xprops)];
        newrec{ii} = newrec{ii}(:,allprops);
      end
      
      newrec = cat(1,newrec{mask});  
      if isempty(newrec), return; end
      [~,uidx] = unique(newrec.EXPID);
      newrec = newrec(uidx,:);
      expid  = unique(expid(mask));

      % Prep RecDb
      me.loadDb('Recordings');
      
      % Remove overwrite items
      overwrite_rec = ismember(me.recdb.EXPID, newrec.EXPID);
      me.recdb(overwrite_rec,:) = [];

      % add new
      me.expandRecSegments(max(newrec.nSegments));
      vars = intersect(me.recdb.Properties.VariableNames, newrec.Properties.VariableNames);
      warning off
      me.recdb(end+(1:height(newrec)),vars) = newrec(:,vars);
      me.recdb.Properties.RowNames = me.recdb.EXPID;
      warning on
      
      % Save DB
      me.saveRecDb(sprintf('Add Recording: %s', strjoin(expid)), backup);  
    end 
    
    function expid = deleteExperiments(me, expid)
      if ~me.is_valid || me.readonly || isempty(expid); return; end
      [mask,recidx] = ismember(expid, me.recdb.EXPID);
      me.recdb(recidx,:) = [];
      expid = expid(mask);
      me.saveRecDb(sprintf('Deleted Recorded: %s', strjoin(expid)));
    end
    
    function overwriteRecDb(me, recdb)
      if ~me.is_valid || me.readonly || isempty(recdb); return; end
      me.recdb = recdb;
      me.saveRecDb('Overwrite');
    end
    
    function szrows = buildSzDbRows(me, sztimes, expid, expdat)
      
      rec = me.recdb(expid,:);      
      maxtime = max(max(sztimes), 3600*rec.RecordingDuration__hrs);
      tdigits = 4;
      if round(maxtime) > 9999
        tdigits = 6;
      end
            
      szid  = strings(size(sztimes));
      epoch = zeros(size(sztimes));      
      for ii = 1:numel(sztimes)        
        szid(ii) = me.buildSeizureID(expid, sztimes(ii), tdigits);
        if isfield(expdat.epocs,'Brst')
          epoch(ii) = sum(sztimes(ii) >= expdat.epocs.Brst.onset-10);
        end
      end   
      
      % Build table
      szrows = me.szdb([],:);
      warning off
      szrows.SeizureID(end+(1:numel(szid))) = szid;            
      szrows.EXPID(:)               = expid;
      szrows.OnsetChan              = zeros(numel(szid),1);
      szrows.DivergentPoint__sec    = sztimes(:);
      szrows.ParoxysmalStart__sec   = sztimes(:) + 1;
      szrows.BehaviorStart__sec     = sztimes(:) + 2;
      szrows.EndTime__sec           = sztimes(:) + 60;
      szrows.RacineScore            = -ones(size(sztimes));
      szrows.SzNotes                = repmat("-",numel(sztimes),1);
      szrows.SzOnsetType            = repmat("Unclassified",numel(sztimes),1);
      szrows.SzEndType              = repmat("-",numel(sztimes),1);
      szrows.SzOnsetDateTime        = rec.ExperimentDate + seconds(sztimes(:));
      szrows.ModifiedDate           = repmat(datetime,numel(sztimes),1);
      szrows.Scorer                 = repmat("",numel(sztimes),1);
      szrows.Scored                 = false(numel(sztimes),1);
      szrows.SnipFile               = false(numel(sztimes),1);
      szrows.SnipType(:)            = "seizure";
      warning on;
      
      % Epoch	EpochStart__sec
      if isfield(expdat.epocs,'Brst')
        szrows.Epoch = epoch(:);
        szrows.EpochStart__sec = expdat.epocs.Brst.onset(szrows.Epoch);
        szrows.StimEnd__sec    = expdat.epocs.Brst.offset(szrows.Epoch);
      end
      
      % MATSeg	
      if isfield(expdat.info,'segment')
        szrows.MATSeg = repmat(string(expdat.info.segment),numel(sztimes),1);
      else
        szrows.MATSeg = repmat("",numel(sztimes),1);
      end
      
    end
    
        
    function isok = overwriteRecEvents(me, expid, recevts, backup)
      isok = true;
      if ~me.is_valid || me.readonly; return; end

      me.loadDb('RecEvents'); 
      
      % Delete all existing recevents
      evtdb = me.recevtdb;      
      evtdb(evtdb.EXPID == expid,:) = [];
      
      % Add new events    
      if ~isempty(recevts)
        newevt = evtdb([],:);
        vv = intersect(newevt.Properties.VariableNames, recevts.Properties.VariableNames);
        warning off
        newevt(1:height(recevts),vv) = recevts(:,vv);
        warning on
        newevt.EXPID(:) = expid;
        evtdb = [evtdb; newevt];
      end
      
      % Update database
      me.recevtdb = evtdb;

      % Write to file
      isok = me.saveRecEvents(sprintf('Overwrite RecEvents: %s', expid), backup);
      
    end
    
    function [isok, output] = addSeizures(me, sztimes, expdat, recevts)

      output = [];
      isok  = false;
      if ~me.is_valid || me.readonly || isempty(expdat), return; end
      
      % Create new exp or overwrite (refresh) exp data if already exist
      output.expid = me.addExperiments(expdat, true, false);
      if isempty(output.expid) || ismissing(output.expid), return; end          
      
      % Add Recording event markers
      if exist('recevts','var') 
        
        % Add epoch response
        if isfield(expdat.epocs,'Brst') && ~isempty(recevts)
          epmask  = recevts.Epoch > 0;      
          epresp  = strings(numel(expdat.epocs.Brst.onset),1);
          epresp(recevts.Epoch(epmask)) = recevts.EvLabel(epmask);
          output.isok_addEpochResponse = me.addEpochResponse(output.expid, epresp, false);
        end      
       
        % Add recording events
        output.isok_overwriteRecEvents = me.overwriteRecEvents(output.expid, recevts, false);

      end

      % These seizures are already in the database
      if isempty(sztimes)
        isok = true;
        return; 
      end
      
      me.loadDb('Seizures');      
      
      % Format input into a table
      if isnumeric(sztimes)
        sztable = table();
        sztable.DivergentPoint__sec = sztimes(:,1);
      else
        sztable = sztimes;
      end      
      
      % Identify existing seizures
      if ismember('SeizureID',sztable.Properties.VariableNames)
        sztable.oldsz = ismember(sztable.SeizureID, me.szdb.SeizureID);
        sztable.SeizureID(~sztable.oldsz) = "";
      else
        expsz = me.szdb(me.szdb.EXPID == output.expid,:); 
        [oldsz, szidx] = ismember(sztimes(:,1), expsz.DivergentPoint__sec); 
        sztable.oldsz  = oldsz;
        sztable.SeizureID(:) = "";
        sztable.SeizureID(oldsz) = expsz.SeizureID(szidx(oldsz));
      end      
      output.szid_existing = sztable.SeizureID(sztable.oldsz);
      
      % Update old records
      if any(sztable.oldsz)
        UPDATE_FIELDS = {'Epoch','EpochStart__sec','StimEnd__sec','MATSeg'};
        oldsz = me.buildSzDbRows(sztable.DivergentPoint__sec(sztable.oldsz), output.expid, expdat);
        updateF = intersect(oldsz.Properties.VariableNames, UPDATE_FIELDS);
        if ~isempty(updateF)
          me.szdb(output.szid_existing,updateF) = oldsz(:,updateF);
        end
      end
      
      % Create new records
      if any(~sztable.oldsz)
        newsz = me.buildSzDbRows(sztable.DivergentPoint__sec(~sztable.oldsz), output.expid, expdat);
        sztable.SeizureID(~sztable.oldsz) = newsz.SeizureID;

        % Identify duplicate seizure names (SZID changed from input table)
        dupmask = ismember(newsz.SeizureID, me.szdb.SeizureID);
        dupsz   = newsz(dupmask,:);
        newsz   = newsz(~dupmask,:);        
        output.szid_new = newsz.SeizureID;
        output.szid_dup = dupsz.SeizureID;

        % Overwrite duplicates with new data
        if ~isempty(dupsz)
          vars = intersect(me.szdb.Properties.VariableNames, dupsz.Properties.VariableNames);
          me.szdb(dupsz.SeizureID,vars) = dupsz(:,vars);
          me.szdb.Properties.RowNames = me.szdb.SeizureID;
        end

        % Add seizures seizure able
        if ~isempty(newsz)
          % me.loadDb('Seizures');
          vars = intersect(me.szdb.Properties.VariableNames, newsz.Properties.VariableNames);
          warning off
          me.szdb(end+(1:height(newsz)),vars) = newsz(:,vars);
          me.szdb.Properties.RowNames = me.szdb.SeizureID;
          warning on
        end
      end

      % FIXME-SCOREBOARD
      % Process Racine Score input
      if ismember('RacineScore',sztable.Properties.VariableNames)
        sztable.UserID = sztable.Scorer;
        sztable.ModifiedDate(:) = datetime();
        
        % Update seizures with changed Racine scores
        changedRS = sztable.RacineScore ~= me.szdb.RacineScore(sztable.SeizureID); 
        hasScorer = sztable.Scorer ~= "";
        if any(changedRS & hasScorer) % scoreboard update
%           output.isok_addScores = me.addScores(sztable(changedRS & hasScorer,:), false); 
          sb = sztable(changedRS & hasScorer,:);
          sb.ScoreType(:)       = "value";
          sb.ScoreName(:)       = "RacineScore";
          sb.ScoreValue         = sb.RacineScore;
          sb.ScoreText(:)       = "";
          sb.ScoreTime__sec(:)  = 0;
          sb.DBTABLE(:)         = 1;
          output.isok_addScores = me.updateScoreBoard(sb, false, false);        
        end
%         me.szdb(sztable.SeizureID(changedRS),{'RacineScore','ModifiedDate','Scorer'}) = ...
%           sztable(changedRS,{'RacineScore','ModifiedDate','Scorer'});        
      end            

      % Process Snip type
      if ismember('SnipType',sztable.Properties.VariableNames)
        me.szdb.SnipType(sztable.SeizureID) = sztable.SnipType; 
      else
        me.szdb.SnipType(sztable.SeizureID) = "seizure";
        sztable.SnipType(:) = "seizure";
      end            
      
      % Snippets
      if ismember('SnipFile',sztable.Properties.VariableNames)
        me.szdb.SnipFile(sztable.SeizureID) = sztable.SnipFile;
      end
      
      % Save seizure table
      output.szid_all = sztable.SeizureID;
      isok = me.saveSzDb(sprintf('Add/Update Seziures: %s', strjoin(output.szid_all)));
      output.isok_saveSzDb = isok;
            
%       overwrite_existing = exist('extract_mode','var') && extract_mode == "re-extract";
%       extract_mask       = me.szdb.SnipType(sztable.SeizureID);
%       output.szextract   = sunlab.seizurego.tdtmat( ...
%           recdat.tdtfolder, recdat, ...
%           sztable(extract_mask,:), me.dbsettings.SzDbFolder, ...
%           overwrite_existing);      
      
    end
    
    function szlist = getExpSeizureList(me, expid, trange)
      % Load latest list
      me.loadDb('Seizures');
      
      szlist = me.grandsztable(me.grandsztable.EXPID == expid,:);      
      if exist('trange','var')
        szmask = szlist.DivergentPoint__sec >= trange(1) & ...
                 szlist.DivergentPoint__sec <= trange(2);
        szlist = szlist(szmask,:);
      end
    end
    
    
    function [szdat, szfile, updates] = loadSeizure(me, szid, refreshdb, scorer)
      % Load seizure file specified by szid
      % Update db with info in seizure file
      % Warn if _DBTABLE scoreboard is different to _DBFILE scoreboard
      
      szdat  = [];
      szfile = [];
      updates = false;
      if ~me.is_valid, return; end

      if ~exist('scorer','var'), scorer = "_DBTABLE"; end
        % "_CLEAR"   = clear all
        % "_DBTABLE" = use szdb tables
        % "_FILE"    = use szfile values
        % "..."      = use ScoreBoard scorer
                       
      % Look for seizure file
      szfile  = fullfile(me.dbsettings.SzDbFolder, [char(szid),'.mat']);
      szfinfo = dir(szfile);
      if isempty(szfinfo), return; end

      % Load seizure file
      szdat = load(szfile);
      szdat.cfg.filemoddatenum = szfinfo(1).datenum;
      if ~isfield(szdat,'SeizureID') || ~strcmp(szdat.SeizureID, szid)  % check
        % Hack to fix OP7xx problems
        if strcmp(strrep(szdat.SeizureID,'OP7','OP27'),szid)
          szdat.SeizureID = szid;
          szdat.Mouse     = me.grandsztable.Mouse(szid);
        else
          szdat = [];
          return;
        end
      end
      
      % Legacy Corrections
      if ~isfield(szdat, 'OnsetChan')
        szdat.OnsetChan = 0;
      end
      if isfield(szdat,'Notes')
        szdat.SzNotes = szdat.Notes;
        szdat = rmfield(szdat,'Notes');
      elseif ~isfield(szdat,'SzNotes')
        szdat.SzNotes = "";
      end
      if isfield(szdat,'StimMode')
        if ~isfield(szdat,'ExpProtocol')
          szdat.ExpProtocol  = szdat.StimMode;
        end
        if ~isfield(szdat,'StimProtocol')
          szdat.StimProtocol = szdat.StimMode;
        end
      else
        if ~isfield(szdat,'ExpProtocol')
          szdat.ExpProtocol = "";
        end
        if ~isfield(szdat,'StimProtocol')
          szdat.StimProtocol = "";
        end
      end
        
      if ~isfield('SzOnsetType',szdat) || (isempty(szdat.SzOnsetType) && szdat.SzOnsetType == "")
        szdat.SzOnsetType = "Unclassified";
      else
        szdat.SzOnsetType = string(szdat.SzOnsetType);
      end

      % From this point onwards, we work with tables
      if ~istable(szdat)
        szdat = struct2table(szdat, 'AsArray', true); 
        szdat = convertvars(szdat, vartype('cellstr'), 'string');
      end
      
      % Update DB with info in seizure file
      if ~exist('refreshdb','var')
        refreshdb = ~me.readonly;
      end
      [szdat, updates] = me.updateSzDat(szdat, refreshdb, scorer);
      
    end

    function [szdat, reload] = reloadSeizure(me, szdat)
      reload = false;
      szfile = fullfile(me.dbsettings.SzDbFolder, [char(szdat.SeizureID),'.mat']);
      szinfo = dir(szfile);
      if ~isempty(szinfo)
        if szinfo(1).datenum ~= szdat.cfg.filemoddatenum
          szdat  = me.loadSeizure(szdat.SeizureID);  % reload latest file content
          reload = true;
        end
      end      
    end
        
    function isok = deleteSeizure(me, szid)
      isok = false;
      if ~me.is_valid || me.readonly, return; end

      % Load latest database
      me.loadDb('Seizures');
      me.loadDb('ScoreBoard');
      
      % Remove DB entries
      szid = string(szid);
      me.szdb        (me.szdb.SeizureID         == szid,:) = [];
      me.scoreboard  (me.scoreboard.SeizureID   == szid,:) = [];
%       me.grandsztable(me.grandsztable.SeizureID == szid,:) = [];
      me.saveSzDb(sprintf('Delete Seizure: %s',szid));   
      
      % Remove files
      szfiles = fullfile(me.dbsettings.SzDbFolder, [char(szid),'*']);
      delete(szfiles);        
      isok = true;
    end
    
    function blkpath = getRecBlockPath(me, expid)
      if ~istable(expid)
        [recmask,idx] = ismember(expid, me.recdb.EXPID);
        rec_ = me.recdb(idx(recmask),:);
      else
        recmask = true(height(expid),1);
        rec_ = expid;
      end
      blkpath = strings(numel(recmask),1);
      blkpath(recmask) = me.getTDTSourceBlock(rec_.TankPath, rec_.TDTFolder);
      % blkpath(recmask) = fullfile(me.dbsettings.TDTSource, rec_.TankPath, rec_.TDTFolder);
    end

    function blkpath = getTDTSourceBlock(me, varargin)
      srcroot = sunlab.utils.normalizePath(me.dbsettings.TDTSource);
      args = cellfun(@(x) sunlab.utils.normalizePath(x, true), varargin, 'UniformOutput', false);
      blkpath = fullfile(srcroot, args{:});

      % check backup data store
      bksrc = sunlab.utils.normalizePath(me.dbsettings.BackupTDTSource);
      if exist(bksrc,'dir')
        path_not_exist = arrayfun(@(x)~exist(x,'dir'), blkpath);
        bkpath   = fullfile(bksrc, args{:});
        bkpath_  = bkpath(path_not_exist);
        bk_exist = false(size(path_not_exist));
        bk_exist(path_not_exist) = arrayfun(@(x) exist(x,'dir'), bkpath_);      
        blkpath(bk_exist) = bkpath(bk_exist);
      end

    end

    function savepath = getRecSaveDataPath(me, expid)
      if ~istable(expid)
        [recmask,idx] = ismember(expid, me.recdb.EXPID);
        rec_ = me.recdb(idx(recmask),:);
      else
        recmask = true(height(expid),1);
        rec_ = expid;
      end
      eeggo    = "matlab_eeggo_" + rec_.MATFile;
      savepath = strings(numel(recmask),1);
      savepath(recmask) = me.getTDTSourceBlock(rec_.TankPath, rec_.TDTFolder, eeggo);
      if ~exist(savepath,'dir')
        mkdir(savepath);
      end
    end    
    
    function blkpath = getSeizureBlockPath(me, szid)
      if ~istable(szid)
        [szmask,idx] = ismember(szid, me.grandsztable.SeizureID);
        sz_ = me.grandsztable(idx(szmask),:);
      elseif ~ismember({'TankPath'}, szid.Properties.VariableNames)
        [szmask,idx] = ismember(szid.SeizureID, me.grandsztable.SeizureID);
        sz_ = me.grandsztable(idx(szmask),:);
      else
        szmask = true(height(szid),1);
        sz_ = szid;
      end
      blkpath = strings(numel(szmask),1);
      blkpath(szmask) = me.getTDTSourceBlock(sz_.TankPath, sz_.TDTFolder);
    end

    function [matroot, matfiles] = getRecMATSource(me, expid)
      if ~istable(expid)
        [recmask,idx] = ismember(expid, me.recdb.EXPID);
        rec_ = me.recdb(idx(recmask),:);
      else
        recmask = true(height(expid),1);
        rec_ = expid;
      end
      matroot = strings(numel(recmask),1);
      nomat   = rec_.MATFile == "";
      matroot_ = me.getTDTSourceBlock(rec_.TankPath, rec_.TDTFolder);
      matroot_ = fullfile(matroot_, rec_.MATFile);
      matroot_(nomat) = "";
      matroot(recmask) = matroot_;
      
      % actual segmented mat files
      matfiles = cell(height(rec_),1);
      for ii = 1:height(rec_)
        if matroot(ii) ~= ""
          if rec_.nSegments > 1 
            matfiles{ii} = matroot(ii) + arrayfun(@(x) string(char('a'+(x-1))), 1:rec_.nSegments);
          else
            matfiles{ii} = matroot(ii);
          end
          matfiles{ii} = matfiles{ii} + ".mat";
        else
          matfiles{ii} = matroot(ii);
        end
      end
      if numel(matfiles) == 1
        matfiles = matfiles{1};
      end
    end
    
    function blkpath = getSeizureMATSource(me, szid)
      if ~istable(szid)
        [szmask,idx] = ismember(szid, me.grandsztable.SeizureID);
        sz_ = me.grandsztable(idx(szmask),:);
      elseif ~ismember({'TankPath'}, szid.Properties.VariableNames)
        [szmask,idx] = ismember(szid.SeizureID, me.grandsztable.SeizureID);
        sz_ = me.grandsztable(idx(szmask),:);
      else
        szmask = true(height(szid),1);
        sz_ = szid;
      end
      blkpath  = strings(numel(szmask),1);
      blkpath_ = me.getRecMATSourceSeg(sz_, sz_.DivergentPoint__sec);
      blkpath(szmask) = blkpath_;
    end
    
    function blkpath = getRecMATSourceSeg(me, expid, time)
      if ~istable(expid)
        [expmask,idx] = ismember(expid, me.grandrectable.EXPID);
        exp_ = me.grandrectable(idx(expmask),:);
      else
        expmask = true(height(expid),1);
        exp_ = expid;
      end      
      segnames = exp_.Properties.VariableNames;
      segnames = segnames(startsWith(segnames,"seg_"));
      segnames = segnames(endsWith(segnames,"_start__sec"));
      segnames = sort(segnames);
      segtimes = exp_{:,segnames};      
      segid    = repmat("",size(segtimes,1),1);
      for xx = 1:size(segtimes,1)
        segcount  = sum(segtimes(xx,:) ~= 0 & segtimes(xx,:) < time(xx));
        if segtimes(xx,1) > 0
          segid(xx) = string(char('a' + segcount));
        end
      end
      nomat    = exp_.MATFile == "";
      blkpath  = strings(numel(expmask),1);     
      blkpath_ = me.getTDTSourceBlock(exp_.TankPath, exp_.TDTFolder);
      blkpath_ = fullfile(blkpath_, exp_.MATFile + segid(:));
      blkpath_(nomat)  = "";
      blkpath(expmask) = blkpath_;
    end

    function vidfiles = getSeizureVidFiles(me, szid)
%       vidfiles = dir(fullfile(me.dbsettings.SzDbFolder,[char(szid),'*.mp4']));
%       vidfiles = arrayfun(@(x) fullfile(x.folder,x.name), vidfiles, 'UniformOutput', false);
      
      % Use original videos:
      sz_ = me.grandsztable(me.grandsztable.SeizureID == szid,:);
      if isempty(sz_), vidfiles = []; return; end
      
      blkdir   = me.getTDTSourceBlock(sz_.TankPath, sz_.TDTFolder);
      avifiles = dir(fullfile(blkdir,'*.avi'));
      vidfiles = arrayfun(@(x) fullfile(x.folder,x.name), avifiles, 'UniformOutput', false);
      
      % check for subtitle files
      tdt_mat = [];
      for ii = 1:numel(avifiles)
        [~,subfile] = fileparts(avifiles(ii).name);
        subfile = fullfile(blkdir,[subfile,'.sub']);
        if ~exist(subfile,'file')
          if isempty(tdt_mat)
            matfile = dir(fullfile(blkdir,'*.mat'));
            if ~isempty(matfile)
              tdt_mat = load(fullfile(matfile(1).folder,matfile(1).name),'epocs');              
            end
          end
          camstr = avifiles(ii).name(end-7:end-4);
          sunlab.tdt.tdtmat2sub(tdt_mat, camstr, subfile);          
        end
      end
      
    end
    
    function mousedb = getMouse(me, mouse)
      if ismember(mouse, me.mousedb.Mouse)
        mousedb = me.grandmousetable(mouse,:);   
      else
        mousedb = me.grandmousetable([],:);   
      end
    end

    function szid = updateSzDb(me, szinfo, backup_on_save)
      % Replaces szdb values with that in szinfo

      if ~me.is_valid || me.readonly || isempty(szinfo), return; end
      if ~istable(szinfo)
        szinfo = struct2table(szinfo, 'AsArray', true); 
        szinfo = convertvars(szinfo, vartype('cellstr'), 'string');
      end
         
      if ~exist('backup_on_save','var')
        backup_on_save = true;
      end
      
      % Check against a fresh copy
      me.loadDb('Seizures');   
      dbFF = me.szdb.Properties.VariableNames;  
      szFF = szinfo.Properties.VariableNames;
      if ~ismember('SeizureID',szFF), return; end

      % Extract existing entries
      szidx = ismember(me.szdb.SeizureID, szinfo.SeizureID);      
      selsz = me.szdb(szidx,:);
                
      % Create new entries
      newszid = setdiff(szinfo.SeizureID, me.szdb.SeizureID);      
      selsz.SeizureID(end+(1:numel(newszid))) = newszid;
      
      % Put both tables in the same row-order
      selsz  = sortrows(selsz, 'SeizureID');
      szinfo = sortrows(szinfo,'SeizureID');
      
      % FIXME-SCOREBOARD
      % - disregard scoreboard updates?
%       % Scoreboard update
%       SCORE_FIELDS = {'OnsetPatternStart__sec','ParoxysmalStart__sec','BehavioralStart__sec','EndTime__sec'};
%       scFF   = intersect(szinfo.Properties.VariableNames,SCORE_FIELDS);
%       scored = selsz.Scored;     
%       if ~isempty(scFF)
%         scored = scored | any(selsz{:,scFF} ~= szinfo{:,scFF}, 2);
%         selsz.Scored = scored;
%       end
      
      % Update DB info
      commonFF = intersect(dbFF,szFF);
      selsz(:,commonFF) = szinfo(:,commonFF);
      
      % Remove old entries and append to DB
      me.szdb(szidx,:) = [];
      me.szdb = [me.szdb; selsz];
      
      % Save DB
      isok = me.saveSzDb(sprintf('Seizures: %s',mat2str(szinfo.SeizureID(:)')), backup_on_save);        
      if isok
        szid = selsz.SeizureID;
      else
        szid = [];
      end
    end
    
    function [szdat, updated] = updateSzDat(me, szdat, refreshdb, scorer)
      % Sync up SzDat with DB values
      %   - DB values overwrite szdat file values
      %   - Except if szdat file has new Tag indicating new scores

      if ~exist('refreshdb','var')
        refreshdb = true;
      end
      
      updated = false;
      
      if ~me.is_valid || isempty(szdat), return; end
      
      if ~exist('scorer','var'), scorer = ""; end
      if scorer == "_FILE", return; end

      % Check against a fresh DB copy
      %   - Copy extra DB fields to seziure file
      %   - Update DB fields found in seizure file (except for scoreboard fields)
      if refreshdb
        me.loadDb('Seizures');
      end
      dbFF = me.szdb.Properties.VariableNames;
      szFF = szdat.Properties.VariableNames;
      if ~ismember('SeizureID',szFF),                   return; end
      if ~ismember(szdat.SeizureID, me.szdb.SeizureID), return; end
      
      % Overwrite with BLANK values
      if scorer == "_CLEAR"
        inDB = intersect(szFF,dbFF);
        for ff = 1:numel(inDB)
          val = szdat.(inDB{ff});
          if isnumeric(val)
            szdat.(inDB{ff}) = nan;
          elseif isdatetime(val)
            % szdat.(inDB{ff}) = NaT;
          elseif isstring(val)
            % szdat(:,inDB{ff}) = "";
          else
            szdat.(inDB{ff}) = [];
          end
        end
        szdat.szviewerapp = struct();
        szdat.szviewerapp.ScoreBoard2 = me.scoreboard([],:);
        updated = true;
      
      else

        %% Overwrite with DBTABLE values

        % Add to seizure file extra DB fields
        inDB_notSZ = setdiff(dbFF,szFF);
        selsz = me.szdb(szdat.SeizureID,:);
        szdat = [szdat, selsz(:,inDB_notSZ)];
        
        % Update seizure file with DB values
        szdat_ = table2cell(szdat(:,dbFF));
        selsz_ = table2cell(selsz(:,dbFF));
        sync_check    = cellfun(@(x,y) x==y || (isblank(x) && isblank(y)), szdat_, selsz_);
        updated       = ~all(sync_check(:));
        szdat(:,dbFF) = me.szdb(szdat.SeizureID,dbFF);
  
        % FIXME-SCOREBOARD
        szdat.szviewerapp.ScoreBoard2 = me.scoreboard(me.scoreboard.SeizureID == szdat.SeizureID,:);

        %% Overwrite with Specifc scorer values
        if scorer ~= "_DBTABLE"
          scores = szdat.szviewerapp.ScoreBoard2(szdat.szviewerapp.ScoreBoard2.UserID == scorer, :);
          for ii = 1:height(scores)
            switch scores.ScoreType(ii)
              case "timing"
                szdat.(scores.ScoreName(ii)) = scores.ScoreTime__sec(ii);
              case "value"                  
                szdat.(scores.ScoreName(ii)) = scores.ScoreValue(ii);
              case "text"
                szdat.(scores.ScoreName(ii)) = scores.ScoreText(ii);
            end
            szdat.Scorer = scorer;
          end
        end

      end

      

      function yes = isblank(val)
        yes = ~isnumeric(val) && ~islogical(val) && (isempty(val) || ismissing(val) || val == "");
      end
      
    end
    
    function isok = updateScoreBoard(me, scoreboard, overwrite, backup_on_save)

      % OPTIMIZE LOAD and SAVE time
      
      % FIXME-SCOREBOARD
      % - update DBTABLE
      % - Cannot delete items
      
      isok = false;
      if ~me.is_valid || me.readonly, return; end      

      if ~exist('overwrite','var')
        overwrite = false;
      end
      
      if ~exist('backup_on_save','var')
        backup_on_save = true;
      end
      
      % Reload latest scoreboard
      if backup_on_save
        me.loadDb({'ScoreBoard','Seizures'});   % check against a fresh copy
      else
        me.loadDb('ScoreBoard');   % check against a fresh copy
      end
      
      % Check that input scoreboard has all the required fields
      check_fields = setdiff(me.scoreboard.Properties.VariableNames,scoreboard.Properties.VariableNames);
      if ~isempty(check_fields), return; end
      scoreboard = scoreboard(:,me.scoreboard.Properties.VariableNames);
      scoreboard(ismember(scoreboard.UserID, ["_DBTABLE","_SZFILE"]),:) = [];
      
      % Check ScoreType/ScoreName consistency
      sbfields1  = unique(scoreboard(:,{'ScoreName','ScoreType'}));
      sbfields2  = unique(me.scoreboard(:,{'ScoreName','ScoreType'}));
      sbfields12 = innerjoin(sbfields1,sbfields2,'Keys','ScoreName');
      type_mismatch  = sbfields12{:,2} ~= sbfields12{:,3};
      if any(type_mismatch)
        fprintf('ScoreName type mismatch (new vs db):\n');
        for ii = 1:numel(type_mismatch)
          if type_mismatch(ii)
            fprintf('   %s : %s <> %s\n', sbfields12{ii,1}, sbfields12{ii,2}, sbfields12{ii,3});
          end
        end
        return
      end      
      
      % Replace all database scoreboard lines with the same scoreid
      scoreid = scoreboard.SeizureID + "::" + scoreboard.UserID + "::" + scoreboard.ScoreName;
      scoreboard.Properties.RowNames = scoreid;
      if overwrite
        existid = startsWith(me.scoreboard.Properties.RowNames, scoreboard.SeizureID + "::" + scoreboard.UserID);
      else
        existid = ismember(me.scoreboard.Properties.RowNames, scoreid);            
      end
      
      % Remove empty entries in scoreboard before inserting in DB
      mask_text = scoreboard.ScoreType == "text"   & ismember(scoreboard.ScoreText,["","-","string","<empty>"]);
      mask_time = scoreboard.ScoreType == "timing" & scoreboard.ScoreTime__sec < 0;
      mask_vals = scoreboard.ScoreType == "value"  & ~isfinite(scoreboard.ScoreValue);
      scoreboard(mask_text | mask_time | mask_vals,:) = [];
      me.scoreboard = [me.scoreboard(~existid,:); scoreboard];      

      % Automatically add new ScoreName fields to Seizure table
      % Set all other rows to some default value
      sbfields  = unique(scoreboard(scoreboard.DBTABLE==1,{'ScoreName','ScoreType'}));
      sbfields.Properties.RowNames = sbfields.ScoreName;
      newfields = setdiff(sbfields.ScoreName, me.szdb.Properties.VariableNames);
      if ~isempty(newfields)
        for ii = 1:numel(newfields)
          switch sbfields.ScoreType(newfields{ii})
            case "text"
              me.szdb.(newfields{ii})(:) = "-";
            case ["value","timing"]
              me.szdb.(newfields{ii})(:) = -999999;
          end
        end
      end
      
      % Update Values
      % - if repeated ScoreName, use the most recent one
      % - remove other repeated values
      szid = unique(scoreboard.SeizureID(scoreboard.DBTABLE==1));
      for zz = 1:numel(szid)
        
        % Extract DBTABLE rows
        szmask = me.scoreboard.SeizureID == szid(zz);
        sb_ = me.scoreboard(szmask,:);
        sb_ = sb_(sb_.DBTABLE==1,:);
        sb_ = sortrows(sb_,'ModifiedDate',{'descend'});
        [~,uidx] = unique(sb_.ScoreName,'stable');
        sb_ = sb_(uidx,:);

        % Update Seizure table
        warning off
        mask_text = sb_.ScoreType == "text";
        if any(mask_text)
          me.szdb{szid(zz),sb_.ScoreName(mask_text)} = sb_.ScoreText(mask_text)';
        end
        mask_time = sb_.ScoreType == "timing";
        if any(mask_time)
          me.szdb{szid(zz),sb_.ScoreName(mask_time)} = sb_.ScoreTime__sec(mask_time)';
        end
        mask_val  = sb_.ScoreType == "value";
        if any(mask_val)
          me.szdb{szid(zz),sb_.ScoreName(mask_val)} = sb_.ScoreValue(mask_val)';
        end
        warning on

        % FIXME: Zero any non-scored fields?

        me.szdb.ModifiedDate(szid(zz)) = datetime();        
        me.szdb.Scorer(szid(zz))       = sb_.UserID(1);
        
        % A scored seizure has:
        % - Onset (divergent), Paroxysmal, Behavior, End
        REQ_FIELDS = ["DivergentPoint__sec","ParoxysmalStart__sec","BehaviorStart__sec","EndTime__sec"];
        me.szdb.Scored(szid(zz)) = all(ismember(REQ_FIELDS,sb_.ScoreName));
        
        % Update DBTABLE field
        me.scoreboard.DBTABLE(szmask) = false;
        me.scoreboard.DBTABLE(sb_.Properties.RowNames) = true;
        
      end
      
      % Save to disk
      histnote = sprintf('Scoreboard Update: %s', mat2str(scoreid));
      isok = me.saveScoreBoard(histnote, false);
      if isok
        isok = me.saveSzDb(histnote, backup_on_save);
      end
      
    end
    
% %     function sb = getScoreBoard(me, szid)
% %       % FIXME-SCOREBOARD
% %       if ~me.is_valid, return; end
% %       sb = me.scoreboard(me.scoreboard.SeizureID == szid,:);
% %       
% %       % _DBTABLE entry
% %       szidx = find(me.szdb.SeizureID == szid);
% %       sb(sb.Tag == "_DBTABLE",:) = [];
% %       sb(sb.Tag == "",:)         = [];  % ignore badly formatted rows
% % 
% %       warning off
% %       FF = intersect(sb.Properties.VariableNames, me.szdb.Properties.VariableNames);
% %       sb.Tag(end+1) = "_DBTABLE";
% %       sb(end,FF)  = me.szdb(szidx,FF);
% %       warning on
% % 
% %       sb = sortrows(sb,'Tag');
% %       sb.Properties.RowNames = sb.Tag;
% %     end

    function szmat = getSeizureFile(me, szid)
      szdir  = me.dbsettings.SzDbFolder;
      szmat = fullfile(szdir,char(szid));
    end
    
    function szlockinfo = getSeizureLockFile(me, szid)
      szdir  = me.dbsettings.SzDbFolder;
      szlock = fullfile(szdir,[char(szid),'.lock']);
      if exist(szlock,'file')
        szlockinfo      = dir(szlock);
        szlockinfo.szid = szid;
        szlockinfo.key  = readlines(szlock);
        szlockinfo.key  = str2double(szlockinfo.key{1});
      else
        szlockinfo = [];
      end        
    end
    
    function szlockinfo = lockSeizureFile(me, szid, randkey, override)      
      szlockinfo = [];
      szdir  = me.dbsettings.SzDbFolder;
      szfile = fullfile(szdir,[char(szid),'.mat']);
      szlock = fullfile(szdir,[char(szid),'.lock']);

      if me.readonly, return; end
      if ~exist(szfile,'file'), return; end
      if exist('override','var') && ~override && ~isempty(me.getSeizureLockFile(szid)), return; end
      
      fid = fopen(szlock,'w+');
      fprintf(fid,'%d\n',randkey);
      fclose(fid);

      szlockinfo = dir(szlock);
      szlockinfo.szid = szid;
      szlockinfo.key  = randkey;      
    end    

    function isok = unlockSeizureFile(me, szid, key)
      
      isok   = false;
      szdir  = me.dbsettings.SzDbFolder;
      szlock = fullfile(szdir,[char(szid),'.lock']);
      
      if ~exist(szlock,'file'), return; end
      if exist('key','var') && key ~= 0 
        existing_lock = me.getSeizureLockFile(szid);
        if existing_lock.key ~= key, return; end        
      end
      
      delete(szlock);      
    end
    
    
    function [szdat, isok] = addSzDatScore(me, szdat, score, replace_all_scores, backup)
      isok = false;
      if ~me.is_valid || me.readonly, return; end      
      if ~exist('backup','var')
        backup = true;
      end
      
      isok = me.updateScoreBoard(score, replace_all_scores, backup);
      if ~isok, return, end
      szdat = me.updateSzDat(szdat, false);
      
      % save szdat
      if backup
        szfile  = fullfile(me.dbsettings.SzDbFolder, [char(szdat.SeizureID),'.mat']);
        sztable = table2struct(szdat);
        save(szfile,'-struct','sztable');
        szfinfo = dir(szfile);
        szdat.cfg.filemoddatenum = szfinfo(1).datenum;   
      end
      isok = true;
    end

    function [szdat, isok] = deleteScore(me, szdat, userid)
      isok = false;
      if ~me.is_valid || me.readonly, return; end  
      
      szid   = szdat.SeizureID;
      userid = upper(userid);

      % Delete from database
      me.loadDb('ScoreBoard');   % check against a fresh copy
      mask = me.scoreboard.SeizureID == szid & me.scoreboard.UserID == userid;
      me.scoreboard(mask,:) = [];
      
      % Deleted rows may contribute to DBTABLE values, keep these for now
      
      % Save to disk
      histnote = sprintf('Delete scores %s::%s', szid, userid);
      isok = me.saveScoreBoard(histnote);
      szdat.szviewerapp.ScoreBoard2 = me.getSeizureScoreBoard(szid);
       
    end
        
    function isok = addEpochResponse(me, expid, epresp, backup)
      
      isok = false;      
      if ~me.is_valid || me.readonly, return; end

      if ~exist('backup','var')
        backup = true;
      end
      
      expid  = string(expid);
      epresp = string(epresp);
      if numel(expid) > 1, return; end
      
      % check expid is in db
      recfound = any(me.recdb.EXPID == string(expid));
      if ~recfound, return; end
      
      % load latest epoch table
      me.loadDb('Epochs');
      
      % delete existing row
      existing_row = me.epochdb.EXPID == string(expid);
      me.epochdb(existing_row,:) = [];
      
      % expand columns if necessary
      nEp = numel(epresp);
      if width(me.epochdb) < nEp+1
        for ee = width(me.epochdb):nEp
          me.epochdb.(['RespEp',num2str(ee)])(:) = "";
        end
      end
      
      % add new row
      warning off
      me.epochdb.EXPID(end+1) = expid;
      warning on
      respep = arrayfun(@(x) ['RespEp',num2str(x)], 1:nEp, 'UniformOutput', false);
      me.epochdb{end, respep} = strtrim(epresp(:)');
      me.epochdb.Properties.RowNames = me.epochdb.EXPID;
      
      % save
      isok = me.saveEpochDb(sprintf('Add Epoch Response: %s', expid), backup);        
    end
    
    function isok = updateExperiment(me, expdat, expcfg)
      isok = false;
      if ~me.is_valid || me.readonly, return; end
      if ~isfieldT(expdat,'EXPID'), return; end
      if ~exist('expcfg','var'), expcfg = {}; end

      me.loadDb('Mouse');   % check against a fresh copy
      [~,expidx] = ismember(expdat.EXPID,me.recdb.EXPID);
      if isempty(expidx)
        expidx = height(me.recdb) + height(expdat);
        warning off
        me.recdb.EXPID(expidx) = expdat.EXPID;
        me.recdb.Properties.RowNames(expidx) = me.recdb.EXPID;
        warning on
      end
      if ~istable(expdat)
        expdat = struct2table(expdat);
      end
      
      % Update info from experiment config struct
      if ~isempty(expcfg)
        for ii = 1:height(expdat)
          try
            expdat(ii,:) = me.updateExpCfg(expdat(ii,:), expcfg{ii});
          end
        end
      end
      
      FF = intersect(me.recdb.Properties.VariableNames, expdat.Properties.VariableNames);
      me.recdb(expidx,FF) = expdat(:,FF);
      
      % Save DB
      isok = me.saveRecDb(sprintf('Experiment Update: %s', strjoin(expdat.EXPID,', ')));    
    end
    
    
    function Mdat = getMouseSummary(me, mouse, reviewer)

      Mdat.mouseinfo = me.grandmousetable(me.mousedb.Mouse == mouse,:);
      if isempty(Mdat.mouseinfo)
        Mdat.mouseinfo.Mouse = mouse;
      end
      
      % Surgery1 and Surgery2 dates
      sx = me.mousemaster.surgerydb(me.mousemaster.surgerydb.Mouse == mouse,:);
      sx = sortrows(sx,'SurgeryDate','ascend');
      switch height(sx)
        case 0
          Mdat.mouseinfo.Surgery1Date = NaT;
          Mdat.mouseinfo.Surgery2Date = NaT;
        case 1
          Mdat.mouseinfo.Surgery1Date = sx.SurgeryDate(1);
          Mdat.mouseinfo.Surgery2Date = NaT;
        otherwise
          Mdat.mouseinfo.Surgery1Date = sx.SurgeryDate(1);
          Mdat.mouseinfo.Surgery2Date = sx.SurgeryDate(2);
      end

      % Recordings table
      Mdat.rec  = me.recdb(me.recdb.Mouse == mouse,:);
      Mdat.rec  = sortrows(Mdat.rec, {'ExperimentDate','EXPID'});
      
      % Seizure table
      if ~exist('reviewer','var')
        reviewer = "";
      else
        reviewer = string(reviewer);
      end

      if isempty(reviewer) || ismissing(reviewer) || ismember(reviewer,["","-","_DBTABLE"])
        Mdat.szdb = me.grandsztable(me.grandsztable.Mouse == mouse,:);
      else
        szid = me.grandsztable.SeizureID(me.grandsztable.Mouse == mouse,:);
        Mdat.szdb = me.getReviewerGrandSzTable(szid,reviewer);
      end
      Mdat.szdb = sortrows(Mdat.szdb,{'ExperimentDate','SeizureID'});

      % Scoreboard
      scoremask = ismember(me.scoreboard.SeizureID, Mdat.szdb.SeizureID);
      Mdat.scoreboard = me.scoreboard(scoremask,:);

      switch me.dbsettings.SummaryType
        case {'StimEpochs'}
          Mdat = me.getMouseSummary_StimEpochs(Mdat);
        case {'RecordingTime'}
          Mdat = me.getMouseSummary_TimeBase(Mdat);
        case {'TimeOfDay'}
          Mdat = me.getMouseSummary_TimeOfDay(Mdat);
      end
      
    end
  
    function [isok, mouserow] = updateMouse(me, Mdat, varargin)
      isok = false;
      mouserow = [];
      if ~me.is_valid || me.readonly, return; end
      if ~isfieldT(Mdat,'Mouse'), return; end
      if ~istable(Mdat)
        Mdat = struct2table(Mdat);
      end
      
      % Update MouseMaster
      isok = me.mousemaster.addMouse(Mdat, varargin{:});
      
      me.loadDb('Mouse');   % check against a fresh copy
      midx = find(me.mousedb.Mouse == Mdat.Mouse);
      if isempty(midx)
        midx = height(me.mousedb) + 1;
        warning off
        me.mousedb.Mouse(midx) = Mdat.Mouse;
        me.mousedb.Properties.RowNames = me.mousedb.Mouse;
        warning on
      end
      FF = intersect(me.mousedb.Properties.VariableNames, Mdat.Properties.VariableNames);
      me.mousedb(midx,FF) = Mdat(:,FF);
      mouserow = me.mousedb(midx,:);
      
      try
        me.backupDb(sprintf('Mouse Update: %s', Mdat.Mouse));
        writetable(me.mousedb, me.excelfile, 'Sheet', 'Mouse',       "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        me.updateGrandTables();
      catch Error
        isok = false;
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end 
    end
    
    function [isok, mouserow] = renameMouse(me, oldname, newname)
      isok = false;
      mouserow = [];
      if ~me.is_valid || me.readonly, return; end
      
      % Update MouseMaster
      oldname = string(oldname);
      newname = string(newname);
      isok = me.mousemaster.renameMouse(oldname, newname);

      me.loadDb();   % check against a fresh copy
      
      % Update mouse table
      % If newname already exist, use that instead, and delete any conflicts
      midx = find(me.mousedb.Mouse == oldname);
      if ~isempty(midx)
        mnew_exist = ismember(newname, me.mousedb.Mouse);
        if mnew_exist
          me.mousedb(midx,:) = [];
        else
          me.mousedb.Mouse(midx) = newname;
          me.mousedb.Properties.RowNames{midx} = char(newname);
        end
      end
      
      % Update exp id
      exps = me.recdb.Mouse == oldname;
      me.recdb.Mouse(exps) = newname;
      
      old_expid = "EXP_" + oldname + "_";
      new_expid = "EXP_" + newname + "_";
      exps = find(startsWith(me.recdb.EXPID,old_expid));
      new_expid_ = new_expid + extractAfter(me.recdb.EXPID(exps),old_expid);
      exmask     = ismember(new_expid_, me.recdb.EXPID);
      
      exp_update = exps(~exmask);
      me.recdb.EXPID(exp_update) = new_expid_(~exmask);
      me.recdb.Properties.RowNames(exp_update) = cellstr(new_expid_(~exmask));
      me.recdb(exps(exmask),:) = [];

      exps = find(startsWith(me.recevtdb.EXPID,old_expid));
      new_expid_ = new_expid + extractAfter(me.recevtdb.EXPID(exps),old_expid);
      exmask     = ismember(new_expid_, me.recevtdb.EXPID);
      exp_update = exps(~exmask);
      me.recevtdb.EXPID(exp_update) = new_expid_(~exmask);

      exps = find(startsWith(me.epochdb.EXPID,old_expid));
      new_expid_ = new_expid + extractAfter(me.epochdb.EXPID(exps),old_expid);
      exmask     = ismember(new_expid_, me.epochdb.EXPID);
      exp_update = exps(~exmask);
      me.epochdb.EXPID(exp_update) = new_expid_(~exmask);
      me.epochdb.Properties.RowNames(exp_update) = cellstr(new_expid_(~exmask));
      me.epochdb(exps(exmask),:) = [];

      % update seizure id
      sz = startsWith(me.szdb.EXPID,old_expid);
      me.szdb.EXPID(sz) = new_expid + extractAfter(me.szdb.EXPID(sz), old_expid);
      
      old_szid = "SZ_" + oldname + "_";
      new_szid = "SZ_" + newname + "_";
      sz = find(startsWith(me.szdb.SeizureID,old_szid));
      new_szid_ = new_szid + extractAfter(me.szdb.SeizureID(sz),old_szid);
      szmask    = ismember(new_szid_, me.szdb.SeizureID);
      sz_update = sz(~szmask);       
      me.szdb.SeizureID(sz_update)    = new_szid_(~szmask);
      me.szdb.Properties.RowNames(sz) = cellstr(new_szid_(~szmask));
      me.szdb(sz(szmask),:)           = [];

      sz = find(startsWith(me.scoreboard.Properties.RowNames,old_szid));
      new_szid_  = new_szid  + extractAfter(me.scoreboard.SeizureID(sz),old_szid);
      new_rowid_ = new_szid_ + "::" + me.scoreboard.UserID(sz) + "::" + me.scoreboard.ScoreName(sz);
      szmask     = ismember(new_rowid_, me.scoreboard.Properties.RowNames);
      sz_update  = sz(~szmask);             
      me.scoreboard.SeizureID(sz_update) = new_szid_(~szmask);     
      me.scoreboard.Properties.RowNames(sz_update) = cellstr(new_rowid_(~szmask));

      % rename seizure files
      szfolder = me.dbsettings.SzDbFolder;
      szfiles  = dir(fullfile(szfolder,old_szid+"*"));
      szfiles  = struct2table(szfiles);
      for ii = 1:height(szfiles)
        newszfile = new_szid  + extractAfter(szfiles.name{ii},old_szid);
        if ~exist(fullfile(szfolder, newszfile), 'file')
          movefile(fullfile(szfolder,szfiles.name{ii}), fullfile(szfolder, newszfile));
        
          % update szmat content
          if endsWith(newszfile,".mat")
            szdat = load(fullfile(szfolder, newszfile));
            szdat.Mouse     = newname;
            szdat.EXPID     = new_expid + extractAfter(szdat.EXPID,    old_expid);
            szdat.SeizureID = new_szid  + extractAfter(szdat.SeizureID,old_szid);
            save(newszfile,'-struct','szdat');
          end
        else
          delete(fullfile(szfolder,szfiles.name{ii}));
        end
          
      end

      try
        me.backupDb(sprintf('Mouse Rename: %s -> %s', oldname, newname));
        writetable(me.mousedb,    me.excelfile, 'Sheet', 'Mouse',       "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        writetable(me.recdb,      me.excelfile, 'Sheet', 'Recordings',  "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        writetable(me.recevtdb,   me.excelfile, 'Sheet', 'RecEvents',   "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        writetable(me.epochdb,    me.excelfile, 'Sheet', 'Epochs',      "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        writetable(me.szdb,       me.excelfile, 'Sheet', 'Seizures',    "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        writetable(me.scoreboard, me.excelfile, 'Sheet', 'ScoreBoard2', 'WriteMode', 'overwritesheet', 'UseExcel', me.has_excel);
        me.loadDb('Mouse'); % update mousemaster
        me.updateGrandTables();
%         isok = true;
      catch Error
        isok = false;
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end 
    end
    

    function [gsum, rec_, sz_] = getGrandSummary(me, cfg)
      gsum = [];
      if ~me.is_valid, return; end
      
      if ~exist('cfg','var')
        cfg = struct();
      end
      if ~isfield(cfg,'stimmode')
        cfg.stimmode = "";
      end
      if ~isfield(cfg,'sztype')
        cfg.sztype = "oAD";
      end
      
      switch cfg.sztype
        case "BS"
          sztype = @(rs) rs > 0;
        case "ES"
          sztype = @(rs) rs == 0;
        otherwise
          sztype = @(rs) true(size(rs));
      end
      
      gsum.summary = me.grandmousetable(:,{'ExpGroup','Mouse','ImplantType'});
      gsum.summary = sortrows(gsum.summary, {'ExpGroup','ImplantType','Mouse'});
      maxep = min(max(me.recdb.nEpochs),15);
      
      % For each mouse
      %   1. Display: ExpGroup, Mouse, OptoVirus, Dosage, ImplantType
      %   2. ExpCalc: nExp, nEpochs, nSeizures, nSeizure/Exp, nSeizure/Epoc
      %   3. ExpRs:   Mean Rs, Median Rs, 25% Rs, 75% Rs, Min Rs, Max Rs
      %   4. EpCalc:  EpSeizure, nEpSeizure/Exp
      %   5. RsCalc:  Mean Rs, Median Rs, Min Rs, Max Rs, 25% Rs, 75% Rs
      gsum.rec_ = me.recdb(contains(me.recdb.StimProtocol,cfg.stimmode),:);
      gsum.sz_  = me.grandsztable(sztype(me.grandsztable.RacineScore),:);
      for mm = 1:height(gsum.summary)
        mouse = gsum.summary.Mouse(mm);
        rec = gsum.rec_(gsum.rec_.Mouse == mouse,:);
        sz  = gsum.sz_ (gsum.sz_ .Mouse == mouse,:);
        gsum.summary.nExp(mm)      = height(rec);
        gsum.summary.nEpochs(mm)   = sum(rec.nEpochs);
        gsum.summary.nSeizures(mm) = height(sz);
        if gsum.summary.nExp(mm)
          gsum.summary.Sz_perExp(mm) = gsum.summary.nSeizures(mm) / gsum.summary.nExp(mm);
          if gsum.summary.nEpochs(mm)
            gsum.summary.Sz_perEp(mm) = gsum.summary.nSeizures(mm) / gsum.summary.nEpochs(mm);
          else
            gsum.summary.Sz_perEp(mm) = nan;
          end
        else
          gsum.summary.Sz_perExp(mm) = nan;
          gsum.summary.Sz_perEp(mm) = nan;
        end            
        
        sz_Rs = sz(sz.RacineScore >= 0, :);
        qRs   = quantile(sz_Rs.RacineScore, [0.25 0.5 0.75]);
        if height(sz_Rs)
          gsum.summary.Rs_mean(mm)   = mean(sz_Rs.RacineScore);
          gsum.summary.Rs_median(mm) = qRs(2);
          gsum.summary.Rs_q25(mm)    = qRs(1);
          gsum.summary.Rs_q75(mm)    = qRs(3);          
          gsum.summary.Rs_min(mm)    = min([nan;sz_Rs.RacineScore]);
          gsum.summary.Rs_max(mm)    = max([nan;sz_Rs.RacineScore]);
        else
          gsum.summary.Rs_mean(mm)   = nan;
          gsum.summary.Rs_median(mm) = nan;
          gsum.summary.Rs_q25(mm)    = nan;
          gsum.summary.Rs_q75(mm)    = nan;          
          gsum.summary.Rs_min(mm)    = nan;
          gsum.summary.Rs_max(mm)    = nan;
        end
        
        % Ep Count
        maxep_mouse = max(rec.nEpochs);
        for ii = 0:maxep
          epstr = ['Ep',num2str(ii)];
          if ii <= maxep_mouse
            gsum.summary.(epstr)(mm) = sum(sz.Epoch==ii);          
          else
            gsum.summary.(epstr)(mm) = nan;
          end
        end
        gsum.summary.EpInf(mm) = sum(sz.Epoch > maxep);          
        
        % Ep per Exp
        for ii = 0:maxep
          nep = sum(ii <= rec.nEpochs);
          if nep
            epstr = ['Ep',num2str(ii),'_perExp'];
            gsum.summary.(epstr)(mm) = sum(sz.Epoch==ii) / nep;
          else
            gsum.summary.(epstr)(mm) = nan;
          end
        end        
        gsum.summary.EpInf_perExp(mm) = sum(sz.Epoch > maxep) / gsum.summary.nExp(mm);          

        % Rs Mean
        for ii = 0:maxep
          nep = sum(ii <= rec.nEpochs);
          if nep
            epstr = ['Ep',num2str(ii),'_Rs_mean'];
            gsum.summary.(epstr)(mm) = mean(sz_Rs.RacineScore(sz_Rs.Epoch==ii));
          else
            gsum.summary.(epstr)(mm) = nan;
          end
        end        
        gsum.summary.EpInf_Rs_mean(mm) = mean(sz_Rs.RacineScore(sz_Rs.Epoch > maxep));

        for ii = 0:maxep
          nep = sum(ii <= rec.nEpochs);
          if nep
            epstr = ['Ep',num2str(ii),'_Rs_median'];
            gsum.summary.(epstr)(mm) = median(sz_Rs.RacineScore(sz_Rs.Epoch==ii));
          else
            gsum.summary.(epstr)(mm) = nan;
          end
        end        
        gsum.summary.EpInf_Rs_median(mm) = median(sz_Rs.RacineScore(sz_Rs.Epoch > maxep));      

        for ii = 0:maxep
          nep = sum(ii <= rec.nEpochs);
          if nep
            epstr = ['Ep',num2str(ii),'_Rs_q25'];
            gsum.summary.(epstr)(mm) = quantile(sz_Rs.RacineScore(sz_Rs.Epoch==ii),0.25);
          else
            gsum.summary.(epstr)(mm) = nan;
          end
        end        
        gsum.summary.EpInf_Rs_q25(mm) = quantile(sz_Rs.RacineScore(sz_Rs.Epoch > maxep),0.25);      

        for ii = 0:maxep
          nep = sum(ii <= rec.nEpochs);
          if nep
            epstr = ['Ep',num2str(ii),'_Rs_q75'];
            gsum.summary.(epstr)(mm) = quantile(sz_Rs.RacineScore(sz_Rs.Epoch==ii),0.75);
          else
            gsum.summary.(epstr)(mm) = nan;
          end
        end        
        gsum.summary.EpInf_Rs_q75(mm) = quantile(sz_Rs.RacineScore(sz_Rs.Epoch > maxep),0.75);      

        for ii = 0:maxep
          nep = sum(ii <= rec.nEpochs);
          if nep
            epstr = ['Ep',num2str(ii),'_Rs_min'];
            gsum.summary.(epstr)(mm) = min([nan;sz_Rs.RacineScore(sz_Rs.Epoch==ii)]);
          else
            gsum.summary.(epstr)(mm) = nan;
          end
        end        
        gsum.summary.EpInf_Rs_min(mm) = min([nan;sz_Rs.RacineScore(sz_Rs.Epoch > maxep)]);      

        for ii = 0:maxep
          nep = sum(ii <= rec.nEpochs);
          if nep
            epstr = ['Ep',num2str(ii),'_Rs_max'];
            gsum.summary.(epstr)(mm) = max([nan;sz_Rs.RacineScore(sz_Rs.Epoch==ii)]);
          else
            gsum.summary.(epstr)(mm) = nan;
          end
        end        
        gsum.summary.EpInf_Rs_max(mm) = max([nan;sz_Rs.RacineScore(sz_Rs.Epoch > maxep)]);      
        
      end
      gsum.summary.Notes = me.grandmousetable.MsNotes;
      
    end
    
    function esum = getExpGroupSummary(me, varargin)
      esum = [];
      [mousesum, rec_, sz_] = me.getGrandSummary(varargin{:});
      if isempty(mousesum), return; end
      esum = struct();
      esum.mousesum = mousesum.summary;
      groupsum = groupsummary([esum.mousesum(:,1), esum.mousesum(:,vartype('numeric'))],'ExpGroup',{'mean','sum','std'});
      epstr1 = arrayfun(@(x) ['sum_Ep', num2str(x)], [0:15, Inf],    'UniformOutput', false);
      epstr2 = arrayfun(@(x) ['mean_Ep',num2str(x),'_perExp'], 0:15, 'UniformOutput', false);
      epstr3 = arrayfun(@(x) ['std_Ep', num2str(x),'_perExp'], 0:15, 'UniformOutput', false);
      esum.groupsum = groupsum(:,['ExpGroup','GroupCount','sum_nExp','sum_nEpochs','sum_nSeizures', ...
        'mean_nSeizures','std_nSeizures','mean_Sz_perExp','std_Sz_perExp','mean_Sz_perEp','std_Sz_perEp',...
        epstr1, epstr2, epstr3]);
      
      epstr1r = arrayfun(@(x) ['Ep', num2str(x)], [0:15, Inf],    'UniformOutput', false);
      epstr2r = arrayfun(@(x) ['Ep',num2str(x),'_perExp'], 0:15, 'UniformOutput', false);
      epstr3r = arrayfun(@(x) ['se_Ep', num2str(x),'_perExp'], 0:15, 'UniformOutput', false);
      esum.groupsum = renamevars(esum.groupsum, ...
        ['GroupCount','sum_nExp','sum_nEpochs','sum_nSeizures', ...
        'mean_nSeizures','std_nSeizures','mean_Sz_perExp','std_Sz_perExp','mean_Sz_perEp','std_Sz_perEp',...
        epstr1, epstr2, epstr3], ...
        ['nMouse','TotalExp','TotalEpochs','TotalSeizures', ...
        'Sz_perMouse','se_Sz_perMouse','Sz_perExp','se_Sz_perExp','Sz_perEp','se_Sz_perEp',...
        epstr1r, epstr2r, epstr3r] ...
      );
        
      % calculate se
      esum.groupsum{:,['se_Sz_perMouse','se_Sz_perExp','se_Sz_perEp',epstr3r]} = ...
        esum.groupsum{:,['se_Sz_perMouse','se_Sz_perExp','se_Sz_perEp',epstr3r]} ./ sqrt(esum.groupsum.nMouse);
    
    end
    
    function selsz = scanSeizureData(me, szlist)
      if ~me.is_valid, return; end
      
      % Scan seizure data files 
      dbdat = dir(me.dbsettings.SzDbFolder);
      dbdat = struct2table(dbdat);
      if ~isempty(dbdat)
        dbdat.SeizureID = cellfun(@(x) string(strtok(x,'.')), dbdat.name);
        szmask = arrayfun(@(x) startsWith(x,'SZ_') & endsWith(x,'.mat'), dbdat.name);
        szmask = szmask & ismember(dbdat.SeizureID,szlist);
        dbdat  = dbdat(szmask,:);
      end
      
      % Match SeizureID to data file
      selsz = me.grandsztable(ismember(me.grandsztable.SeizureID,szlist),:);
      selsz = outerjoin(selsz,dbdat,'Type','Left','MergeKeys',true);
      
      % Scan data source      
      srcroot = me.dbsettings.TDTSource;
      selsz.SzProtocol(:)    = "";
      selsz.SzExtractDate(:) = 0;
      selsz.SzDatestr(:)     = "";
      selsz.SzTimeChange(:)  = "";
      selsz.TDTSrcModDate(:) = 0;
      if exist(srcroot,'dir')
        for ii = 1:height(selsz)

          % When the data was extracted
          szfile = fullfile(me.dbsettings.SzDbFolder,[selsz.SeizureID{ii},'.mat']);
          if ~exist(szfile,'file'), continue; end
          
          szdat  = load(szfile,'cfg');
          selsz.SzProtocol(ii)    = string(szdat.cfg.VERSION);
          selsz.SzExtractDate(ii) = datenum(szdat.cfg.date);
          selsz.SzDatestr(ii)     = string(datestr(szdat.cfg.date));
          if isfield(szdat.cfg,'timingChangedOn')
            selsz.SzTimeChange(ii) = string(szdat.cfg.timingChangedOn);
          end
          
          % Last time source data was modified
          tdtsrc = me.getTDTSourceBlock(selsz.TankPath(ii),selsz.TDTFolder(ii));
          srcdir = dir(fullfile(tdtsrc,'matlab_eeggo*'));
          if numel(srcdir) > 1
            for ss = 1:numel(srcdir)
              dbits = split(srcdir(ss).name,'_');
              dbits = split(dbits{3},'-');
              if endsWith(szlist.Mouse(ii), dbits{1})
                srcdir = srcdir(ss);
                break;
              end
            end
          end
          if ~isempty(srcdir)
            eeggofiles = dir(fullfile(srcdir(1).folder,srcdir(1).name,'*'));
            eeggofiles = eeggofiles(~arrayfun(@(x) x.isdir, eeggofiles));
            latestdate = max([eeggofiles.datenum]);
            selsz.TDTSrcModDate(ii) = latestdate;
          end
        end
      end      
      selsz.Update = selsz.TDTSrcModDate > selsz.SzExtractDate | ...
         ((selsz.SzTimeChange~= "") & selsz.TDTSrcModDate);
    end
       
  
    function [isok, newsz] = extractSeizureData(me, szlist, protocol, callback)
      isok  = false;
      newsz = table();
      if ~me.is_valid, return; end
            
      sztable  = me.grandsztable(ismember(me.grandsztable.SeizureID,szlist),:);
      szfields = sztable.Properties.VariableNames;
      
      % Work out Mat file
      sztable.matseg(:) = "";
      if ismember('seg_b_start__sec',sztable.Properties.VariableNames)
        sztable.matseg(sztable.seg_b_start__sec > 0) = "a";
        sztable.matseg(sztable.seg_b_start__sec > 0 & sztable.DivergentPoint__sec > sztable.seg_b_start__sec) = "b";
        sztable.matseg(sztable.seg_c_start__sec > 0 & sztable.DivergentPoint__sec > sztable.seg_c_start__sec) = "c";
      end
            
      % Process seizures
      outdir = me.dbsettings.SzDbFolder;
      [grps, blks] = findgroups(sztable(:,{'TankPath','TDTFolder','Mouse','Bank','matseg'}));
      szcount = 0;
      newsz = cell(height(blks),1);
      for gg = 1:height(blks)
        try
          szcount = szcount + sum(grps==gg);
          
          sz_ = sztable(grps==gg,:);
          % FIXME: Lock files?
          tdtsrc = me.getTDTSourceBlock(blks.TankPath(gg),blks.TDTFolder(gg));
          newsz{gg} = protocol(tdtsrc, blks.Mouse(gg)+blks.Bank(gg), sz_, outdir);
          newsz{gg} = newsz{gg}(:,szfields);
          
          if exist('callback','var')
            callback(newsz{gg}.SeizureID);
          end
                            
        catch ME
          disp(ME.getReport);
        end
        close all;
      end
      
      newsz(cellfun(@isempty,newsz)) = [];
      newsz = cat(1,newsz{:});
      
      me.updateSzDb(newsz);
      isok  = true;
      
    end
    
    function [isok, err] = updateEXPID(me, oldid, expdat)
      isok = false;
      err  = '';
      if ~me.is_valid || me.readonly, return; end
      
      % Build new id from TDT mdat struct
      newid = me.buildExpID(expdat.info.blockname, expdat.info.mouse);
      if strcmp(newid,oldid), isok = true; return; end

      % Get latest copy
      me.loadDb({'Recordings','RecEvents','Epochs','Seizures','ScoreBoard'});
      
      % Replace Record entry
      fprintf('Renaming %s --> %s ...\n', oldid, newid);
      histnote = sprintf('updateEXPID: %s --> %s', oldid, newid);
      recrow = me.recdb.EXPID == oldid; % & me.recdb.TEVFile ~= "";
      if any(recrow)
        me.recdb(me.recdb.EXPID == newid,:) = [];
        me.recdb.EXPID(recrow) = newid;
        me.recdb.Properties.RowNames{recrow} = char(newid);
        isok = me.saveRecDb(histnote, false);
        if ~isok
          err  = 'saveRecDb error';
          return
        end
      end
      
      % Repace RecEvents table entry
      evtrow = me.recevtdb.EXPID == oldid;
      if any(evtrow)
        me.recevtdb.EXPID(evtrow) = newid;
        isok = me.saveRecEvents(histnote, false);
        if ~isok
          err  = 'saveRecEvents error';
          return
        end
      end

      % Repace Epoch Response table entry
      eprow = me.epochdb.EXPID == oldid;
      if any(eprow)
        me.epochdb(me.epochdb.EXPID == newid,:) = [];
        me.epochdb.EXPID(eprow) = newid;
        me.epochdb.Properties.RowNames{eprow} = char(newid);
        isok = me.saveEpochDb(histnote, false);
        if ~isok
          err  = 'saveEpochDb error';
          return
        end
      end
      
      % Replace Seizure IDs and entries
      szidx = find(me.szdb.EXPID == oldid);
      if ~isempty(szidx)
        me.szdb.EXPID(szidx) = newid;
        [isok, err] = me.updateSeizureID(me.szdb.SeizureID(szidx), "norefresh");
        if ~isok, return, end
      end
      
      isok = true;
    end
    
    function [isok, err] = updateSeizureID(me, oldids, mode)
      isok = false;     
      err = '';
      if ~me.is_valid || me.readonly, return; end

      % Refresh db copy
      if ~exist('mode','var') || mode == "refreshdb"
        me.loadDb({'Seizures','ScoreBoard'});
      end
      
      % Only work with IDs that exist
      [~,szidx] = ismember(oldids,me.szdb.SeizureID);
      
      % Process each SeizureID
      for ii = szidx(:)'
        szdat   = me.szdb(ii,:);
        oldid   = szdat.SeizureID;
        ndigits = strlength(extractAfter(oldid,'_T'));        
        sztime  = szdat.DivergentPoint__sec;
        newid   = me.buildSeizureID(szdat.EXPID, sztime, ndigits);
        
        fprintf('Renaming %s --> %s ...\n', oldid, newid);
        % Update seizure id
        me.szdb.SeizureID(ii) = newid;
        me.szdb.Properties.RowNames{ii} = char(newid);

        % Update scoreboard
        recrows = me.scoreboard.SeizureID == oldid;
        if any(recrows)
          me.scoreboard.SeizureID(recrows) = newid;
        end

        % Rename seizure snippets
        szmat = me.getSeizureFile(oldid);
        if exist([szmat,'.mat'],'file')
          szfiles = dir([szmat,'*']);
          newfile = me.getSeizureFile(newid);
          for ff = 1:numel(szfiles)
            src  = fullfile(szfiles(ff).folder,szfiles(ff).name);
            dest = replace(src, szmat, newfile);
            movefile(src,dest);
          end
        end
      end
      
      % Save DB
      histnote = sprintf('updateSeizureID: %s', mat2str(oldids));
      isok = me.saveSzDb(histnote, false);
      if ~isok
        err = 'saveSzDb error';
        return;
      end
      isok = me.saveScoreBoard(histnote, true);
      if ~isok
        err = 'saveScoreBoard error';
      end
    end
    
    function [isok,FF] = updateDbSettings(me, newsettings)
      FF = intersect(fieldnames(newsettings), fieldnames(me.dbsettings));
      for ff = 1:numel(FF)
        me.dbsettings.(FF{ff}) = newsettings.(FF{ff});
      end
      isok = me.saveDbSettings();
    end    


    function is_ok = updateRecSegTimes(me, segtable)
      is_ok = false;
      if ~me.is_valid || me.readonly, return; end      

      % Load latest recording data
      me.loadDb('Recordings'); 
      segfields = me.recdb.Properties.VariableNames(startsWith(me.recdb.Properties.VariableNames,'seg_'));
      [~,expind] = ismember(segtable.MATFile,me.recdb.MATFile);
      for ii = 1:height(segtable)
        if expind(ii) == 0, continue; end
        % clear existing set times
        me.recdb{expind(ii),segfields} = 0;        
        % set new seg times
        nseg = numel(segtable.segtimes{ii});
        segfields_ = "seg_" + char('a'+(1:nseg-1)') + "_start__sec";
        me.recdb{expind(ii),segfields_} =segtable.segtimes{ii}(2:end);        
      end

      % Save recordings
      updatedExps = me.recdb.EXPID(expind(expind~=0));
      histnote = sprintf('Segtime updated: %s', strjoin(updatedExps,", "));
      me.saveRecDb(histnote);

    end
     
    function isok = openVideo(me, src, starttime, player)

      if ismember(src,me.szdb.SeizureID)
        tdtfolder = me.getSeizureBlockPath(src);
        if ~exist('starttime','var')
          starttime = me.szdb.DivergentPoint__sec(src) - 10;
        end
      elseif ismember(src,me.recdb.EXPID)
        tdtfolder = me.getRecBlockPath(src);
      else
        tdtfolder = src;
      end

      % Verify existence of AVI files
      avifiles = dir(fullfile(tdtfolder,'*.avi'));
      if isempty(avifiles)  % searach backup data store
        tdtfolder = strrep(tdtfolder, me.dbsettings.TDTSource, me.dbsettings.BackupTDTSource);
        avifiles = dir(fullfile(tdtfolder,'*.avi'));
      end      
      if isempty(avifiles)
        return;
      end

      if ~exist('player','var'),    player    = []; end
      if ~exist('starttime','var'), starttime = 0;  end
      
      % Calls static function to finish it off
      isok = me.openVideo_static(tdtfolder, starttime, player, avifiles);
      
    end
        
  end
  
  methods (Static)

    function expdat = loadExperiment(matF, varargin)
      matF = char(sunlab.utils.normalizePath(matF));
      if numel(varargin) && strcmp(varargin{1},'matobj')
        expdat = struct();
        expdat.matobj = matfile(matF, 'Writable', false);
        expdat.info   = expdat.matobj.info;
      else      
        expdat = load(matF, varargin{:});
        expdat.matobj   = []; 
      end
      expdat.matfile  = matF;
      [expdat.tdtfolder, mfile] = fileparts(matF);
      expdat.tdtfolder = char(sunlab.utils.normalizePath(expdat.tdtfolder));
      expdat.matfile   = char(sunlab.utils.normalizePath(expdat.matfile));

      % Align tdt folder
      if ~isfield(expdat.info,'blockdir') || ~strcmp(expdat.info.blockdir, expdat.tdtfolder)
        expdat.info.blockdir     = char(expdat.tdtfolder);
        expdat.info.tankpath     = fileparts(expdat.info.blockdir);
      end      

      if isfield(expdat,'tdtheader')
        expdat.tdtheader = sunlab.szdb.SunLabExcelDb4.repairTdtHeaderPaths(expdat.tdtheader, expdat.tdtfolder);
      end
      % header_blockdir = fileparts(expdat.tdtheader.tevPath);
      % if isfield(expdat,'tdtheader') && ~strcmp(header_blockdir, expdat.tdtfolder)
      %   expdat.tdtheader.tevPath = strrep(expdat.tdtheader.tevPath, header_blockdir, expdat.tdtfolder);
      % end

      if ~isfield(expdat,'time_ranges')
        expdat.time_ranges = [0; Inf];
      end

      if ~isfield(expdat.info,'mouse') && isfield(expdat.info,'blockname') 
        expdat.info.mouse = strtok(expdat.info.blockname,'-');
        expdat.info.bank  = '';
      elseif ~isfield(expdat.info,'bank')
        expdat.info.bank = '';
      end
      if any(expdat.info.mouse(1) == '0123456789')
        % give mouse prefix
        if contains(expdat.info.Experiment,'Opto')
          expdat.info.mouse = ['OP',expdat.info.mouse];
        elseif startsWith(expdat.info.Experiment,'Kindling') || startsWith(expdat.info.Experiment,'VentralKindling')
          expdat.info.mouse = ['KI',expdat.info.mouse];
        elseif startsWith(expdat.info.Experiment,'PowerStep')
          expdat.info.mouse = ['OP',expdat.info.mouse];
        elseif contains(expdat.info.Experiment,'KA')
          expdat.info.mouse = ['KA',expdat.info.mouse];
        end
      end
      if ~isfield(expdat.info,'segment')
        expdat.info.segment = '';
      end
      if ~isfield(expdat,'notes')
        expdat.notes = '';
      end      
      if ~isfield(expdat,'reviewtag')
        expdat.reviewtag = '';
      end      
      if isempty(expdat.info.Experiment)
        expdat.info.Experiment = '';
      end    
      
      % load expcfg INI
      matroot = extractBefore(mfile,lettersPattern(0,1)+textBoundary("end"));
      expcfgfile = fullfile(expdat.tdtfolder, [char(matroot),'_expcfg.ini']);
      expdat.expcfg_ini = sunlab.szdb.SunLabExcelDb4.loadExpCfg(expcfgfile);
      % matroot = extractBefore(mfile,lettersPattern(0,1)+textBoundary("end"));
      % expcfgfile = fullfile(expdat.tdtfolder, [char(matroot),'_expcfg.ini']);
      % if exist(expcfgfile,'file')
      %   expdat.expcfg_ini = sunlab.utils.ini2struct(expcfgfile);
      % else
      %   expdat.expcfg_ini = [];
      % end  
            
      % Look for notes file
      ntfile = fullfile(expdat.tdtfolder,'RecManager',[char(matroot),'.notes']);
      if isfile(ntfile)
        notes = readlines(ntfile);
        expdat.notes = notes{1};    
      elseif ~isempty(expdat.expcfg_ini) && isfield(expdat.expcfg_ini,'ExpInfo') && isfield(expdat.expcfg_ini.ExpInfo,'ExpNotes')
        expdat.notes = expdat.expcfg_ini.ExpInfo.ExpNotes;
      else
        expdat.notes = '-';
      end            

      if ~isempty(expdat.expcfg_ini)
        if isfield(expdat.expcfg_ini,'expcfg') && ~strcmp(expdat.info.mouse, expdat.expcfg_ini.expcfg.Mouse)
          expdat.info.mouse = expdat.expcfg_ini.expcfg.Mouse;
        elseif isfield(expdat.expcfg_ini,'ExpInfo') && ~strcmp(expdat.info.mouse, expdat.expcfg_ini.ExpInfo.Mouse)
          expdat.info.mouse = expdat.expcfg_ini.ExpInfo.Mouse;
        end
      end
      
      % Look for review tag
      revfile = fullfile(expdat.tdtfolder,'RecManager',[char(mfile),'.reviewed*']);
      revfile = dir(revfile);
      if numel(revfile)
        [~,~,rtag] = fileparts(revfile(1).name);
        expdat.reviewtag = rtag;    
      else
        expdat.reviewtag = '';
      end            
      
    end

    function expcfg_ini = loadExpCfg(expcfgfile)
      expcfgfile = char(sunlab.utils.normalizePath(expcfgfile));

      % load expcfg INI
      if exist(expcfgfile,'file')
        expcfg_ini = sunlab.utils.ini2struct(expcfgfile);
      else
        expcfg_ini = [];
      end  

    end

    function dbsettings = normalizeDbSettings(dbsettings)
      path_fields = ["MouseDb","TDTSource","BackupTDTSource","SzDbFolder","HistoryFolder"];
      for ii = 1:numel(path_fields)
        field = path_fields(ii);
        if isfield(dbsettings, field)
          dbsettings.(field) = sunlab.utils.normalizePath(dbsettings.(field));
        end
      end
    end

    function tbl = normalizeDbTablePaths(tbl, vars, strip_leading_sep)
      if nargin < 3
        strip_leading_sep = false;
      end
      if isempty(tbl)
        return;
      end

      vars = intersect(string(tbl.Properties.VariableNames), string(vars));
      for ii = 1:numel(vars)
        tbl.(vars(ii)) = sunlab.utils.normalizePath(tbl.(vars(ii)), strip_leading_sep);
      end
    end

    function tdtheader = repairTdtHeaderPaths(tdtheader, tdtfolder)
      if ~isfield(tdtheader, 'tevPath') || isempty(tdtheader.tevPath)
        return;
      end

      tevpath = string(sunlab.utils.normalizePath(tdtheader.tevPath));
      tdtfolder = string(sunlab.utils.normalizePath(tdtfolder));
      if tevpath == "" || ismissing(tevpath)
        return;
      end

      if isfile(tevpath)
        tdtheader.tevPath = char(tevpath);
        return;
      end

      [~, tevname, tevext] = fileparts(tevpath);
      local_tev = fullfile(tdtfolder, tevname + tevext);
      if isfile(local_tev)
        tdtheader.tevPath = char(local_tev);
        return;
      end

      tevfiles = dir(fullfile(tdtfolder, '*.tev'));
      if numel(tevfiles) == 1
        tdtheader.tevPath = fullfile(tevfiles(1).folder, tevfiles(1).name);
      else
        tdtheader.tevPath = char(tevpath);
      end
    end


    function expid = buildExpID(blkname, mouse)
      blkparts = split(blkname,'-');
      expdate  = blkparts{end-1};
      exptime  = blkparts{end}(1:4);
      expid    = sprintf("EXP_%s_D%s-%s", mouse, expdate, exptime);
    end

    function szid = buildSeizureID(expid, sztime, ndigits)
      sztime = round(sztime);
      if ~exist('ndigits','var')
        ndigits = ceil(log10(sztime));
        ndigits = max(ndigits,4);
      end      
      expref = extractAfter(expid,'EXP_');
      tref   = sprintf(['T%0',num2str(ndigits),'d'], sztime);
      szid   = sprintf("SZ_%s_%s", expref, tref);      
    end        
    

    function isok = openVideo_static(tdtfolder, starttime, player, avifiles)      
      VLC_PLAYER = "C:\Program Files (x86)\VideoLAN\VLC\vlc.exe";
      POT_PLAYER = "C:\Program Files\DAUM\PotPlayer\PotPlayerMini64.exe";      
      
      isok = false;

      if ~exist('starttime','var')
        starttime = 0;
      end
      
      if ~exist('player','var') || isempty(player)
        if exist(POT_PLAYER,'file')
          player = "potplayer";
        elseif exist(VLC_PLAYER,'file')
          player = "vlc";
        else
          player = "";
        end
      end
      switch lower(string(player))
        case "vlc"
          PLAYER = "C:\Program Files (x86)\VideoLAN\VLC\vlc.exe";
          PLAY   = @(vfile,time) system(sprintf('"%s" "%s" --start-time=%d --no-one-instance-when-started-from-file &', PLAYER, vfile, round(time-10)));

        case "system"
          PLAYER = "";
          
        otherwise  
        %case "potplayer"           
          PLAYER = "C:\Program Files\DAUM\PotPlayer\PotPlayerMini64.exe";
          PLAY   = @(vfile,time) system(sprintf('"%s" "%s" /seek=%d &', PLAYER, vfile, round(time-10)));
      end

      % Check if the specified video players are available
      %   otherwise call windows default player
      if ~exist(PLAYER,'file')
        if PLAYER ~= ""
          warning('Video player "%s" is not found.', PLAYER);
        end
        PLAY = @(vfile, time) winopen(vfile);      
      end
          
      % Scan for video files
      if ~exist('avifiles', 'var') || isempty(avifiles)
        avifiles = dir(fullfile(tdtfolder,'*.avi'));
        if isempty(avifiles)
          return;
        end
      end
      
      % Check subtitle files
      %   - generate from mat files
      tdt_mat = [];
      for ii = 1:numel(avifiles)
        [~,subfile] = fileparts(avifiles(ii).name);
        subfile = fullfile(tdtfolder,[subfile,'.sub']);
        avifiles(ii).sub = subfile;
        if ~exist(subfile,'file')
          if isempty(tdt_mat)
            matfile = dir(fullfile(tdtfolder,'*.mat'));
            if ~isempty(matfile)
              tdt_mat = load(fullfile(matfile(1).folder,matfile(1).name),'epocs');              
              if numel(matfile) > 1   % concatenate all frames
                for mm = 2:numel(matfile)
                  dat_ = load(fullfile(matfile(mm).folder,matfile(mm).name),'epocs');
                  if isfield(dat_.epocs,'Cam1')
                    tdt_mat.epocs.Cam1(mm) = dat_.epocs.Cam1;
                  end
                  if isfield(dat_.epocs,'Cam2')
                    tdt_mat.epocs.Cam2(mm) = dat_.epocs.Cam2;
                  end
                end
                if isfield(tdt_mat.epocs,'Cam1')
                  tdt_mat.epocs.Cam1(1).onset  = cat(1, tdt_mat.epocs.Cam1.onset);
                  tdt_mat.epocs.Cam1(1).offset = cat(1, tdt_mat.epocs.Cam1.offset);
                  tdt_mat.epocs.Cam1(1).data   = cat(1, tdt_mat.epocs.Cam1.offset);
                  [~, uidx] = unique(tdt_mat.epocs.Cam1(1).data);
                  tdt_mat.epocs.Cam1(1).data   = tdt_mat.epocs.Cam1(1).data(uidx);
                  tdt_mat.epocs.Cam1(1).onset  = tdt_mat.epocs.Cam1(1).onset(uidx);
                  tdt_mat.epocs.Cam1(1).offset = tdt_mat.epocs.Cam1(1).offset(uidx);
                  tdt_mat.epocs.Cam1 = tdt_mat.epocs.Cam1(1);
                end
                if isfield(tdt_mat.epocs,'Cam2')
                  tdt_mat.epocs.Cam2(1).onset  = cat(1, tdt_mat.epocs.Cam2.onset);
                  tdt_mat.epocs.Cam2(1).offset = cat(1, tdt_mat.epocs.Cam2.offset);
                  tdt_mat.epocs.Cam2(1).data   = cat(1, tdt_mat.epocs.Cam2.offset);
                  [~, uidx] = unique(tdt_mat.epocs.Cam2(1).data);
                  tdt_mat.epocs.Cam2(1).data   = tdt_mat.epocs.Cam2(1).data(uidx);
                  tdt_mat.epocs.Cam2(1).onset  = tdt_mat.epocs.Cam2(1).onset(uidx);
                  tdt_mat.epocs.Cam2(1).offset = tdt_mat.epocs.Cam2(1).offset(uidx);
                  tdt_mat.epocs.Cam2 = tdt_mat.epocs.Cam2(1);
                end
              end
            end
          end
          if ~isempty(tdt_mat)
            camstr = avifiles(ii).name(end-7:end-4);
            sunlab.tdt.tdtmat2sub(tdt_mat, camstr, subfile);          
          end
        end
      end
      
      % open avi
      for ii = 1:numel(avifiles)
        vfile = fullfile(avifiles(ii).folder,avifiles(ii).name);
        if starttime ~= 0
          warning off
          vinfo = aviinfo(vfile);
%           [f1,s1,tt] = textread(avifiles(ii).sub,'{%d}{%s}%.4f',1);
          ll  = readlines(avifiles(ii).sub);
          ll2 = extractAfter(ll,"}"+digitBoundary);
          tt  = double(ll2);
          [~,midx] = min(abs(starttime-tt));
          starttime_ = midx / vinfo.FramesPerSecond;
        else
          starttime_ = starttime;
        end
        PLAY(vfile, starttime_);        
%         system(sprintf('"%s" "%s" /seek=%d &', ...
%           PLAYER, vfile, round(starttime-10)));
        % VLC
%         system(sprintf('"%s" "%s" --start-time=%d --no-one-instance-when-started-from-file &', PLAYER, vfile, round(starttime-5)));        
        % Default player
%         winopen(fullfile(avifiles(ii).folder,avifiles(ii).name));    
      end
      isok = true;
    end
        
  
  end
  
  
  methods (Access=protected)
    
    function updateGrandTables(me)
%       if ~me.is_valid, return; end

      % Joint Mouse Table
      if isempty(me.mousemaster.mousedb)
         me.grandmousetable = me.mousedb;
      else
         msfields = setdiff(me.mousedb.Properties.VariableNames, me.mousemaster.mousedb.Properties.VariableNames);
         me.grandmousetable = [me.mousemaster.mousedb(me.mousedb.Mouse,:), me.mousedb(:,msfields)];      
      end
      
      % Joint Recordings Table
      me.grandrectable = outerjoin(me.recdb, me.grandmousetable, 'Type','Left', 'Keys','Mouse', 'MergeKeys', true);
      me.grandrectable.Properties.RowNames = me.grandrectable.EXPID;
      me.grandrectable = me.grandrectable(me.recdb.EXPID,:);
      me.grandrectable.MATSrc = me.getRecMATSource(me.grandrectable);      
      
      % Joint Seizure Table
      me.grandsztable  = outerjoin(me.szdb, me.grandrectable, 'Type','Left', 'Keys','EXPID', 'MergeKeys', true);
      me.grandsztable.Properties.RowNames = me.grandsztable.SeizureID;
      me.grandsztable = me.grandsztable(me.szdb.SeizureID,:);
      me.grandsztable.BLKPath = me.getSeizureBlockPath(me.grandsztable);
      me.grandsztable.MATSrc  = me.getSeizureMATSource(me.grandsztable);
      
      % Split scoreboard by seizure
      %  - This is a time hog, need to work out how to do it more efficiently
      %
      % % sbpool = cell(height(me.grandsztable),1);
      % % for zz = 1:height(me.grandsztable)
      % %   szid = me.grandsztable.SeizureID(zz);
      % %   sb   = me.scoreboard(me.scoreboard.SeizureID == szid,:);        
      % %   % Deal with DBTABLE vavlues        
      % %   sbpool{zz} = sb;
      % % end
      % % me.grandsztable.ScoreBoard = sbpool;      
      
    end
    
    function sb = getSeizureScoreBoard(me, szid, reviewer)
      sb = me.scoreboard([],:);
      if isempty(szid), return; end
      
      szmask = me.scoreboard.SeizureID == szid;
      if exist('reviewer','var')
        szmask = szmask & me.scoreboard.UserID == reviewer;
      end
      sb = me.scoreboard(szmask,:);
      
    end

    function gsztable = getReviewerGrandSzTable(me, szid, reviewer)
      
      % FIXME: Work out a good way to identify non-score fields
      NONSCORE_FIELDS = ["SeizureID","EXPID","MATSeg","SzOnsetDateTime","ModifiedDate","Scorer","Scored","SnipFile","SnipType", ...
        "Epoch","EpochStart__sec", "StimEnd__sec", arrayfun(@(x) "RespDelay_Ch"+x+"__ms", 1:12)];

      % Skinny start
      szdb_ = me.szdb(szid,NONSCORE_FIELDS);

      % Some must-have fields
      szdb_.RacineScore(:)            = -1;
      szdb_.SzOnsetType(:)            = "";
      szdb_.SzEndType(:)              = "";
      szdb_.Scored(:)                 = false;
      szdb_.Scorer(:)                 = reviewer;
      szdb_.DivergentPoint__sec(:)    = nan;
      szdb_.ParoxysmalStart__sec(:)   = nan;
      szdb_.BehaviorStart__sec(:)     = nan;
      szdb_.EndTime__sec(:)           = nan;
          
      for jj = 1:height(szdb_)            
        sb = me.getSeizureScoreBoard(szdb_.SeizureID(jj), reviewer);
        if isempty(sb), continue; end

        szdb_.Scored(jj) = true;
        for kk = 1:height(sb)
          switch sb.ScoreType(kk)
            case "value"
              szdb_.(sb.ScoreName(kk))(jj) = sb.ScoreValue(kk);
            case "text"
              szdb_.(sb.ScoreName(kk))(jj) = sb.ScoreText(kk);
            case "timing"
              szdb_.(sb.ScoreName(kk))(jj) = sb.ScoreTime__sec(kk);
          end
        end
      end      

      % Joint Seizure Table
      gsztable = outerjoin(szdb_, me.grandrectable, 'Type','Left', 'Keys','EXPID', 'MergeKeys', true);
      gsztable.Properties.RowNames = gsztable.SeizureID;
      gsztable = gsztable(szdb_.SeizureID,:);
      gsztable.BLKPath = me.getSeizureBlockPath(gsztable);
      gsztable.MATSrc  = me.getSeizureMATSource(gsztable);      

    end

    function isok = saveSzDb(me, histnote, option)
      isok   = false;
      backup = true;
      if ~me.is_valid || me.readonly, return; end      
      if ~exist('histnote','var'), histnote = []; end
      if exist('option','var')
        if islogical(option)
          backup = option;
        elseif ischar(option)
          backup = false;
          me.excelfile = option;
        end
      end
      
      try
        if backup, me.backupDb(histnote); end
        writetable(me.szdb, me.excelfile, 'Sheet', 'Seizures', "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        me.updateGrandTables();
        isok = true;
      catch Error
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end 
    end
    
    function isok = saveRecDb(me, histnote, option)
      isok   = false;
      backup = true;
      if ~me.is_valid || me.readonly, return; end      
      if ~exist('histnote','var'), histnote = []; end
      if exist('option','var')
        if islogical(option)
          backup = option;
        elseif ischar(option)
          backup = false;
          me.excelfile = option;
        end
      end
      
      try 
        if backup, me.backupDb(histnote); end
        writetable(me.recdb, me.excelfile, 'Sheet', 'Recordings', "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        me.updateGrandTables();
        isok = true;
      catch Error
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end 
    end    

    function isok = saveRecEvents(me, histnote, option)
      isok   = false;
      backup = true;
      if ~me.is_valid || me.readonly, return; end      
      if ~exist('histnote','var'), histnote = []; end
      if exist('option','var')
        if islogical(option)
          backup = option;
        elseif ischar(option)
          backup = false;
          me.excelfile = option;
        end
      end
      
      try 
        if backup, me.backupDb(histnote); end
        writetable(me.recevtdb, me.excelfile, 'Sheet', 'RecEvents', "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
%         me.updateGrandTables();
        isok = true;
      catch Error
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end 
    end  
    
    function isok = saveEpochDb(me, histnote, option)
      isok = false;
      backup = true;
      if ~me.is_valid || me.readonly, return; end      
      if ~exist('histnote','var'), histnote = []; end
      if exist('option','var')
        if islogical(option)
          backup = option;
        elseif ischar(option)
          backup = false;
          me.excelfile = option;
        end
      end
      
      try 
        if backup, me.backupDb(histnote); end
        writetable(me.epochdb, me.excelfile, 'Sheet', 'Epochs', "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        isok = true;
      catch Error
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end 
    end    
    
    function isok = saveScoreBoard(me, histnote, option)
      isok = false;
      backup = true;
      if ~me.is_valid || me.readonly, return; end      
      if ~exist('histnote','var'), histnote = []; end
      if exist('option','var')
        if islogical(option)
          backup = option;
        elseif ischar(option)
          backup = false;
          me.excelfile = option;
        end
      end
      
      try 
        if backup, me.backupDb(histnote); end
        writetable(me.scoreboard, me.excelfile, 'Sheet', 'ScoreBoard2', 'WriteMode', 'overwritesheet', 'UseExcel', me.has_excel);
        me.updateGrandTables();
        isok = true;
      catch Error
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end      
    end
    
    function isok = saveDbSettings(me)
      isok = false;
      dbs_ = table(fieldnames(me.dbsettings),struct2cell(me.dbsettings),'VariableNames',{'Name','Value'});
      dbs_ = dbs_(2:end,:);
      try 
        writetable(dbs_, me.excelfile, 'Sheet', 'Settings', 'WriteMode', 'overwritesheet', 'UseExcel', me.has_excel);
        isok = true;
      catch Error
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end      
    end
    
    function backupDb(me, histnote)
      if ~me.is_valid || me.readonly, return; end   
      % make a copy current dbfile file
      [~, dbfn, dbext] = fileparts(me.excelfile);
      dbrx = me.dbsettings.HistoryFolder;
      if ~exist(dbrx,'dir')
        mkdir(dbrx);
      end
      rxfilename = [dbfn,'_D',datestr(now(),'yyyymmdd_HHMMSS'),dbext];
      copyfile(me.excelfile,fullfile(dbrx,rxfilename));     
      
      % FIXME: prune old files

      % save history note
      if isempty(me.dbhistory)
        me.dbhistory              = table();
        me.dbhistory.Date         = datetime('now');
        me.dbhistory.BackupFile   = {rxfilename};
        me.dbhistory.Modification = {histnote};
      else
        warning off
        me.dbhistory.Date(end+1)       = datetime('now');
        me.dbhistory.BackupFile{end}   = rxfilename;
        me.dbhistory.Modification{end} = histnote;
        warning on
      end
      writetable(me.dbhistory, me.excelfile, 'Sheet', 'DBHistory', 'UseExcel', me.has_excel);
    end
    
    function is_ok = setRacineScore(me, szid, rs)
      is_ok = false;
      if ~me.is_valid || me.readonly, return; end      

      me.loadDb('Seizures');   % check against a fresh copy
      
      szidx = me.szdb.SeizureID == szid;
      me.szdb.SeizureID.RacineScore(szidx)  = rs;
      me.szdb.SeizureID.ModifiedDate(szidx) = datetime('now');
      me.saveSzDb(sprintf('Seizures: %s',szid)); 
      
      is_ok = true;      
    end
    
    function Mdat = getMouseSummary_StimEpochs(me, Mdat)
      
      nExp     = height(Mdat.rec);      
      hasKA    = any(contains(Mdat.rec.StimProtocol,'KA'));
      
      maxepoch = max([1; abs(Mdat.rec.nEpochs)]);
      minepoch = min([1-hasKA; Mdat.szdb.Epoch]);
      nEpochs  = maxepoch-minepoch+1;
      szid     = strings(nExp,nEpochs);
      rsmatrix = nan(nExp,nEpochs);
      sztype   = strings(nExp,nEpochs);
      endtype  = strings(nExp,nEpochs);
      scorer   = strings(nExp,nEpochs);
      scored   = true(nExp,nEpochs);      
      eptype   = strings(nExp,nEpochs);
      valid_epochs = false(nExp,nEpochs);
      szcount.oad  = nan(nExp,nEpochs);
      szcount.obs  = nan(nExp,nEpochs);
      szcount.kaz  = nan(nExp,1);
      timing.onset = nan(nExp,nEpochs);
      timing.parox = nan(nExp,nEpochs);
      timing.behav = nan(nExp,nEpochs);
      timing.end   = nan(nExp,nEpochs);
      
      for ii = 1:nExp
        idx    = Mdat.szdb.EXPID == Mdat.rec.EXPID(ii);
        szdb   = Mdat.szdb(idx,:);
        epochs = szdb.Epoch;
        rscore = szdb.RacineScore;
        emask  = epochs >= 0;        
        szdb_  = szdb(emask,:); 
        if isempty(szdb_), continue; end        

        % Epoch Summary Table
        ep_    = szdb_.Epoch;
        szid    (ii,ep_-minepoch+1) = szdb_.SeizureID;
        rsmatrix(ii,ep_-minepoch+1) = szdb_.RacineScore;
        sztype  (ii,ep_-minepoch+1) = szdb_.SzOnsetType;
        endtype (ii,ep_-minepoch+1) = szdb_.SzEndType;
        scored  (ii,ep_-minepoch+1) = szdb_.Scored;
        scorer  (ii,ep_-minepoch+1) = szdb_.Scorer;
        
        timing.onset(ii,ep_-minepoch+1) = szdb_.DivergentPoint__sec    - szdb_.EpochStart__sec;
        timing.parox(ii,ep_-minepoch+1) = szdb_.ParoxysmalStart__sec   - szdb_.EpochStart__sec;
        timing.behav(ii,ep_-minepoch+1) = szdb_.BehaviorStart__sec     - szdb_.EpochStart__sec;
        timing.end  (ii,ep_-minepoch+1) = szdb_.EndTime__sec           - szdb_.EpochStart__sec;
        
        epidx = me.epochdb.EXPID == Mdat.rec.EXPID(ii);
        if any(epidx)
          eplst = 1:Mdat.rec.nEpochs(ii);
          FF    = arrayfun(@(x) ['RespEp',num2str(x)], eplst, 'UniformOutput', false);
          eptype(ii,eplst-minepoch+1) = me.epochdb{epidx,FF};
        end
        
        if contains(Mdat.rec.StimProtocol(ii),'KA')
          szcount.kaz(ii) = sum(idx);
        elseif ~startsWith(Mdat.rec.StimProtocol(ii),'Step')
          if Mdat.rec.nEpochs(ii) > 0
            szcount.oad(ii,:) = hist(epochs,minepoch:maxepoch);
            szcount.obs(ii,:) = hist(epochs(rscore>0),minepoch:maxepoch);
            valid_epochs(ii,1:(Mdat.rec.nEpochs(ii)-minepoch+1)) = true;
          end
        end
      end
      szcount.oad(~valid_epochs) = nan;
      szcount.obs(~valid_epochs) = nan;
      
      eptable = table();
      expdate = dateshift(Mdat.rec.ExperimentDate,'start','day');
      injdate = dateshift(datetime(Mdat.mouseinfo.InjectionDate),'start','day');
      eptable.EXPID = Mdat.rec.EXPID;
      eptable.Day   = days(expdate - injdate);    
      eptable.ExpProtocol = Mdat.rec.ExpProtocol;
      eptable.StimProtocol = Mdat.rec.StimProtocol;
      eptable.Date  = expdate;
      eptable.SzKA  = szcount.kaz;
      eptable.oAD   = nansum(szcount.oad,2);
      eptable.oBS   = nansum(szcount.obs,2);
      eptable.oAD(~valid_epochs(:,1)) = nan;
      eptable.oBS(~valid_epochs(:,1)) = nan;
      
      epstr = arrayfun(@(x) ['Ep',num2str(x)], minepoch:maxepoch, 'UniformOutput', false);
      eptable.SeizureID   = array2table(szid,         'VariableNames', epstr);
      eptable.Seizures    = array2table(szcount.oad,  'VariableNames', epstr);
      eptable.BSeizures   = array2table(szcount.obs,  'VariableNames', epstr);
      eptable.RacineScore = array2table(rsmatrix,     'VariableNames', epstr);
      eptable.SzOnsetType = array2table(sztype,       'VariableNames', epstr);
      eptable.SzEndType   = array2table(endtype,      'VariableNames', epstr);
      eptable.EpochResp   = array2table(eptype,       'VariableNames', epstr);
      eptable.Scored      = array2table(scored,       'VariableNames', epstr);
      eptable.Scorer      = array2table(scorer,       'VariableNames', epstr);
      eptable.OnsetTimes  = array2table(timing.onset, 'VariableNames', epstr);      
      eptable.ParoxTimes  = array2table(timing.parox, 'VariableNames', epstr);      
      eptable.BehavTimes  = array2table(timing.behav, 'VariableNames', epstr);      
      eptable.EndTimes    = array2table(timing.end,   'VariableNames', epstr);      
      eptable.ValidEpochs = array2table(valid_epochs, 'VariableNames', epstr);
      eptable.Notes = Mdat.rec.ExpNotes;      
      
      % KA hack
      validSzKA = ~isnan(eptable.SzKA);
      if any(validSzKA)
        eptable.Seizures.Ep0(validSzKA) = nansum([eptable.Seizures.Ep0(validSzKA), eptable.SzKA(validSzKA)]);
      end
      
      Mdat.eptable  = eptable;
      Mdat.eptype   = "StimEpoch";
            
    end
    
    function Mdat = getMouseSummary_TimeBase(me, Mdat)
      
      nExp = height(Mdat.rec);
      
      % Creat time base
      Mdat.szdb.THour(:) = floor(Mdat.szdb.DivergentPoint__sec / 3600);
      for ii = 1:nExp
        idx = Mdat.szdb.EXPID == Mdat.rec.EXPID(ii);
        if any(idx)
          maxOnset = max(Mdat.szdb.THour(idx));
          Mdat.rec.RecordingDuration__hrs(ii) = max(maxOnset,Mdat.rec.RecordingDuration__hrs(ii));
        end
        Mdat.rec.nHours(ii) = ceil(Mdat.rec.RecordingDuration__hrs(ii));
      end
      
      maxhour  = max(Mdat.rec.nHours);
      szid     = strings(nExp,maxhour+1);
      rsmatrix = nan(nExp,maxhour+1);
      sztype   = strings(nExp,maxhour+1);
      endtype  = strings(nExp,maxhour+1);
      scored   = true(nExp,maxhour+1);
      scorer   = strings(nExp,maxhour+1);
      valid_epochs = false(nExp,maxhour+1);
      szcount.kad  = nan(nExp,maxhour+1);
      szcount.kbs  = nan(nExp,maxhour+1);      
      timing.onset = nan(nExp,maxhour+1);
      timing.parox = nan(nExp,maxhour+1);
      timing.behav = nan(nExp,maxhour+1);
      timing.end   = nan(nExp,maxhour+1);
      
      for ii = 1:nExp
        idx = Mdat.szdb.EXPID == Mdat.rec.EXPID(ii);
        szdb_  = Mdat.szdb(idx,:);
        ephour = szdb_.THour;
        rscore = szdb_.RacineScore;        
        szcount.kad(ii,:) = hist(ephour,0:maxhour);
        szcount.kbs(ii,:) = hist(ephour(rscore>0),0:maxhour);
        szid    (ii,ephour+1) = szdb_.SeizureID;
        rsmatrix(ii,ephour+1) = rscore;
        sztype  (ii,ephour+1) = szdb_.SzOnsetType;
        endtype (ii,ephour+1) = szdb_.SzEndType;
        scored  (ii,ephour+1) = szdb_.Scored;
        scorer  (ii,ephour+1) = szdb_.Scorer;
        valid_epochs(ii,1:Mdat.rec.nHours(ii)) = true;
        
        timing.onset(ii,ephour+1) = 0;
        timing.parox(ii,ephour+1) = szdb_.ParoxysmalStart__sec   - szdb_.DivergentPoint__sec;
        timing.behav(ii,ephour+1) = szdb_.BehaviorStart__sec     - szdb_.DivergentPoint__sec;
        timing.end  (ii,ephour+1) = szdb_.EndTime__sec           - szdb_.DivergentPoint__sec;
        
      end
      szcount.kad(~valid_epochs) = nan;
      szcount.kbs(~valid_epochs) = nan;
      
      eptable = table();
      expdate = dateshift(Mdat.rec.ExperimentDate,'start','day');
      eptable.EXPID = Mdat.rec.EXPID;
      eptable.Date  = expdate;
      eptable.ExpProtocol = Mdat.rec.ExpProtocol;
      eptable.StimProtocol = Mdat.rec.StimProtocol;
      eptable.SzAD  = nansum(szcount.kad,2);
      eptable.SzBS  = nansum(szcount.kbs,2);

      if ~isempty(Mdat.mouseinfo.InjectionDate) && Mdat.mouseinfo.InjectionDate ~= ""
         injdate = dateshift(Mdat.mouseinfo.InjectionDate,'start','day');
         eptable.Day   = days(expdate - injdate);    
      else
         eptable.Day   = NaT;
      end
      
      epstr = arrayfun(@(x) ['Hr',num2str(x)], 0:maxhour, 'UniformOutput', false);
      eptable.SeizureID   = array2table(szid,         'VariableNames', epstr);
      eptable.Seizures    = array2table(szcount.kad,  'VariableNames', epstr);
      eptable.BSeizures   = array2table(szcount.kbs,  'VariableNames', epstr);
      eptable.RacineScore = array2table(rsmatrix,     'VariableNames', epstr);
      eptable.SzOnsetType = array2table(sztype,       'VariableNames', epstr);
      eptable.SzEndType   = array2table(endtype,      'VariableNames', epstr);
      eptable.Scored      = array2table(scored,       'VariableNames', epstr);
      eptable.Scorer      = array2table(scorer,       'VariableNames', epstr);
      eptable.OnsetTimes  = array2table(timing.onset, 'VariableNames', epstr);      
      eptable.ParoxTimes  = array2table(timing.parox, 'VariableNames', epstr);      
      eptable.BehavTimes  = array2table(timing.behav, 'VariableNames', epstr);      
      eptable.EndTimes    = array2table(timing.end,   'VariableNames', epstr);      
      eptable.ValidEpochs = array2table(valid_epochs, 'VariableNames', epstr);
      eptable.Notes = Mdat.rec.ExpNotes;      
      Mdat.eptable  = eptable;
      Mdat.eptype   = "RecordingTime";
            
    end
    
    function Mdat = getMouseSummary_TimeOfDay(me, Mdat)
      
      HOUR24   = 24;
      nExp     = height(Mdat.rec);     
      szid     = strings(nExp,HOUR24);
      rsmatrix = nan(nExp,HOUR24);
      sztype   = strings(nExp,HOUR24);
      endtype  = strings(nExp,HOUR24);
      scored   = true(nExp,HOUR24);
      scorer   = strings(nExp,HOUR24);
      valid_epochs = false(nExp,HOUR24);
      szcount.kad  = nan(nExp,HOUR24);
      szcount.kbs  = nan(nExp,HOUR24);      
      timing.onset = nan(nExp,HOUR24);
      timing.parox = nan(nExp,HOUR24);
      timing.behav = nan(nExp,HOUR24);
      timing.end   = nan(nExp,HOUR24);
      
      Mdat.szdb.THour(:) = hour(Mdat.szdb.SzOnsetDateTime);      
      for ii = 1:nExp
        idx = Mdat.szdb.EXPID == Mdat.rec.EXPID(ii);
        szdb_  = Mdat.szdb(idx,:);
        ephour = szdb_.THour;
        rscore = szdb_.RacineScore;        
        szcount.kad(ii,:) = histcounts(ephour,0:HOUR24);
        szcount.kbs(ii,:) = histcounts(ephour(rscore>0),0:HOUR24);
        szid    (ii,ephour+1) = szdb_.SeizureID;
        rsmatrix(ii,ephour+1) = rscore;
        sztype  (ii,ephour+1) = szdb_.SzOnsetType;
        endtype (ii,ephour+1) = szdb_.SzEndType;
        scored  (ii,ephour+1) = szdb_.Scored;
        scorer  (ii,ephour+1) = szdb_.Scorer;
        
        h24 = hour(Mdat.rec.ExperimentDate(ii)) + (0:ceil(Mdat.rec.RecordingDuration__hrs(ii)));
        h24 = unique(mod(h24,24));        
        valid_epochs(ii,h24+1) = true;
        
        timing.onset(ii,ephour+1) = 0;
        timing.parox(ii,ephour+1) = szdb_.ParoxysmalStart__sec   - szdb_.DivergentPoint__sec;
        timing.behav(ii,ephour+1) = szdb_.BehaviorStart__sec     - szdb_.DivergentPoint__sec;
        timing.end  (ii,ephour+1) = szdb_.EndTime__sec           - szdb_.DivergentPoint__sec;
        
      end
      szcount.kad(~valid_epochs) = nan;
      szcount.kbs(~valid_epochs) = nan;
      
      eptable = table();
      expdate = dateshift(Mdat.rec.ExperimentDate,'start','day');
      injdate = dateshift(datetime(Mdat.mouseinfo.InjectionDate),'start','day');
      eptable.EXPID = Mdat.rec.EXPID;
      eptable.Day   = days(expdate - injdate);    
      eptable.ExpProtocol = Mdat.rec.ExpProtocol;
      eptable.StimProtocol = Mdat.rec.StimProtocol;
      eptable.Date  = expdate;
      eptable.SzAD  = nansum(szcount.kad,2);
      eptable.SzBS  = nansum(szcount.kbs,2);
      
      epstr = arrayfun(@(x) sprintf('%02d:00',x), 0:(HOUR24-1), 'UniformOutput', false);
      eptable.SeizureID   = array2table(szid,         'VariableNames', epstr);
      eptable.Seizures    = array2table(szcount.kad,  'VariableNames', epstr);
      eptable.BSeizures   = array2table(szcount.kbs,  'VariableNames', epstr);
      eptable.RacineScore = array2table(rsmatrix,     'VariableNames', epstr);
      eptable.SzOnsetType = array2table(sztype,       'VariableNames', epstr);
      eptable.SzEndType   = array2table(endtype,      'VariableNames', epstr);
      eptable.Scored      = array2table(scored,       'VariableNames', epstr);
      eptable.Scorer      = array2table(scorer,       'VariableNames', epstr);
      eptable.OnsetTimes  = array2table(timing.onset, 'VariableNames', epstr);      
      eptable.ParoxTimes  = array2table(timing.parox, 'VariableNames', epstr);      
      eptable.BehavTimes  = array2table(timing.behav, 'VariableNames', epstr);      
      eptable.EndTimes    = array2table(timing.end,   'VariableNames', epstr);      
      eptable.ValidEpochs = array2table(valid_epochs, 'VariableNames', epstr);
      eptable.Notes = Mdat.rec.ExpNotes;      
      Mdat.eptable  = eptable;
      Mdat.eptype   = "TimeOfDay";
            
    end
    
    function expandRecSegments(me, maxsegs)
      if ~exist('maxsegs','var')
        maxsegs = max(me.recdb.nSegments);
      end
      segvars = arrayfun(@(x) sprintf('seg_%s_start__sec', char('a'+(x-1))), ...
                2:maxsegs, 'UniformOutput', false);
      newsegs = setdiff(segvars, me.recdb.Properties.VariableNames);
      me.recdb{:,newsegs} = 0;
    end
    
    function trimBackup(me)
      [~,filename] = fileparts(me.excelfile);
      fout = sunlab.szdb.trimdb(me.dbsettings.HistoryFolder, filename);
      if ~isempty(fout)
        fout
        fprintf('"%s" :: %d archival files trimmed.\n', me.excelfile, sum(fout.Deleted));
      end
    end    
    
  end
  
end
