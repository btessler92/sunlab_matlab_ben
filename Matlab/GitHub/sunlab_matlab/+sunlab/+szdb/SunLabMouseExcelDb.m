classdef SunLabMouseExcelDb < handle
  
  properties (Constant)    
    VERSION  = 'v3.1.7, 2025.6.18';
    TEMPLATE_DB sunlab.szdb.SunLabMouseExcelDb = sunlab.szdb.SunLabMouseExcelDb();
    
    EMPTY_STRING = ["","-","<>","string"];
    
    WORKSHEETS = ["Settings",   "Mouse",   "Surgery",   "Coords", "Implant",   "Injection",   "BrainSites",  "Codex", "DBHistory"]
    DBPROPS    = ["dbsettings", "mousedb", "surgerydb", "coordb", "implantdb", "injectiondb", "brainsitedb", "codex", "dbhistory"]    
    
    IMPLANT_LABELS = ["Electrode1","Electrode2","Electrode3","Electrode4","Electrode5","Electrode6",...
              "Electrode7","Electrode8","Electrode9","Electrode10","Electrode11","Electrode12",...
              "FiberCannula1","FiberCannula2","FiberCannula3","FiberCannula4","FiberCannula5","FiberCannula6"]';
    IMPLANT_SITES  = ["E1_PresetSite","E2_PresetSite","E3_PresetSite","E4_PresetSite","E5_PresetSite","E6_PresetSite", ...
              "E7_PresetSite","E8_PresetSite","E9_PresetSite","E10_PresetSite","E11_PresetSite","E12_PresetSite", ...
              "FC1_PresetSite","FC2_PresetSite","FC3_PresetSite","FC4_PresetSite","FC5_PresetSite","FC6_PresetSite"]';
    IMPLANT_COLORS = ["E1_CableColor","E2_CableColor","E3_CableColor","E4_CableColor","E5_CableColor","E6_CableColor", ...
              "E7_CableColor","E8_CableColor","E9_CableColor","E10_CableColor","E11_CableColor","E12_CableColor",...
              "FC1_CableColor","FC2_CableColor","FC3_CableColor","FC4_CableColor","FC5_CableColor","FC6_CableColor"]';    
    INJ_LABELS = ["Stimulant","Stimulant2","Stimulant3","Stimulant4",...
                  "Photom_iCMK","Photom_iPV","Photom_cCMK","Photom_cPV"]';
    INJ_VOLUME = ["Stimulant_PresetVol__nL","Stimulant2_PresetVol__nL","Stimulant3_PresetVol__nL","Stimulant4_PresetVol__nL",...
                  "iCMK_PresetVol__nL","iPV_PresetVol__nL","cCMK_PresetVol__nL","cPV_PresetVol__nL"]';
    INJ_SITES  = ["Stimulant_PresetSite","Stimulant2_PresetSite","Stimulant3_PresetSite","Stimulant4_PresetSite",...
                  "iCMK_PresetSite","iPV_PresetSite","cCMK_PresetSite","cPV_PresetSite"]';
    
  end
  
  properties (SetAccess=protected)
    excelfile
    is_valid  logical = false;
    readonly  logical = true;
    has_excel logical = false;

    dbsettings
    mousedb
    coordb
    surgerydb
    implantdb
    injectiondb
    brainsitedb
    codex
    dbhistory   
    
    README    
  end

  properties (Access=protected)
    template_check logical = true;
  end
  
  methods
    
    function me = SunLabMouseExcelDb(excelfile, mode)
      
      % Empty input, load template
      if ~exist('excelfile','var')
        tmppath   = fileparts(mfilename('fullpath'));
        excelfile = fullfile(tmppath,'SunLabMouseExcelDb_template.xls');
        mode      = "AS-IS";
        try
          writetable(table(),excelfile,'Sheet','Test','UseExcel',true);
          me.has_excel = true;
        end    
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
        sheets = {'Settings','Mouse','Surgery','Coords','Implant','Injection','BrainSites','Codex','README'};
      elseif ~iscell(sheets)
        sheets = {sheets};
      end
      
      isok = false;
      try
        for ss = 1:numel(sheets)
          switch sheets{ss}
            case {'Mouse'}
              me.mousedb     = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Mouse','TextType','string'),'UseExcel',false);
            case {'Surgery'}
              me.surgerydb   = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Surgery','TextType','string'),'UseExcel',false);
            case {'Coords'}
              me.coordb      = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Coords','TextType','string'),'UseExcel',false);
            case {'Implant'}
              me.implantdb   = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Implant','TextType','string'),'UseExcel',false);
            case {'Injection'}
              me.injectiondb = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','Injection','TextType','string'),'UseExcel',false);
            case {'BrainSites'}
              me.brainsitedb = readtable(me.excelfile,detectImportOptions(me.excelfile,'Sheet','BrainSites','TextType','string'),'UseExcel',false);
            case {'Codex'}
              % readtable gets confused with numbers on PartNumber column
              opts = detectImportOptions(me.excelfile,'Sheet','Codex','TextType','string','DataRange','A2','VariableNamesRange','A1');
              opts = setvartype(opts,'PartNumber','string');
              me.codex       = readtable(me.excelfile,opts,'UseExcel',false); 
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
                E.getReport
                me.README = me.TEMPLATE_DB.README;
              end
          end
        end
        me.dbhistory = readtable(me.excelfile,'Sheet','DBHistory');
        
        % Check against template file
        if me.template_check
          dbchanged = me.align2template();
        end
                     
        % review database keys
        me.reviewKeys();
        
        % Fill in empty strings properly
        me.mousedb      = fillmissing(me.mousedb,     'constant',"",'DataVariables',@isstring);
        me.surgerydb    = fillmissing(me.surgerydb,   'constant',"",'DataVariables',@isstring);
        me.coordb       = fillmissing(me.coordb,      'constant',"",'DataVariables',@isstring);
        me.implantdb    = fillmissing(me.implantdb,   'constant',"",'DataVariables',@isstring);
        me.injectiondb  = fillmissing(me.injectiondb, 'constant',"",'DataVariables',@isstring);
        me.brainsitedb  = fillmissing(me.brainsitedb, 'constant',"",'DataVariables',@isstring);
        me.codex        = fillmissing(me.codex,       'constant',"",'DataVariables',@isstring);

        % Set up row names
        me.mousedb.Properties.RowNames     = me.mousedb.Mouse;
        me.surgerydb.Properties.RowNames   = me.surgerydb.SurgeryID;
        me.implantdb.Properties.RowNames   = me.implantdb.ImplantID;
        me.injectiondb.Properties.RowNames = me.injectiondb.InjComboID;
        me.brainsitedb.Properties.RowNames = me.brainsitedb.BrainSiteID;
        me.codex.Properties.RowNames       = me.codex.ItemCode;
                                        
        % Create combined tables for easy ccess 
