classdef SunLabExcelDb < handle
  
  properties (Constant)    
    VERSION  = 'v3.7.12, 2024.5.13';
    TEMPLATE_DB sunlab.szdb.SunLabExcelDb = sunlab.szdb.SunLabExcelDb();
  
    WORKSHEETS = ["Settings",   "Mouse",   "Recordings", "Seizures", "ScoreBoard", "Epochs",  "DBHistory"];
    DBPROPS    = ["dbsettings", "mousedb", "recdb",       "szdb",    "scoreboard", "epochdb", "dbhistory"];
  end
  
  properties (SetAccess=protected)
    excelfile
    is_valid  logical = false;
    readonly  logical = true;

    dbsettings
    recdb
    epochdb
    szdb
    scoreboard
    mousedb
    dbhistory   

    mousemaster
    
%     coordb
%     surgerydb
%     implantdb
%     injectiondb
%     brainsitedb
%     codex
    
    grandsztable
    grandrectable
    grandmousetable
    
    README    
  end

  properties (Access=protected)
    template_check logical = true;
  end
  
  methods
    
    function me = SunLabExcelDb(excelfile, mode)
      
      % Empty input, load template
      if ~exist('excelfile','var')
        tmppath   = fileparts(mfilename('fullpath'));
        excelfile = fullfile(tmppath,'SunLabExcelDb_template.xlsx');
        mode      = "AS-IS";
      end
      
      me.excelfile = excelfile;
      if ~isfile(excelfile), return; end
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
        sheets = {'Settings','Mouse','Recordings','Epochs','Seizures','ScoreBoard','README'};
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
            case {'Epochs'}
              try
                me.epochdb  = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Epochs','TextType','string'),'UseExcel',false);
              catch
                me.epochdb  = me.TEMPLATE_DB.epochdb([],:);
              end
            case {'Seizures'}
              me.szdb       = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Seizures','TextType','string'),'UseExcel',false);
            case {'ScoreBoard'}
              me.scoreboard = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','ScoreBoard','TextType','string'),'UseExcel',false);
            case {'Settings'}
              me.dbsettings = readtable(me.excelfile,'Sheet','Settings','ReadRowNames',true,'UseExcel',false);
              me.dbsettings = rows2vars(me.dbsettings);
              me.dbsettings.Properties.VariableNames{1} = 'SettingName';
              me.dbsettings = table2struct(me.dbsettings);      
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
                     
        % review keys
        me.reviewKeys();
        
        % Fill in empty strings properly
        me.mousedb    = fillmissing(me.mousedb,   'constant',"",'DataVariables',@isstring);
        me.recdb      = fillmissing(me.recdb,     'constant',"",'DataVariables',@isstring);
        me.epochdb    = fillmissing(me.epochdb,   'constant',"",'DataVariables',@isstring);
        me.szdb       = fillmissing(me.szdb,      'constant',"",'DataVariables',@isstring);
        me.scoreboard = fillmissing(me.scoreboard,'constant',"",'DataVariables',@isstring);
        me.scoreboard.Tag = upper(me.scoreboard.Tag);

        % Set up row names
        me.mousedb.Properties.RowNames = me.mousedb.Mouse;
        me.recdb  .Properties.RowNames = me.recdb.EXPID;
        me.epochdb.Properties.RowNames = me.epochdb.EXPID;
        me.szdb   .Properties.RowNames = me.szdb.SeizureID;
        
        % Create combined tables for easy ccess 
        me.updateGrandTables();

        isok = true;
      catch Error
        Error.getReport()
      end
    end


    function dbchanged = align2template(me)
%       dbtables = {'mousedb', 'recdb',      'epochdb',    'szdb', 'coordb', 'scoreboard', 'dbhistory'};
%       wsnames  = {'Mouse',   'Recordings', 'Epochs', 'Seizures', 'Coords', 'ScoreBoard', 'DBHistory'};
      dbtables = {'recdb',      'epochdb',    'szdb', 'scoreboard', 'dbhistory'};
      wsnames  = {'Recordings', 'Epochs', 'Seizures', 'ScoreBoard', 'DBHistory'};
      dbchanged = false;

      if ~me.TEMPLATE_DB.is_valid, return; end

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
              me.(dbtables{tt}).(missing_vars{vv})(:) = me.TEMPLATE_DB.(dbtables{tt}).(missing_vars{vv});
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
      
    end
    
    function reviewKeys(me)
      szexp = unique(me.szdb.EXPID);        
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
      if ~isempty(recmouse)
        missing  = recmouse(~ismember(recmouse, me.mousedb.Mouse));
        if ~isempty(missing)
          warning off
          me.mousedb.Mouse(end+(1:numel(missing))) = missing;
          warning on
        end
      end
      
      % Add new mice to mousemaster
      if ~isempty(me.mousemaster)
        missing = me.mousedb.Mouse(~ismember(me.mousedb.Mouse, me.mousemaster.mousedb.Mouse));
        if ~isempty(missing)
          me.mousemaster.addMousePlaceholders(missing);
        end
      end
    end
    
    
    function [expid, standad_id] = findExpID(me, expdat)
      
      % Identify experiment ID
%       blkname = split(szdat.info.blockname,'-');
%       mouse   = szdat.info.mouse;
%       expdate = blkname{end-1};
%       exptime = blkname{end}(1:4);
%       expid   = string(sprintf('EXP_%s_D%s-%s', mouse, expdate, exptime));
      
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
      rec.TankPath  = extractAfter(tankpath, me.dbsettings.TDTSource);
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
      
      rec.ExpProtocol = protocol;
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
        rec.ExpProtocol = expcfg.ExpInfo.StimProtocol;
      else
        rec.ExpProtocol = expcfg.StimProtocol;
      end
      if isempty(rec.ExpProtocol)
        rec.ExpProtocol = '';  % make sure it's char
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
        if isfield('epocs',expcfg)
          pulse__ms = 1000*mean(expcfg.epocs.Pls_.offset - expcfg.epocs.Pls_.onset);
          power__V  = optoinfo.MeasuredPower__percent/10;
  %         if startsWith(expdat.info.Experiment, {'StepOpto','StepPhOpto'})
  %           power__V = 10;
  %         end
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
      
      % Merge newrec: We have variable segment information for each
      % experiment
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
      szrows.OnsetPatternStart__sec = sztimes(:);
      szrows.ParoxysmalStart__sec   = sztimes(:) + 1;
      szrows.BehaviorStart__sec     = sztimes(:) + 2;
      szrows.EndTime__sec           = sztimes(:) + 60;
      szrows.RacineScore            = -ones(size(sztimes));
      szrows.SzNotes                = repmat("-",numel(sztimes),1);
      szrows.SeizureType            = repmat("Unclassified",numel(sztimes),1);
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
    
    function [isok, output] = addSeizures(me, sztimes, expdat, epresp)

      output = [];
      isok  = false;
      if ~me.is_valid || me.readonly || isempty(expdat), return; end
      
      % Create new exp or overwrite (refresh) exp data if already exist
      output.expid = me.addExperiments(expdat, true, false);
      if isempty(output.expid) || ismissing(output.expid), return; end          
      
      % Add Epoch response
      if exist('epresp','var') && ~isempty(epresp)
        output.isok_addEpochResponse = me.addEpochResponse(output.expid, epresp, false);
        if ~output.isok_addEpochResponse, return; end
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
        sztable.OnsetPatternStart__sec = sztimes(:,1);
      else
        sztable = sztimes;
      end      
      
      % Identify existing seizures
      if ismember('SeizureID',sztable.Properties.VariableNames)
        sztable.oldsz = ismember(sztable.SeizureID, me.szdb.SeizureID);
        sztable.SeizureID(~sztable.oldsz) = "";
      else
        expsz = me.szdb(me.szdb.EXPID == output.expid,:); 
        [oldsz, szidx] = ismember(sztimes(:,1), expsz.OnsetPatternStart__sec); 
        sztable.oldsz  = oldsz;
        sztable.SeizureID(:) = "";
        sztable.SeizureID(oldsz) = expsz.SeizureID(szidx(oldsz));
      end      
      output.szid_existing = sztable.SeizureID(sztable.oldsz);
      
      % Update old records
      if any(sztable.oldsz)
        UPDATE_FIELDS = {'Epoch','EpochStart__sec','StimEnd__sec','MATSeg'};
        oldsz = me.buildSzDbRows(sztable.OnsetPatternStart__sec(sztable.oldsz), output.expid, expdat);
        updateF = intersect(oldsz.Properties.VariableNames, UPDATE_FIELDS);
        if ~isempty(updateF)
          me.szdb(output.szid_existing,updateF) = oldsz(:,updateF);
        end
      end
      
      % Create new records
      if any(~sztable.oldsz)
        newsz = me.buildSzDbRows(sztable.OnsetPatternStart__sec(~sztable.oldsz), output.expid, expdat);
        sztable.SeizureID(~sztable.oldsz) = newsz.SeizureID;
        output.szid_new = newsz.SeizureID;
        % Add seizures seizure able
        if ~isempty(newsz)
          me.loadDb('Seizures');
          vars = intersect(me.szdb.Properties.VariableNames, newsz.Properties.VariableNames);
          warning off
          me.szdb(end+(1:height(newsz)),vars) = newsz(:,vars);
          me.szdb.Properties.RowNames = me.szdb.SeizureID;
          warning on
        end
      end

      % Process Racine Score input
      if ismember('RacineScore',sztable.Properties.VariableNames)
        sztable.Tag = sztable.Scorer;
        sztable.ModifiedDate(:) = datetime();
        
        % Update seizures with changed Racine scores
        changedRS = sztable.RacineScore ~= me.szdb.RacineScore(sztable.SeizureID); 
        hasScorer = sztable.Tag ~= "";
        if any(changedRS & hasScorer) % scoreboard update
          output.isok_addScores = me.addScores(sztable(changedRS & hasScorer,:), false);        
        end
        me.szdb(sztable.SeizureID(changedRS),{'RacineScore','ModifiedDate','Scorer'}) = ...
          sztable(changedRS,{'RacineScore','ModifiedDate','Scorer'});        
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
        szmask = szlist.OnsetPatternStart__sec >= trange(1) & ...
                 szlist.OnsetPatternStart__sec <= trange(2);
        szlist = szlist(szmask,:);
      end
    end
    
    
    function [szdat, szfile, updates, score_mismatch] = loadSeizure(me, szid, refreshdb)
      % Load seizure file specified by szid
      % Update db with info in seizure file
      % Warn if _DBTABLE scoreboard is different to _DBFILE scoreboard
      
      szdat  = [];
      szfile = [];
      updates = false;
      score_mismatch = false;
      if ~me.is_valid, return; end
                       
      % Look for seizure file
      szfile  = fullfile(me.dbsettings.SzDbFolder, [char(szid),'.mat']);
      szfinfo = dir(szfile);
      if isempty(szfinfo), return; end

      % Load seizure file
      szdat = load(szfile);
      szdat.cfg.filemoddatenum = szfinfo(1).datenum;
      if ~isfield(szdat,'SeizureID'), szdat = []; return; end
      if ~strcmp(szdat.SeizureID, szid)  % check
        % Hack to fix OP7xx problems
%         if strcmp(strrep(szdat.SeizureID,'OP7','OP27'),szid)
          szdat.SeizureID = szid;
          szdat.Mouse     = me.grandsztable.Mouse(szid);