%         me.updateGrandTables();

        isok = true;
      catch Error
        Error.getReport()
      end
    end

    function dbchanged = align2template(me)
      dbtables = ["mousedb", "surgerydb", "coordb", "implantdb", "injectiondb", "brainsitedb", "codex", "dbhistory"];
      wsnames  = ["Mouse",   "Surgery",   "Coords", "Implant",   "Injection",   "BrainSites",  "Codex", "DBHistory"];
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
              me.(dbtables{tt}).(missing_vars{vv})(:) = me.TEMPLATE_DB.(dbtables{tt}).(missing_vars{vv});
            end
            warning('New variable added to %s Worksheet: %s', wsnames{tt}, strjoin(missing_vars,', '));
            disp(' ');
            dbchanged = true;
          end
        end
        
        % % Change any datetime <= 1/1/1900 to NaT
        % dtmask = vartype('datetime');
        % dtvals = me.(dbtables{tt}){:,dtmask};
        % if ~isempty(dtvals)
        %   dtvals(dtvals <= datetime('1-Jan-1900')) = NaT;
        %   me.(dbtables{tt}){:,dtmask} = dtvals;
        % end
        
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

      % review surgeryid
      missing = setdiff(me.coordb.SurgeryID, me.surgerydb.SurgeryID);
      missing(ismissing(missing)) = [];
      missing(ismember(missing,me.EMPTY_STRING)) = [];
      if ~isempty(missing)
        warning off
        mouse  = extractBetween(missing,'SX_','_D');
        sdate  = extractAfter  (missing,'_D');
        sdate  = datetime(sdate,'inputformat','yyMMdd');
        idx    = height(me.surgerydb) + (1:numel(missing));
        me.surgerydb.SurgeryID  (idx) = missing;
        me.surgerydb.Mouse      (idx) = mouse;
        me.surgerydb.SurgeryDate(idx) = sdate;
        warning on
      end
            
      % review mouseid
      coordbMouse = setdiff(me.coordb.Mouse, [me.implantdb.ImplantID; me.injectiondb.InjComboID]);
      missing = setdiff([me.surgerydb.Mouse; coordbMouse(:)], me.mousedb.Mouse);
      missing(missing == "" | ismissing(missing)) = [];
      if ~isempty(missing)
        warning off
        me.mousedb.Mouse(end+(1:numel(missing))) = missing;
        warning on
      end
      
      % review implantid
      missing = setdiff(me.mousedb.ImplantType, me.implantdb.ImplantID);
      missing(ismissing(missing)) = [];
      missing(ismember(missing,me.EMPTY_STRING)) = [];
      if ~isempty(missing)
        warning off
        me.implantdb.ImplantID(end+(1:numel(missing))) = missing;
        warning on
      end
      
      % review injectionid
      missing = setdiff(me.mousedb.InjectionCombo, me.injectiondb.InjComboID);
      missing(ismissing(missing)) = [];
      missing(ismember(missing,me.EMPTY_STRING)) = [];
      if ~isempty(missing)
        warning off
        me.injectiondb.InjComboID(end+(1:numel(missing))) = missing;
        warning on
      end
      
      % review brainsite
      brainsites_fields = contains(me.implantdb.Properties.VariableNames,'PresetSite');
      brainsite1 = me.implantdb{:,brainsites_fields};
      brainsite1 = unique(brainsite1(:));
      brainsites_fields = contains(me.injectiondb.Properties.VariableNames,'PresetSite');
      brainsite2 = me.injectiondb{:,brainsites_fields};
      brainsite2 = unique(brainsite2(:));
      missing = setdiff([brainsite1; brainsite2; me.coordb.BrainSite], me.brainsitedb.BrainSiteID);
      missing(ismissing(missing)) = [];
      missing(ismember(missing,me.EMPTY_STRING)) = [];
      if ~isempty(missing)
        warning off
        me.brainsitedb.BrainSiteID(end+(1:numel(missing))) = missing;
        warning on
      end
      
      % review codex
      missing = setdiff(me.coordb.Component, me.codex.ItemCode);
      missing(ismissing(missing)) = [];
      missing(ismember(missing,me.EMPTY_STRING)) = [];
      if ~isempty(missing)
        warning off
        me.codex.ItemCode(end+(1:numel(missing))) = missing;
        warning on
      end
      
    end
    
    function mousedat = getMouse(me, mouse)
      if ismember(mouse, me.mousedb.Mouse)
        mousedat = me.mousedb(mouse,:);   
      else
        mousedat = me.mousedb([],:);   
      end
    end
    
    function implantdat = getImplant(me, implantid)

      if isempty(implantid), implantid = ""; end

      implantdat = struct();
      implantdat.ImplantID     = implantid;
      implantdat.inDatabase    = false;
      implantdat.nEEG          = 0;
      implantdat.nFiberCannula = 0;
      implantdat.Description   = "";
      implantdat.table         = table();
      implantdat.table.Label              = me.IMPLANT_LABELS;
      implantdat.table.ElectrodeNumber    = str2double(extractAfter(me.IMPLANT_LABELS,'Electrode'));
      implantdat.table.FiberCannulaNumber = str2double(extractAfter(me.IMPLANT_LABELS,'FiberCannula'));
      implantdat.table.CableColor(:)      = "";
      implantdat.table.BrainSite(:)       = "";
      implantdat.table.Component(:)       = "";
      
      if ~ismember(implantid, me.implantdb.ImplantID), return; end
      
      src = me.implantdb(implantid,:);
      src.FC1_CableColor = "";
      src.FC2_CableColor = "";
      src.FC3_CableColor = "";
      src.FC4_CableColor = "";
      src.FC5_CableColor = "";
      src.FC6_CableColor = "";

      implantdat.inDatabase    = true;
      implantdat.nEEG          = src.nEEG;
      implantdat.nFiberCannula = src.nFiberCannula;
      implantdat.Description   = src.Description;      
      implantdat.table.CableColor = src{:,me.IMPLANT_COLORS}';      
      implantdat.table.BrainSite  = src{:,me.IMPLANT_SITES}';
      implantdat.table.Component  = src{:,me.IMPLANT_LABELS}';      
    end
    
    function injdat = getInjections(me, injid)

      if isempty(injid), injid = ""; end

      injdat = struct();
      injdat.InjComboID  = injid;
      injdat.inDatabase  = false;
      injdat.nStimulant  = 0;
      injdat.Description = "";
      injdat.table       = table();
      injdat.table.Label = me.INJ_LABELS;
      injdat.table.StimulantNumber = str2double(extractAfter(me.INJ_LABELS,'Stimulant'));
      injdat.table.StimulantNumber(me.INJ_LABELS=="Stimulant") = 1;
      injdat.table.Volume__nL(:)   = nan;
      injdat.table.BrainSite(:)    = "";
      injdat.table.Content(:)      = "";

      if ~ismember(injid, me.injectiondb.InjComboID), return; end
      
      src = me.injectiondb(injid,:);
      injdat.inDatabase       = true;
      injdat.nStimulant       = src.nStimulant;
      injdat.Description      = src.Description;
      injdat.table.Volume__nL = src{:,me.INJ_VOLUME}';
      injdat.table.BrainSite  = src{:,me.INJ_SITES}';
      injdat.table.Content    = src{:,me.INJ_LABELS}';
      injdat.table.Volume__nL(isnan(injdat.table.Volume__nL)) = 0;
    end
    
    function coords = getMouseCoords(me, mouse, implant, injcombo)

      if ~ismember(mouse, me.mousedb.Mouse)
        if ~exist('implant','var'),  implant = "";  end
        if ~exist('injcombo','var'), injcombo = ""; end
        coord1 = me.getImplantDefaultCoords(implant);
        coord2 = me.getInjectionComboDefaultCoords(injcombo);      
        coords = [coord1; coord2];
        coords = me.sortCoords(coords);
        return;
      end
      
      % Default Coords
      if ~exist('implant','var')
        implant = me.mousedb.ImplantType(mouse);
      end      
      if ~exist('injcombo','var')
        injcombo = me.mousedb.InjectionCombo(mouse);
      end
      coord1 = me.getImplantDefaultCoords(implant);
      coord2 = me.getInjectionComboDefaultCoords(injcombo);      
      % coord1.src(:) = "implant";
      % coord2.src(:) = "injection";
      def_coords = [coord1; coord2];
      
      % Merge with mouse coords
      coords = me.coordb(me.coordb.Mouse == mouse,:);
      coords.Properties.RowNames = coords.CoordLabel;
      
      % if component and brainsite is blank, replace entire row with the default
      blank_comps   = coords.Component == "" & coords.BrainSite == "";
      common_labels = ismember(coords.CoordLabel, def_coords.CoordLabel);
      blank_labels  = coords.CoordLabel(common_labels & blank_comps);       
      cfields = def_coords.Properties.VariableNames;
      coords(blank_labels,cfields) = def_coords(blank_labels,cfields);

      % if component is blank, replace component
      blank_comps   = coords.Component == "";
      blank_labels  = coords.CoordLabel(common_labels & blank_comps);       
      coords.Component(blank_labels) = def_coords.Component(blank_labels);
      
      % Merge
      newcoords = setdiff(def_coords.CoordLabel, coords.CoordLabel);
      coords = [coords(:,2:end); def_coords(newcoords,:)];        

      % Customized sort order
      coords = me.sortCoords(coords);      
    end    
    
    function coords = getImplantDefaultCoords(me, implantid, original)

      % Injections list
      coords = me.getImplant(implantid);
      if coords.inDatabase
        valid_sites = ~ismember(coords.table.BrainSite, ["","-"]);
        coords = coords.table(valid_sites,:);
      elseif isempty(implantid) || implantid == ""
        coords = coords.table([],:);
      else
        coords = coords.table;
      end
      
      % Merge with default brain site coords
      coords = outerjoin(coords, me.brainsitedb, ...
        'Type', 'left', 'LeftKeys', 'BrainSite', 'RightKeys', 'BrainSiteID');
      cfields = me.coordb.Properties.VariableNames;
      
      % Align fields with Coord table
      cfields = setdiff(cfields,{'Mouse'},'stable');
      cfields_ = setdiff(cfields,coords.Properties.VariableNames,'stable');
      coords = outerjoin(coords, me.coordb([],:), ...
        'LeftKeys', 'Label', 'RightKeys', 'CoordLabel', 'MergeKeys', true, 'RightVariables',cfields_);
      coords = sortrows(coords,{'FiberCannulaNumber','ElectrodeNumber'});
      coords = renamevars(coords,'Label_CoordLabel','CoordLabel');
      coords = coords(:,cfields);
      coords = fillmissing(coords,'constant',"",'DataVariables',@isstring);
      coords.Properties.RowNames = coords.CoordLabel;

      if exist('original','var') && original, return; end
      if isempty(coords), return; end
      
      % Replace anything with default coords in table
      cmask = me.coordb.Mouse == implantid & ~isnan(me.coordb.AP__mm);
      if any(cmask)
        labels  = me.coordb.CoordLabel(cmask);
        cfields = setdiff(cfields,{'Mouse','Component','BrainSite'},'stable');
        coords(labels,cfields) = me.coordb(cmask,cfields);
      end
            
    end
    
    function coords = getInjectionComboDefaultCoords(me, injid, orginal)

      % Injections list
      coords = me.getInjections(injid);
      if coords.inDatabase
        valid_sites = ~ismember(coords.table.BrainSite, ["","-"]);
        coords = coords.table(valid_sites,:);
      elseif isempty(injid) || injid == ""
        coords = coords.table([],:);
      else
        coords = coords.table;
      end
      coords = renamevars(coords,'Content','Component');
      
      % Merge with default brain site coords
      coords = outerjoin(coords, me.brainsitedb, ...
        'Type', 'left', 'LeftKeys', 'BrainSite', 'RightKeys', 'BrainSiteID');
      
      % Align fields with Coord table
      cfields  = me.coordb.Properties.VariableNames;
      cfields  = setdiff(cfields,{'Mouse'},'stable');
      cfields_ = setdiff(cfields,coords.Properties.VariableNames,'stable');
      coords = outerjoin(coords, me.coordb([],:), ...
        'LeftKeys', 'Label', 'RightKeys', 'CoordLabel', 'MergeKeys', true, 'RightVariables', cfields_);
      coords = renamevars(coords,'Label_CoordLabel','CoordLabel');
      coords = coords(:,cfields);
      coords = fillmissing(coords,'constant',"",'DataVariables',@isstring);
      coords.Properties.RowNames = coords.CoordLabel;

      if exist('original','var') && original, return; end
      if isempty(coords), return; end
      
      % Replace anything with default coords in table
      cmask = me.coordb.Mouse == injid & ~isnan(me.coordb.AP__mm);
      if any(cmask)
        labels = me.coordb.CoordLabel(cmask);
        coords(labels,cfields) = me.coordb(cmask,cfields);
      end
            
    end

    function surgeries = getSurgery(me, mouse, selection)
      mmask = me.surgerydb.Mouse == mouse;
      if exist('selection','var')
        switch class(selection)
          case 'string'
            mmask = mmask & me.surgerydb.SurgeryID     == selection;
          case 'datetime'
            mmask = mmask & me.surgerydb.SurgeryDate   == selection;
          otherwise
            mmask = mmask & me.surgerydb.SurgeryNumber == selection;
        end
      end
      surgeries = me.surgerydb(mmask,:);
    end
    
    function lst = getComponentsList(me)
      implantC = me.implantdb  {:,me.IMPLANT_LABELS};
      injC     = me.injectiondb{:,me.INJ_LABELS};
      lst = unique([me.codex.ItemCode; implantC(:); injC(:)]);
    end

    function lst = getBrainSitesList(me)
      implantC = me.implantdb  {:,me.IMPLANT_SITES};
      injC     = me.injectiondb{:,me.INJ_SITES};
      lst = unique([me.brainsitedb.BrainSiteID; implantC(:); injC(:)]);
    end
        
    function addMousePlaceholders(me, mouselist)
      mouselist = string(mouselist);
      warning off
      me.mousedb.Mouse(end + (1:numel(mouselist))) = mouselist(:);
      me.mousedb = fillmissing(me.mousedb,'constant',"",'DataVariables',@isstring);
      me.mousedb.Properties.RowNames = me.mousedb.Mouse;
      warning on
    end

    function isok = addMouse(me, mousedat, addon)
      % Add surgery first (need surgery ID to coords, save worksheet)
      % Add mouse second (save worksheet, no backup)
      % Add cooords last to add stimulant entry into mouse db (save worksheet and backup)


      isok = false;
      if ~me.is_valid || me.readonly, return; end
      if ~exist('addon','var'), addon = struct(); end
      
      % Add mouse
      me.loadDb('Mouse');
      [mexist, midx] = ismember(mousedat.Mouse, me.mousedb.Mouse);
      if ~mexist
        midx = height(me.mousedb.Mouse) + 1;
        warning off
        me.mousedb.Mouse(midx) = mousedat.Mouse;
        me.mousedb.Properties.RowNames{midx} = char(mousedat.Mouse);
        warning on
      end
      
      mfields = intersect(mousedat.Properties.VariableNames, me.mousedb.Properties.VariableNames);
      me.mousedb(midx,mfields) = mousedat(:,mfields);
      
      % Surgery
      if isfield(addon,'surgery') && ~isempty(addon.surgery)
        surgerydat = addon.surgery;
        surgerydat.SurgeryID(:) = "";
        [isok, isok_coords, surgerydat] = me.addSurgery(mousedat.Mouse, surgerydat, false);
      else
        surgerydat = [];
      end

      if isfield(addon,'coords') && ~isempty(addon.coords)
        coords = addon.coords;
        if ~isempty(surgerydat)
          surgerydat.Properties.RowNames = addon.surgery.SurgeryID;
          coords.OldID     = coords.SurgeryID;
          smask = ismember(coords.OldID,addon.surgery.SurgeryID);
          coords.SurgeryID(smask)  = surgerydat.SurgeryID(coords.OldID(smask));
          coords.SurgeryID(~smask) = "";
        else
          coords.SurgeryID(:) = "";
        end
        me.addCoords(mousedat.Mouse, coords, false);
      end

      isok = me.saveDb('mousedb','Mouse',sprintf('addMouse: %s',mousedat.Mouse));      
    end


    function isok = renameMouse(me, oldname, newname)

      isok = false;
      if ~me.is_valid || me.readonly, return; end
      
      % Add mouse
      me.loadDb({'Mouse','Surgery','Coords'});
      
      % Update mouse ID
      % If newname already exist, use that instead, and delete any conflicts
      [mexist, midx] = ismember(oldname, me.mousedb.Mouse);
      if mexist
        mexist_new = ismember(newname, me.mousedb.Mouse);
        if mexist_new
          me.mousedb(midx,:) = [];
        else
          me.mousedb.Mouse(midx) = newname;
          me.mousedb.Properties.RowNames{midx} = char(newname);
        end
      end

      % Update Surgery ID
      sx = me.surgerydb.Mouse == oldname;
      me.surgerydb.Mouse(sx) = newname;
      
      old_sxid = "SX_" + oldname + "_";
      new_sxid = "SX_" + newname + "_";
      sx = find(startsWith(me.surgerydb.SurgeryID,old_sxid));
      new_sxid_ = new_sxid + extractAfter(me.surgerydb.SurgeryID(sx),old_sxid);
      new_sxid_exist = ismember(new_sxid_, me.surgerydb.SurgeryID);

      sx_update = sx(~new_sxid_exist);
      me.surgerydb.SurgeryID(sx_update)  = new_sxid_(~new_sxid_exist);
      me.surgerydb.Properties.RowNames(sx_update) = cellstr(new_sxid_(~new_sxid_exist));
      me.surgerydb(sx(new_sxid_exist),:) = [];
      
      % Update Coordinates ID
      coord = me.surgerydb.Mouse == oldname;
      me.coordb.Mouse(coord) = newname;

      coord = find(startsWith(me.coordb.SurgeryID,old_sxid));
      new_sxid_ = new_sxid + extractAfter(me.coordb.SurgeryID(coord),old_sxid);
      new_sxid_exist = ismember(new_sxid_, me.coordb.SurgeryID);

      coord_update = coord(~new_sxid_exist);      
      me.coordb.SurgeryID(coord_update)  = new_sxid_(~new_sxid_exist);
      me.coordb(coord(new_sxid_exist),:) = [];

      % Save db
      histnote = sprintf('renameMouse: %s -> %s', oldname, newname);
      try
        me.backupDb(histnote);
        writetable(me.mousedb,   me.excelfile, 'Sheet', 'Mouse',   "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        writetable(me.surgerydb, me.excelfile, 'Sheet', 'Surgery', "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        writetable(me.coordb,    me.excelfile, 'Sheet', 'Coord',   "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
        isok = true;
      catch Error
        Error.getReport()
        warndlg('Problem updating Excel DB file. The file may be opened elsewhere and locked from editting.','Warning')
      end 
      
    end


    function [isok, isok_coords, surgerydat] = addSurgery(me, mouse, surgerydat, backup)
      isok = false;
      isok_coords = false;
      if ~me.is_valid || me.readonly || isempty(mouse); return; end
      if ~exist('backup','var'), backup = true; end
      
      % Sort surgeries by date, update surgery number, surgery id
      surgerydat = sortrows(surgerydat,'SurgeryDate');
      surgerydat.SurgeryNumber = (1:height(surgerydat))';
      surgerydat.Mouse(:)      = string(mouse);
      surgerydat.OldID         = surgerydat.SurgeryID;
      surgerydat.SurgeryID     = "SX_" + surgerydat.Mouse + "_D" + datestr(surgerydat.SurgeryDate,"YYmmDD");
      surgerydat.Properties.RowNames = surgerydat.SurgeryID;
      
      % Replace changed Surgery ID
      savecoord = false;
      idchange = surgerydat.SurgeryID ~= surgerydat.OldID & surgerydat.OldID ~= "";
      if any(idchange)
        idswap = [surgerydat.OldID(idchange) surgerydat.SurgeryID(idchange)];
        [idmask, idx] = ismember(me.coordb.SurgeryID, idswap(:,1));
        if any(idmask)
          me.coordb.SurgeryID(idmask) = idswap(idx(idmask),2);
          savecoord = true;
        end
      end

      % Deleted surgery
      deletedid = me.coordb.SurgeryID(me.coordb.Mouse == string(mouse),:);
      deletedid = setdiff(deletedid, surgerydat.SurgeryID);
      if ~isempty(deletedid)
        me.coordb(ismember(me.coordb.SurgeryID,deletedid),:) = [];
        savecoord = true;        
      end
      
      if savecoord
          isok_coords = me.saveDb('coordb','Coords',sprintf('addSurgery(coords): %s',mouse),false);
      end
      
      % Replace all surgery from mouse
      me.loadDb('Surgery');
      me.surgerydb(me.surgerydb.Mouse == mouse,:) = [];
      me.surgerydb = [me.surgerydb; surgerydat(:,me.surgerydb.Properties.VariableNames)];
      isok = me.saveDb('surgerydb','Surgery',sprintf('addSurgery: %s',mouse),backup);
    end

    function [isok, isok_injdate] = addCoords(me, mouse, coordat, backup)
      isok = false;
      isok_injdate = false;
      if ~me.is_valid || me.readonly || isempty(mouse); return; end
      if ~exist('backup','var'), backup = true; end
      
      % Grab latest copy
      me.loadDb('Coords');
      
      % Delete all references to implant ID in coords table      
      mouse = string(mouse);
      me.coordb(me.coordb.Mouse == mouse,:) = [];

      % Replace coords with new defaults
      coordat.Mouse(:) = mouse;
      me.coordb = [me.coordb; coordat(:,me.coordb.Properties.VariableNames)];
      
      % Update injection date
      me.updateStimulant(mouse);
      if backup
          isok_injdate = me.saveDb('mousedb','Mouse',sprintf('AddCoords(injdate): %s',mouse), true);
      end
      isok = me.saveDb('coordb','Coords',sprintf('AddCoords: %s',mouse), backup);

    end
        
    function updateStimulant(me, mouse)
      STIMULANTS = ["vChR2","ChR2","ChRsm","ChRm","vKA","KA"];

      coordat = me.coordb(me.coordb.Mouse == mouse,:);
      if ismember("Stimulant", coordat.CoordLabel)
        stimsx = coordat.SurgeryID("Stimulant");
        if ~ismember(stimsx,["","-","string"]) && ismember(stimsx,me.surgerydb.SurgeryID)
          stimulant = coordat.Component("Stimulant");
          injdate = me.surgerydb.SurgeryDate(stimsx);
          me.mousedb.InjectionDate(mouse) = injdate;
          stim = STIMULANTS(arrayfun(@(x) contains(stimulant,x), STIMULANTS));
          if ~isempty(stim)
            me.mousedb.Stimulant(mouse) = strjoin(stim,' + ');
          end
        end
      end
    end

    function isok = addImplant(me, implantdat)
      isok = false;
      if ~me.is_valid || me.readonly || isempty(implantdat.ImplantID); return; end
      
      % Check for existing implant
      me.loadDb('Implant');
      if ~ismember(implantdat.ImplantID, me.implantdb.ImplantID)
        me.implantdb.ImplantID(end+1) = implantdat.ImplantID;
        me.implantdb.Properties.RowNames = me.implantdb.ImplantID;
      end
      
      % Update implant content
      if isempty(implantdat.table), return; end
      
      [labels, idx1, idx2] = intersect(implantdat.table.Label,me.IMPLANT_LABELS);
      src = me.implantdb(implantdat.ImplantID,:);
      src.nEEG          = implantdat.nEEG;
      src.nFiberCannula = implantdat.nFiberCannula;
      src.Description   = implantdat.Description;
      src{:,labels}                  = implantdat.table.Component(idx1)';
      src{:,me.IMPLANT_SITES(idx2)}  = implantdat.table.BrainSite(idx1)';
      src{:,me.IMPLANT_COLORS(idx2)} = implantdat.table.CableColor(idx1)';
      me.implantdb(implantdat.ImplantID,:) = src(:,me.implantdb.Properties.VariableNames);

      isok = me.saveDb('implantdb','Implant',sprintf('addImplant: %s',implantdat.ImplantID));               
    end
    
    function isok = addInjectionCombo(me, injdat)
      isok = false;
      if ~me.is_valid || me.readonly || isempty(injdat.InjComboID); return; end
      
      % Check for existing implant     
      me.loadDb('Injection');
      if ~ismember(injdat.InjComboID, me.injectiondb.InjComboID)
        me.injectiondb.InjComboID(end+1) = injdat.InjComboID;
        me.injectiondb.Properties.RowNames = me.injectiondb.InjComboID;
      end
      
      % Update injection content
      if ~isempty(injdat.table)
        [labels, idx1, idx2] = intersect(injdat.table.Label,me.INJ_LABELS);
        src = me.injectiondb(injdat.InjComboID,:);
        src.nStimulant             = injdat.nStimulant;
        src.Description            = injdat.Description;
        src{:,labels}              = injdat.table.Content(idx1)';
        src{:,me.INJ_SITES(idx2)}  = injdat.table.BrainSite(idx1)';
        src{:,me.INJ_VOLUME(idx2)} = injdat.table.Volume__nL(idx1)';
        me.injectiondb(injdat.InjComboID,:) = src;
      end            
      
      isok = me.saveDb('injectiondb','Injection',sprintf('addInjectionCombo: %s',injdat.InjComboID));
    end

    function isok = renameImplant(me, oldid, newid)
      isok = false;
      if ~me.is_valid || me.readonly; return; end

      me.loadDb('Implant');
      if ~ismember(oldid, me.implantdb.ImplantID), return; end
      me.implantdb.ImplantID(oldid) = newid;      
      me.implantdb.Properties.RowNames = me.implantdb.ImplantID;
      isok = me.saveDb('implantdb','Implant',sprintf('renameImplant: %s --> %s',oldid,newid));
    end
    
    function isok = renameInjectionCombo(me, oldid, newid)
      isok = false;
      if ~me.is_valid || me.readonly; return; end

      me.loadDb('Injection');
      if ~ismember(oldid, me.injectiondb.InjComboID), return; end
      me.injectiondb.InjComboID(oldid) = newid;      
      me.injectiondb.Properties.RowNames = me.injectiondb.InjComboID;
      isok = me.saveDb('injectiondb','Injection',sprintf('renameInjectionCombo: %s --> %s',oldid,newid));
    end
    
    function isok = overwriteCodex(me, codex)
      isok = false;
      if ~me.is_valid || me.readonly || isempty(codex); return; end
      if numel(unique(codex.ItemCode)) ~= height(codex), return; end
      % FIXME: Field name check
      me.codex = codex;
      me.codex.Properties.RowNames = me.codex.ItemCode;
      isok = me.saveDb('codex','Codex','overwriteCodex');      
    end
    
    function isok = overwriteBrainsiteDb(me, brainsitedb)
      isok = false;
      if ~me.is_valid || me.readonly || isempty(brainsitedb), return; end
      if numel(unique(brainsitedb.BrainSiteID)) ~= height(brainsitedb), return; end
      % FIXME: Field name check
      me.brainsitedb = brainsitedb;
      me.brainsitedb.Properties.RowNames = me.brainsitedb.BrainSiteID;
      isok = me.saveDb('brainsitedb','BrainSites','overwriteBrainsiteDb');
    end    
        
    function isok = deleteImplant(me, implantid)
      % keep mouse implant reference
      isok = false;
      if ~me.is_valid || me.readonly || isempty(implantid); return; end
      me.loadDb('Implant');
      if ismember(implantid, me.implantdb.ImplantID)
        me.implantdb(implantid,:) = [];
        isok = me.saveDb('implantdb','Implant',sprintf('deleteImplant: %s',implantid));
      end
    end
    
    function isok = deleteInjectionCombo(me, injid)
      % keep mouse injection reference
      isok = false;
      if ~me.is_valid || me.readonly || isempty(injid); return; end
      me.loadDb('Injection');
      if ismember(injid, me.injectiondb.InjComboID)
        me.injectiondb(injid,:) = [];
        isok = me.saveDb('injectiondb','Injection',sprintf('deleteInjectionCombo: %s',injid));
      end
    end
    
  end
  
  
  methods (Access=protected)    
    
    function isok = saveDb(me, dbname, sheetname, histnote, option)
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
        writetable(me.(dbname), me.excelfile, 'Sheet', sheetname, "WriteMode", "overwritesheet", 'UseExcel', me.has_excel);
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
    
  end

  methods (Static)
    function coords = sortCoords(coords)
      % Customized sort order
      SORT_ORDER = ...
        ["Stimulant","Stimulant2","Stimulant3","Stimulant4","Photom_iCMK","Photom_iPV","Photom_cCMK","Photom_cPV",...
         "FiberCannula1","FiberCannula2","FiberCannula3","FiberCannula4","FiberCannula5","FiberCannula6",...
         "Electrode1","Electrode2","Electrode3","Electrode4","Electrode5","Electrode6", ...
         "Electrode7","Electrode8","Electrode9","Electrode10","Electrode11","Electrode12"];

      coords.CoordLabel = categorical(coords.CoordLabel, [SORT_ORDER, setdiff(coords.CoordLabel',SORT_ORDER)]);
      coords = sortrows(coords, 'CoordLabel');
      coords.CoordLabel = string(coords.CoordLabel);
    end
    
  end
  
end