%         else
%           szdat = [];
%           return;
%         end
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
          szdat.ExpProtocol = szdat.StimMode;
        end
      elseif ~isfield(szdat,'ExpProtocol')
        szdat.ExpProtocol = "";
      end
        
      if isempty(szdat.SeizureType) && szdat.SeizureType == ""
        szdat.SeizureType = "Unclassified";
      else
        szdat.SeizureType = string(szdat.SeizureType);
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
      [szdat, updates] = me.updateSzDat(szdat, refreshdb);
%       [szdat, score_mismatch] = me.setScoreBoard(szdat);
%       dbchanged  = dbchanged  || dbchanged2;
%       matchanged = matchanged || matchanged2;
      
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
      me.grandsztable(me.grandsztable.SeizureID == szid,:) = [];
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
      blkpath(recmask) = fullfile(me.dbsettings.TDTSource, rec_.TankPath, rec_.TDTFolder);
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
      savepath(recmask) = fullfile(me.dbsettings.TDTSource, rec_.TankPath, rec_.TDTFolder, eeggo);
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
      blkpath(szmask) = fullfile(me.dbsettings.TDTSource, sz_.TankPath, sz_.TDTFolder);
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
      matroot_ = fullfile(me.dbsettings.TDTSource, rec_.TankPath, rec_.TDTFolder, rec_.MATFile);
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
      blkpath = strings(numel(szmask),1);
      nomat   = sz_.MATFile == "";
      blkpath_ = fullfile(me.dbsettings.TDTSource, sz_.TankPath, sz_.TDTFolder, sz_.MATFile + sz_.MATSeg);
      blkpath_(nomat) = "";
      blkpath(szmask) = blkpath_;
    end
    
    function vidfiles = getSeizureVidFiles(me, szid)
%       vidfiles = dir(fullfile(me.dbsettings.SzDbFolder,[char(szid),'*.mp4']));
%       vidfiles = arrayfun(@(x) fullfile(x.folder,x.name), vidfiles, 'UniformOutput', false);
      
      % Use original videos:
      sz_ = me.grandsztable(me.grandsztable.SeizureID == szid,:);
      if isempty(sz_), vidfiles = []; return; end
      
      blkdir   = fullfile(me.dbsettings.TDTSource, sz_.TankPath, sz_.TDTFolder);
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
      
      % Scoreboard update
      SCORE_FIELDS = {'OnsetPatternStart__sec','ParoxysmalStart__sec','BehavioralStart__sec','EndTime__sec'};
      scFF   = intersect(szinfo.Properties.VariableNames,SCORE_FIELDS);
      scored = selsz.Scored;     
      if ~isempty(scFF)
        scored = scored | any(selsz{:,scFF} ~= szinfo{:,scFF}, 2);
        selsz.Scored = scored;
      end
      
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
    
    function [szdat, updated] = updateSzDat(me, szdat, refreshdb, backup_on_save)
      % Sync up SzDat with DB values
      %   - DB values overwrite szdat file values
      %   - Except if szdat file has new Tag indicating new scores

      if ~exist('refreshdb','var')
        refreshdb = true;
      end
      
      if ~exist('backup_on_save','var')
        backup_on_save = true;
      end
      
      updated = struct();
      updated.mat  = false;
      updated.scoreboard = false;
%       scorechanged = false;
      
      if ~me.is_valid || isempty(szdat), return; end
      
      % Check against a fresh DB copy
      %   - Copy extra DB fields to seziure file
      %   - Update DB fields found in seizure file (except for scoreboard fields)
      if refreshdb
        me.loadDb('Seizures');  
      end
      scFF = me.scoreboard.Properties.VariableNames;
      dbFF = me.szdb.Properties.VariableNames;
      szFF = szdat.Properties.VariableNames;
      if ~ismember('SeizureID',szFF), return; end
      
      szidx = ismember(me.szdb.SeizureID, szdat.SeizureID);
      if isempty(szidx), return; end
      % FIXME: deal with missing seizure
            
      % Add to seizure file extra DB fields
      inDB_notSZ = setdiff(dbFF,szFF);
      selsz = me.szdb(szidx,:);
      szdat = [szdat, selsz(:,inDB_notSZ)];
      
      % Update seizure file with DB values
      szdat_ = table2cell(szdat(:,dbFF));
      selsz_ = table2cell(selsz(:,dbFF));
      sync_check    = cellfun(@(x,y) x==y || (isblank(x) && isblank(y)), szdat_, selsz_);
      updated.mat   = ~all(sync_check(:));
      szdat(:,dbFF) = me.szdb(szidx,dbFF);

      % Add to scoreboard if szdat carries a different score tag
      %   otherwise, szdat scores are overriden by _DBTABLE scores
      try
        newscores = szdat.Tag ~= "_DBTABLE";
        szscores  = szdat(newscores,scFF);
        updated.scoreboard = any(newscores);
      end
                 
      % Create new scoreboard
      if isfieldT(szdat,'szviewerapp')
        szdat.szviewerapp.ScoreBoard = me.getScoreBoard(szdat.SeizureID);
      end
   
      if ~me.readonly && updated.scoreboard  
        me.updateScoreBoard(szscores, backup_on_save);
      end     
      
      function yes = isblank(val)
        yes = ~isnumeric(val) && ~islogical(val) && (isempty(val) || ismissing(val) || val == "");
      end
      
    end
    
    function updateScoreBoard(me, scoreboard, backup_on_save)
      if ~me.is_valid || me.readonly, return; end      
      szid = unique(scoreboard.SeizureID);
      scoreboard = scoreboard(:,me.scoreboard.Properties.VariableNames);

      if ~exist('backup_on_save','var')
        backup_on_save = true;
      end
      
      % Replace all database scoreboard lines with the same szid
      me.loadDb('ScoreBoard');   % check against a fresh copy
      rows = ismember(me.scoreboard.SeizureID, szid);
      me.scoreboard(rows,:) = [];      
      scoreboard(scoreboard.Tag == "_DBTABLE",:) = [];
      scoreboard(scoreboard.Tag == "_SZFILE",:)  = [];
      me.scoreboard = [me.scoreboard; scoreboard];      
      
      % Save to disk
      histnote = sprintf('Scoreboard Update: %s', mat2str(szid));
      me.saveScoreBoard(histnote, backup_on_save);
      
%       try
%         me.backupDb(sprintf('Scoreboard Update: %s', mat2str(szid)));
%         scoreboard(scoreboard.Tag == "_DBTABLE",:) = [];
%         scoreboard(scoreboard.Tag == "_SZFILE",:)  = [];
%         me.scoreboard = [me.scoreboard; scoreboard];      
%         writetable(me.scoreboard, me.excelfile, 'Sheet', 'ScoreBoard', 'WriteMode', 'overwritesheet', 'UseExcel', true);
%       catch Error
%         Error.getReport()
%         warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
%       end 
    end
    
    function sb = getScoreBoard(me, szid)
      if ~me.is_valid, return; end
      sb = me.scoreboard(me.scoreboard.SeizureID == szid,:);
      
      % _DBTABLE entry
      szidx = find(me.szdb.SeizureID == szid);
      sb(sb.Tag == "_DBTABLE",:) = [];
      sb(sb.Tag == "",:)         = [];  % ignore badly formatted rows

      warning off
      FF = intersect(sb.Properties.VariableNames, me.szdb.Properties.VariableNames);
      sb.Tag(end+1) = "_DBTABLE";
      sb(end,FF)  = me.szdb(szidx,FF);
      warning on

      sb = sortrows(sb,'Tag');
      sb.Properties.RowNames = sb.Tag;
    end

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
    
    function isok = addScores(me, scores, backup)
      isok = false;
      if ~me.is_valid || me.readonly, return; end      
      if ~exist('backup','var')
        backup = true;
      end

      % Build update table
      sbFF    = intersect(me.scoreboard.Properties.VariableNames,scores.Properties.VariableNames);
      scores_ = me.scoreboard([],:);
      for ss = 1:height(scores)
        scmask = me.scoreboard.SeizureID == scores.SeizureID(ss) & me.scoreboard.Tag == scores.Tag(ss);
        if any(scmask)          
          score_old = me.scoreboard(scmask,:);
          score_old(:,sbFF) = scores(ss,sbFF);
          scores_ = [scores_; score_old];
        else
          warning off
          scores_(end+1,sbFF) = scores(ss,sbFF);
          warning on
        end
      end
      
      % Save scoreboard
      me.updateScoreBoard(scores_, backup);      
      isok = true;            
    end
    
    function [szdat, isok] = addSzDatScore(me, szdat, score, overwrite_sztable, backup)
      isok = false;
      if ~me.is_valid || me.readonly, return; end      
      if isstruct(score), score = table2struct(score); end
      if height(score) ~= 1, return; end
      if ~exist('backup','var')
        backup = true;
      end
      
      % Extract and delete existing score,
      % Merge new scores with existing (partial update: SeizureRype, RS)
      if any(szdat.szviewerapp.ScoreBoard.Tag == score.Tag)
        score_old = szdat.szviewerapp.ScoreBoard(score.Tag,:);
        sbFF = intersect(szdat.szviewerapp.ScoreBoard.Properties.VariableNames,score.Properties.VariableNames);
        score_old(:,sbFF) = [];
        score = [score, score_old];
        szdat.szviewerapp.ScoreBoard(score.Tag,:) = [];
      end
      
      % append new scores
      sbFF = intersect(szdat.szviewerapp.ScoreBoard.Properties.VariableNames,score.Properties.VariableNames);
      warning off
      szdat.szviewerapp.ScoreBoard(score.Tag,sbFF) = score(:,sbFF);
      szdat.szviewerapp.ScoreBoard.Properties.RowNames = szdat.szviewerapp.ScoreBoard.Tag;
      warning on
      
      % update sztable
      if exist('overwrite_sztable','var') && overwrite_sztable

        % Update db
        if any(ismember(score.Properties.VariableNames, ...
            {'OnsetPatternStart__sec','ParoxysmalStart__sec','BehaviorStart__sec','EndTime__sec'}))
          score.Scorer = score.Tag;
        end
        szid = me.updateSzDb(score, false); 
        if isempty(szid), return; end          
        score.Scored = me.szdb.Scored(szid);
        
        % Update szdat
        szdat.szviewerapp.ScoreBoard("_DBTABLE",sbFF) = score(:,sbFF);
        szdat.szviewerapp.ScoreBoard.Tag("_DBTABLE")  = "_DBTABLE";
        
        dbFF = intersect(szdat.Properties.VariableNames,score.Properties.VariableNames);
        szdat(:,dbFF) = [];
        score.Properties.RowNames = {};
        szdat = [szdat, score];
        szdat.Tag = "_DBTABLE";
                        
      end      

      % Save scoreboard
      szdat.szviewerapp.ScoreBoard = sortrows(szdat.szviewerapp.ScoreBoard, 'Tag');
      me.updateScoreBoard(szdat.szviewerapp.ScoreBoard, backup);
      
      % save szdat
      szfile  = fullfile(me.dbsettings.SzDbFolder, [char(szdat.SeizureID),'.mat']);
      sztable = table2struct(szdat);
      save(szfile,'-struct','sztable');
      szfinfo = dir(szfile);
      szdat.cfg.filemoddatenum = szfinfo(1).datenum;   
      isok = true;
    end

    function szdat = deleteScore(me, szdat, tag)
      if ~me.is_valid || me.readonly, return; end  
      tag = upper(tag);
      szfile = fullfile(me.dbsettings.SzDbFolder, [char(szdat.SeizureID),'.mat']);
      idx = ismember(szdat.szviewerapp.ScoreBoard.Tag, tag);
      szdat.szviewerapp.ScoreBoard(idx,:) = [];
      me.updateScoreBoard(szdat.szviewerapp.ScoreBoard);
      
      szstruct = table2struct(szdat);
      save(szfile,'-struct','szstruct');
      szfinfo = dir(szfile);
      szdat.cfg.filemoddatenum = szfinfo(1).datenum;      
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
      if ~exist('expcfg','var'), expcfg = []; end

      me.loadDb('Mouse');   % check against a fresh copy
      expidx = find(me.recdb.EXPID == expdat.EXPID);
      if isempty(expidx)
        expidx = height(me.recdb) + 1;
        warning off
        me.recdb.EXPID(expidx) = expdat.EXPID;
        me.recdb.Properties.RowNames = me.recdb.EXPID;
        warning on
      end
      if ~istable(expdat)
        expdat = struct2table(expdat);
      end
      
      % Update info from experiment config struct
      if ~isempty(expcfg)
        expdat = me.updateExpCfg(expdat, expcfg);
      end
      
      FF = intersect(me.recdb.Properties.VariableNames, expdat.Properties.VariableNames);
      me.recdb(expidx,FF) = expdat(:,FF);
%       exprow = me.recdb(expidx,:);
      
      % Save DB
      isok = me.saveRecDb(sprintf('Experiment Update: %s', expdat.EXPID));    
    end
    
    
    function Mdat = getMouseSummary(me, mouse, scoretag)

      Mdat.mouseinfo = me.grandmousetable(me.mousedb.Mouse == mouse,:);
      if isempty(Mdat.mouseinfo)
        Mdat.mouseinfo.Mouse = mouse;
      end
%       if isempty(me.coordb)
%         Mdat.coords = me.coordb;
%       else
%         Mdat.coords = me.coordb(me.coordb.Mouse == mouse,:);
%       end
      
      Mdat.rec  = me.recdb(me.recdb.Mouse == mouse,:);
      Mdat.szdb = me.grandsztable(me.grandsztable.Mouse == mouse,:);
      Mdat.rec  = sortrows(Mdat.rec, {'ExperimentDate','EXPID'});
      Mdat.szdb = sortrows(Mdat.szdb,{'ExperimentDate','SeizureID'});
            
      switch me.dbsettings.SummaryType
        case {'StimEpochs'}
          Mdat = me.getMouseSummary_StimEpochs(Mdat);
        case {'RecordingTime'}
          Mdat = me.getMouseSummary_TimeBase(Mdat);
        case {'TimeOfDay'}
          Mdat = me.getMouseSummary_TimeOfDay(Mdat);
      end
      
    end
  
    function [isok, mouserow] = updateMouse(me, Mdat)
      isok = false;
      mouserow = [];
      if ~me.is_valid || me.readonly, return; end
      if ~isfieldT(Mdat,'Mouse'), return; end
      if ~istable(Mdat)
        Mdat = struct2table(Mdat);
      end
      
      % Update MouseMaster
      isok = me.mousemaster.addMouse(Mdat);
      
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
        writetable(me.mousedb, me.excelfile, 'Sheet', 'Mouse', "WriteMode", "overwritesheet", 'UseExcel', true);
        me.updateGrandTables();
%         isok = true;
      catch Error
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
      gsum.rec_ = me.recdb(contains(me.recdb.ExpProtocol,cfg.stimmode),:);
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
          srcdir = dir(fullfile(srcroot,selsz.TankPath(ii),selsz.TDTFolder(ii),'matlab_eeggo*'));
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
        sztable.matseg(sztable.seg_b_start__sec > 0 & sztable.OnsetPatternStart__sec > sztable.seg_b_start__sec) = "b";
        sztable.matseg(sztable.seg_c_start__sec > 0 & sztable.OnsetPatternStart__sec > sztable.seg_c_start__sec) = "c";
      end
            
      % Process seizures
      srcdir = me.dbsettings.TDTSource;
      outdir = me.dbsettings.SzDbFolder;
      [grps, blks] = findgroups(sztable(:,{'TankPath','TDTFolder','Mouse','Bank','matseg'}));
      szcount = 0;
      newsz = cell(height(blks),1);
      for gg = 1:height(blks)
        try
          szcount = szcount + sum(grps==gg);
          
          sz_ = sztable(grps==gg,:);
          % FIXME: Lock files?
          newsz{gg} = protocol(fullfile(srcdir,blks.TankPath(gg),blks.TDTFolder(gg)), ...
            blks.Mouse(gg)+blks.Bank(gg),sz_,outdir);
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
      
      % Get latest copy
      me.loadDb({'Recordings','Epochs','Seizures','ScoreBoard'});
      
      % Replace Record entry
      fprintf('Renaming %s --> %s ...\n', oldid, newid);
      histnote = sprintf('updateEXPID: %s --> %s', oldid, newid);
      recrow = me.recdb.EXPID == oldid & me.recdb.TEVFile ~= "";
      if any(recrow)
        me.recdb.EXPID(recrow) = newid;
        me.recdb.Properties.RowNames{recrow} = char(newid);
        isok = me.saveRecDb(histnote, false);
        if ~isok
          err  = 'saveRecDb error';
          return
        end
      end
      
      % Repace Epoch Response table entry
      recrow = me.epochdb.EXPID == oldid;
      if any(recrow)
        me.epochdb.EXPID(recrow) = newid & me.recdb.TEVFile ~= "";
        me.epochdb.Properties.RowNames{recrow} = char(newid);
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
        sztime  = szdat.OnsetPatternStart__sec;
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
    
  end
  
  methods (Static)

    function expdat = loadExperiment(matF, varargin)
      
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
      
      if ~isfield(expdat,'time_ranges')
        expdat.time_ranges = [0; Inf];
      end

      if ~isfield(expdat.info,'mouse')  
        expdat.info.mouse = strtok(expdat.info.blockname,'-');
        expdat.info.bank  = '';
      elseif ~isfield(expdat.info,'bank')
        expdat.info.bank = '';
      end
      if any(expdat.info.mouse(1) == '0123456789')
        % give mouse prefix
        if contains(expdat.info.Experiment,'Opto')
          expdat.info.mouse = ['OP',expdat.info.mouse];
        elseif startsWith(expdat.info.Experiment,'Kindling')
          expdat.info.mouse = ['OP',expdat.info.mouse];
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
      if exist(expcfgfile,'file')
        expdat.expcfg_ini = sunlab.utils.ini2struct(expcfgfile);
      else
        expdat.expcfg_ini = [];
      end  
            
      % Look for notes file
      ntfile = fullfile(expdat.tdtfolder,'RecManager',[char(matroot),'.notes']);
      if isfile(ntfile)
        notes = readlines(ntfile);
        expdat.notes = notes{1};    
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
       
    function openVideo(tdtfolder, starttime, player)
      VLC_PLAYER = "C:\Program Files (x86)\VideoLAN\VLC\vlc.exe";
      POT_PLAYER = "C:\Program Files\DAUM\PotPlayer\PotPlayerMini64.exe";      
      
      if ~exist('starttime','var')
        starttime = 0;
      end
      
      if ~exist('player','var')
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
      avifiles = dir(fullfile(tdtfolder,'*.avi'));
      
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
        
    
  end
  
  
  methods (Access=protected)
    
    function updateGrandTables(me)
%       if ~me.is_valid, return; end

      msfields = setdiff(me.mousedb.Properties.VariableNames, me.mousemaster.mousedb.Properties.VariableNames);
      me.grandmousetable = [me.mousemaster.mousedb(me.mousedb.Mouse,:), me.mousedb(:,msfields)];      
      
      me.grandrectable = outerjoin(me.recdb, me.grandmousetable, 'Type','Left', 'Keys','Mouse', 'MergeKeys', true);
      me.grandrectable.Properties.RowNames = me.grandrectable.EXPID;
      me.grandrectable = me.grandrectable(me.recdb.EXPID,:);
      
      me.grandsztable  = outerjoin(me.szdb, me.grandrectable, 'Type','Left', 'Keys','EXPID', 'MergeKeys', true);
      me.grandsztable.Properties.RowNames = me.grandsztable.SeizureID;
      me.grandsztable = me.grandsztable(me.szdb.SeizureID,:);
      me.grandsztable.BLKPath = me.getSeizureBlockPath(me.grandsztable.SeizureID);
      me.grandsztable.MATSrc  = me.getSeizureMATSource(me.grandsztable.SeizureID);
      
      me.grandrectable.MATSrc = me.getRecMATSource(me.grandrectable.EXPID);      
      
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
        writetable(me.szdb, me.excelfile, 'Sheet', 'Seizures', "WriteMode", "overwritesheet", 'UseExcel', true);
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
        writetable(me.recdb, me.excelfile, 'Sheet', 'Recordings', "WriteMode", "overwritesheet", 'UseExcel', true);
        me.updateGrandTables();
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
        writetable(me.epochdb, me.excelfile, 'Sheet', 'Epochs', "WriteMode", "overwritesheet", 'UseExcel', true);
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
        writetable(me.scoreboard, me.excelfile, 'Sheet', 'ScoreBoard', 'WriteMode', 'overwritesheet', 'UseExcel', true);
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
      writetable(me.dbhistory, me.excelfile, 'Sheet', 'DBHistory', 'UseExcel', true);
    end
    
    function is_ok = setRacineScore(me, szid, rs)
      is_ok = false;
      if ~me.is_valid || me.read_only, return; end      

      me.loadDb('Seizures');   % check against a fresh copy
      
      szidx = me.szdb.SeizureID == szid;
      me.szdb.SeizureID.RacineScore(szidx)  = rs;
      me.szdb.SeizureID.ModifiedDate(szidx) = datetime('now');
      me.saveSzDb(sprintf('Seizures: %s',szid)); 
      
      is_ok = true;      
    end
    
%     function [szdat, score_mismatch] = setScoreBoard(me, szdat)
%       score_mismatch  = false;
%       if ~me.is_valid, return; end         
%       if isempty(szdat), return; end
%             
%       % Create new scoreboard
%       szid = szdat.SeizureID;
%       dbscoreboard = me.getScoreBoard(szid);
% %       if (isstruct(szdat) && ~isfield(szdat,'szviewerapp')) || ...
% %          (istable(szdat)  && ~ismember('szviewerapp', szdat.Properties.VariableNames))
% %         szdat.szviewerapp = struct();
% %         matchanged = true;
% %       end
% %       if ~isfield(szdat.szviewerapp,'ScoreBoard') || isempty(szdat.szviewerapp.ScoreBoard)
% %         szdat.szviewerapp.ScoreBoard = dbscoreboard;
% %         matchanged = true;
% %       end
%                   
%       % Legacy udpates
% %       if ~ismember('SeizureID',szdat.szviewerapp.ScoreBoard.Properties.VariableNames)
% %         szdat.szviewerapp.ScoreBoard.SeizureID(:) = string(szid);
% %         matchanged = true;
% %       end
% %       if ~ismember('ModifiedDate',szdat.szviewerapp.ScoreBoard.Properties.VariableNames)
% %         [idx1, idx2] = ismember(szdat.szviewerapp.ScoreBoard.Tag, dbscoreboard.Tag);
% %         szdat.szviewerapp.ScoreBoard.ModifiedDate(idx1) = dbscoreboard.ModifiedDate(idx2(idx1));
% %         matchanged = true;
% %       end
% %       if ~ismember('SzNotes',szdat.szviewerapp.ScoreBoard.Properties.VariableNames)
% %         szdat.szviewerapp.ScoreBoard.SzNotes(:) = "";
% %         matchanged = true;
% %       elseif ismember('Notes',szdat.szviewerapp.ScoreBoard.Properties.VariableNames)
% %         szdat.szviewerapp.ScoreBoard = renamevars(szdat.szviewerapp.ScoreBoard,'Notes','SzNotes');
% %       end
% %       if ~ismember('OnsetChan',szdat.szviewerapp.ScoreBoard.Properties.VariableNames)
% %         szdat.szviewerapp.ScoreBoard.OnsetChan(:) = 0;
% %         matchanged = true;
% %       end
% %       szdat.szviewerapp.ScoreBoard.Tag         = upper(string(szdat.szviewerapp.ScoreBoard.Tag));
% %       szdat.szviewerapp.ScoreBoard.SeizureType = string(szdat.szviewerapp.ScoreBoard.SeizureType);
% %       szdat.szviewerapp.ScoreBoard.SzNotes     = string(szdat.szviewerapp.ScoreBoard.SzNotes);
% 
%       % Merge db and mat scoreboards
%       % Create additional line for Szfile scores in scoreboard   
%       szfilescore = szdat(:,dbscoreboard.Properties.VariableNames);
%       scFF = setdiff(dbscoreboard.Properties.VariableNames, {'Tag','ModifiedDate'});
%       scDB = table2cell(dbscoreboard(dbscoreboard.Tag == "_DBTABLE", scFF));
%       scFile = table2cell(szfilescore(:, scFF));      
%       score_mismatch = ~all(cellfun(@eq, scDB, scFile));
% 
%       if score_mismatch
%         szfilescore.Tag = "_SZFILE";
%         szfiletag = dbscoreboard.Tag == "_SZFILE";
%         if any(szfiletag)
%           dbscoreboard(szfiletag, :) = szfilescore;
%         else
%           dbscoreboard = [dbscoreboard; szfilescore];
%         end
%       end
%       szdat.szviewerapp.ScoreBoard = dbscoreboard;
%       
% %       [dbscoreboard, dbchanged, matchanged2] = me.mergeScoreBoard(dbscoreboard, szdat.szviewerapp.ScoreBoard);
% %       szdat.szviewerapp.ScoreBoard = dbscoreboard;
% %       matchanged = matchanged || matchanged2;
%       
%       % FIXME: ignoring dbchanges until save is called explicitly
% %       if dbchanged
% %         me.updateScoreBoard(dbscoreboard);
% %       end
%       
%     end
    
%     function [sb1, sb1changed, sb2changed] = mergeScoreBoard(me, sb1, sb2)
%       sb1changed = false;
%       sb2changed = false;      
%       
%       % 1. Add extra SB1 lines into SB2
%       % 2. Add extra SB2 lines to SB1
%       % 3. Update SB1 with SB2 values
%       sb2    = sb2(:,sb1.Properties.VariableNames);
%       tags1  = sb1.Tag;
%       tags2  = sb2.Tag;
%       [~, eidx] = setdiff(tags1, tags2);
%       if ~isempty(eidx)
%         sb2 = [sb2; sb1(eidx,:)];
%         sb2changed = true;
%       end
%         
%       [~, eidx] = setdiff(tags2, tags1);
%       if ~isempty(eidx)
%         sb1 = [sb1; sb2(eidx,:)];
%         sb1changed = true;
%       end
%       
%       sb1 = sortrows(sb1, 'Tag');
%       sb2 = sortrows(sb2, 'Tag');
%       sbmismatch = false(size(sb1));
%      
%       for ww = 1:width(sb1)
%         sbmismatch(:,ww) = sb1{:,ww} ~= sb2{:,ww} & ~ismissing(sb2{:,ww});
%       end
%       sbmismatch = sum(sbmismatch, 2) > 0;
%       if any(sbmismatch)
%         sb1(sbmismatch,:) = sb2(sbmismatch,:);
%         sb1changed = true;
%       end
%     end
      

    function Mdat = getMouseSummary_StimEpochs(me, Mdat, scoretag)
      
      nExp = height(Mdat.rec);
      
      hasKA = any(contains(Mdat.rec.ExpProtocol,'KA'));
      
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
        idx = Mdat.szdb.EXPID == Mdat.rec.EXPID(ii);
        szdb   = Mdat.szdb(idx,:);
        epochs = szdb.Epoch;
        rscore = szdb.RacineScore;
        emask  = epochs >= 0;
        
        szdb_  = szdb(emask,:);        
        ep_    = szdb_.Epoch;        
        szid    (ii,ep_-minepoch+1) = szdb_.SeizureID;
        rsmatrix(ii,ep_-minepoch+1) = szdb_.RacineScore;
        sztype  (ii,ep_-minepoch+1) = szdb_.SeizureType;
        endtype (ii,ep_-minepoch+1) = szdb_.SzEndType;
        scored  (ii,ep_-minepoch+1) = szdb_.Scored;
        scorer  (ii,ep_-minepoch+1) = szdb_.Scorer;
        
        timing.onset(ii,ep_-minepoch+1) = szdb_.OnsetPatternStart__sec - szdb_.EpochStart__sec;
        timing.parox(ii,ep_-minepoch+1) = szdb_.ParoxysmalStart__sec   - szdb_.EpochStart__sec;
        timing.behav(ii,ep_-minepoch+1) = szdb_.BehaviorStart__sec     - szdb_.EpochStart__sec;
        timing.end  (ii,ep_-minepoch+1) = szdb_.EndTime__sec           - szdb_.EpochStart__sec;
        
        epidx = me.epochdb.EXPID == Mdat.rec.EXPID(ii);
        if any(epidx)
          eplst = 1:Mdat.rec.nEpochs(ii);
          FF    = arrayfun(@(x) ['RespEp',num2str(x)], eplst, 'UniformOutput', false);
          eptype(ii,eplst-minepoch+1) = me.epochdb{epidx,FF};
        end
        
        if contains(Mdat.rec.ExpProtocol(ii),'KA')
          szcount.kaz(ii) = sum(idx);
        elseif ~startsWith(Mdat.rec.ExpProtocol(ii),'Step')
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
      injdate = dateshift(Mdat.mouseinfo.InjectionDate,'start','day');
      eptable.EXPID = Mdat.rec.EXPID;
      eptable.Day   = days(expdate - injdate);    
      eptable.ExpProtocol = Mdat.rec.ExpProtocol;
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
      eptable.SeizureType = array2table(sztype,       'VariableNames', epstr);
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
    
    function Mdat = getMouseSummary_TimeBase(me, Mdat, scoretag)
      
      nExp = height(Mdat.rec);
      
      % Creat time base
      Mdat.szdb.THour(:) = floor(Mdat.szdb.OnsetPatternStart__sec / 3600);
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
        sztype  (ii,ephour+1) = szdb_.SeizureType;
        endtype (ii,ephour+1) = szdb_.SzEndType;
        scored  (ii,ephour+1) = szdb_.Scored;
        scorer  (ii,ephour+1) = szdb_.Scorer;
        valid_epochs(ii,1:Mdat.rec.nHours(ii)) = true;
        
        timing.onset(ii,ephour+1) = 0;
        timing.parox(ii,ephour+1) = szdb_.ParoxysmalStart__sec   - szdb_.OnsetPatternStart__sec;
        timing.behav(ii,ephour+1) = szdb_.BehaviorStart__sec     - szdb_.OnsetPatternStart__sec;
        timing.end  (ii,ephour+1) = szdb_.EndTime__sec           - szdb_.OnsetPatternStart__sec;
        
      end
      szcount.kad(~valid_epochs) = nan;
      szcount.kbs(~valid_epochs) = nan;
      
      eptable = table();
      expdate = dateshift(Mdat.rec.ExperimentDate,'start','day');
      injdate = dateshift(Mdat.mouseinfo.InjectionDate,'start','day');
      eptable.EXPID = Mdat.rec.EXPID;
      eptable.Day   = days(expdate - injdate);    
      eptable.ExpProtocol = Mdat.rec.ExpProtocol;
      eptable.Date  = expdate;
      eptable.SzAD  = nansum(szcount.kad,2);
      eptable.SzBS  = nansum(szcount.kbs,2);
      
      epstr = arrayfun(@(x) ['Hr',num2str(x)], 0:maxhour, 'UniformOutput', false);
      eptable.SeizureID   = array2table(szid,         'VariableNames', epstr);
      eptable.Seizures    = array2table(szcount.kad,  'VariableNames', epstr);
      eptable.BSeizures   = array2table(szcount.kbs,  'VariableNames', epstr);
      eptable.RacineScore = array2table(rsmatrix,     'VariableNames', epstr);
      eptable.SeizureType = array2table(sztype,       'VariableNames', epstr);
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
    
    function Mdat = getMouseSummary_TimeOfDay(me, Mdat, scoretag)
      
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
        sztype  (ii,ephour+1) = szdb_.SeizureType;
        endtype (ii,ephour+1) = szdb_.SzEndType;
        scored  (ii,ephour+1) = szdb_.Scored;
        scorer  (ii,ephour+1) = szdb_.Scorer;
        
        h24 = hour(Mdat.rec.ExperimentDate(ii)) + (0:ceil(Mdat.rec.RecordingDuration__hrs(ii)));
        h24 = unique(mod(h24,24));        
        valid_epochs(ii,h24+1) = true;
        
        timing.onset(ii,ephour+1) = 0;
        timing.parox(ii,ephour+1) = szdb_.ParoxysmalStart__sec   - szdb_.OnsetPatternStart__sec;
        timing.behav(ii,ephour+1) = szdb_.BehaviorStart__sec     - szdb_.OnsetPatternStart__sec;
        timing.end  (ii,ephour+1) = szdb_.EndTime__sec           - szdb_.OnsetPatternStart__sec;
        
      end
      szcount.kad(~valid_epochs) = nan;
      szcount.kbs(~valid_epochs) = nan;
      
      eptable = table();
      expdate = dateshift(Mdat.rec.ExperimentDate,'start','day');
      injdate = dateshift(Mdat.mouseinfo.InjectionDate,'start','day');
      eptable.EXPID = Mdat.rec.EXPID;
      eptable.Day   = days(expdate - injdate);    
      eptable.ExpProtocol = Mdat.rec.ExpProtocol;
      eptable.Date  = expdate;
      eptable.SzAD  = nansum(szcount.kad,2);
      eptable.SzBS  = nansum(szcount.kbs,2);
      
      epstr = arrayfun(@(x) sprintf('%02d:00',x), 0:(HOUR24-1), 'UniformOutput', false);
      eptable.SeizureID   = array2table(szid,         'VariableNames', epstr);
      eptable.Seizures    = array2table(szcount.kad,  'VariableNames', epstr);
      eptable.BSeizures   = array2table(szcount.kbs,  'VariableNames', epstr);
      eptable.RacineScore = array2table(rsmatrix,     'VariableNames', epstr);
      eptable.SeizureType = array2table(sztype,       'VariableNames', epstr);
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
    
    
  end
  
end