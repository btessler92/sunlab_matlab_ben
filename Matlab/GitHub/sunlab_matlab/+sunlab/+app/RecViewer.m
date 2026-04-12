classdef RecViewer < handle

  properties (Constant)
    VERSION = 'v4.13.4, 2026.3.30';
    FIGSIZE = [1100 620];
    BGCOLOR = [0.94 0.94 0.94];
    LABEL_STYLE     = {'FontSize', 9, 'FontWeight', 'bold', 'HorizontalAlignment', 'right'};
    HIGHLIGHT_TEXT  = {'FontSize', 9, 'FontWeight', 'bold', 'ForegroundColor', 'w', 'BackgroundColor', 'k'};
    AXES_STYLE      = {'ActivePositionProperty', 'position', 'XTickMode', 'manual', 'FontSize', 7};
    TOGGLED_STYLE   = {'Value', 1, 'FontWeight', 'bold',   'FontAngle', 'italic', 'BackgroundColor', [0.7 0.7 0.7]};
    UNTOGGLED_STYLE = {'Value', 0, 'FontWeight', 'normal', 'FontAngle', 'normal', 'BackgroundColor', [0.94 0.94 0.94]};

    REVIEW_OPTIONS    = {'New','Reviewed','Bad','No Sheet','Investigate'};
    RESPONSE_OPTIONS  = {' ','~','evolving','electrographic','death','diazepam','flat','iis','none','nostim','oad (snip)','oad (no-snip)','opd (snip)','opd (no-snip)','possible','seizure','silencing','status_ep','stim','syska','unclear','other',' ','delete'};
    RACINE_OPTIONS    = {'-9 : non-seizure', '-1 : tbd', '0 : electrographic', '1', '2', '3', '4', '5', '6', '7'};
    LIGHTSRC_OPTIONS  = {'Lx465','Lx590','Lx615','M470','M595','M617','M625','Lg473','Lg589','Dx465','Dx595'};
    POWERMODE_OPTIONS = {'Continuous','Pulsed'};
    EEGLABEL_OPTIONS  = {'iCA1','cCA1','iDG','cDG','CB','Pre','ivHIP','ivEC','iEC','cEC','iTH','cTH','iMC','cMC','nc','xx'};
    PHLABEL_OPTIONS   = {'iCMK','iPV','cCMK','cPV','nc','xx'};
    PROTOCOL_OPTIONS  = {'SystemicKA','PowerStep','PowerThresh','EpochThresh','Kindling','SU','Overnight'};

    NAVPAGESIZE__SEC  = 7200;
    ZOOMPAGESIZE__SEC = [-30 90];
  end

  properties (SetAccess= protected)
    ui;
    db;
    recdat;
    tdtdat;
    powdat;
    szdb;
    recplot;
    dirty_flag logical = false;
    mode

    szlist_selcell = [0 0];
  end

  properties (SetAccess= private)
    linkprop_nav;
    linkprop_zoom;
  end

  events
    RecUpdate
    NewSeizures
  end


  methods

    function app = RecViewer(db, recdat, varargin)

      app.mode = "Normal";
      if numel(varargin) && strcmp(varargin{1},'CommonModeRemoval')
        app.mode = "CommonModeRemoval";
      end

      app.loadTDTDat(db, recdat, varargin{:});
      if isempty(app.tdtdat), app.mode = "Error: Experiment not found"; return; end

      % If it's a DC coupled recording, default to 'CommonModeRemoval'
      if endsWith(app.tdtdat.info.Experiment,{'_DC','_dc'}) && numel(varargin) == 0
        app.mode = "CommonModeRemoval";
      end
      
      app.initUI();
      app.fillUIExpInfo();  % do this before setting db

      % set database and enable seizure finder components
      app.setDb(db);

      app.setRecPlotter();

      app.plotExp("newplot");
    end

    function setRecPlotter(app)

      tdtdat = app.tdtdat;
      if app.mode == "CommonModeRemoval"
        rm_common  = sunlab.eeggo.RemoveCommon(tdtdat, ...
          struct('blkpath', app.recdat.tdtfolder, 'save_output', false));
        EEG = fieldnames(rm_common.cleandata);
        for ff = 1:numel(EEG)
          tdtdat.streams.(EEG{ff}).data = ...
            [rm_common.cleandata.(EEG{ff});
            rm_common.commonsig.(EEG{ff})];
          tdtdat.streams.(EEG{ff}).rmcommon = true;
        end
        app.ui.mnu.cmr.Checked = 'on';
      else
        app.ui.mnu.cmr.Checked = 'off';
      end
      app.recplot = sunlab.seizurego.RecPlotter(tdtdat);
      if app.recplot.has_raweeg
        app.ui.btn.eegsrc.Enable = 'on';
      else
        app.ui.btn.eegsrc.Enable = 'off';
      end

    end

    function setCommonSignalMode(app,src,event)

      % Store axis positions
      xl_nav  = xlim(app.ui.ax.naveeg);
      xl_zoom = xlim(app.ui.ax.zoomeeg);
      x_mkr   = app.ui.ax.naveeg.UserData.markers.startline.Value(1);

      if strcmp(app.ui.mnu.cmr.Checked,'on')   
        % Restore original signals
        app.mode = "";        
        app.ui.mnu.cmr.Checked = 'off';
        disp('Restore original filtered signals.')
        wb = waitbar(0.1, 'Restore original filtered signals ...', 'WindowStyle', 'modal');      
      else
        % Apply common signal removal
        app.mode = "CommonModeRemoval";
        app.ui.mnu.cmr.Checked = 'on';
        wb = waitbar(0.1, 'Calculating common signal ...', 'WindowStyle', 'modal');      
      end
      app.setRecPlotter();
      waitbar(0.5,wb);
      app.plotExp();
      waitbar(1,wb);

      % Retore axis locations
      app.moveZoomMarker(x_mkr);
      xlim(app.ui.ax.naveeg, xl_nav);
      xlim(app.ui.ax.zoomeeg, xl_zoom);
      close(wb);

    end


    function loadTDTDat(app, db, recdat, varargin)
      if ischar(recdat) || isstring(recdat)
        if exist(recdat,'file')
          recdat_ = struct();
          [recdat_.tdtfolder,recdat_.recname] = fileparts(string(recdat));
          recdat_.reviewtxt   = "";
          recdat_.ImplantType = "";
          recdat_.ExpGroup    = "";
          recdat = recdat_;
        else

          if startsWith(recdat,'EXP_')
            expid   = string(recdat);
            recdat  = db.recdb(expid,:);
            [matpath, matfiles] = db.getRecMATSource(expid);

            if matpath == ""
              errordlg('Incomplete experiment record. Try re-export from RecManager.', 'Error');
              return;
            end

            % open selector
            if numel(matfiles) > 1
              % Indicate segment start time
              [~,list] = fileparts(cellstr(matfiles));
              for mm = 2:numel(list)
                seg      = list{mm}(end);
                list{mm} = sprintf('%s [T%d]', list{mm}, recdat.(['seg_',seg','_start__sec']));
              end
              [sel,isok] = listdlg('ListString',list, ...
                'Name','Segment', 'SelectionMode', 'single', 'ListSize', [240 120]);
              if ~isok, return; end
              matfiles = matfiles(sel);
            end

          else
            szid    = string(recdat);
            expid   = db.szdb.EXPID(szid);
            recdat  = db.recdb(expid,:);
            matfiles = db.getSeizureMATSource(szid);
          end

          % Fill in essential fields for recdat
          [recdat.tdtfolder, recdat.recname] = fileparts(char(matfiles(1)));
          recdat.reviewtxt = app.loadReviewTag(recdat.tdtfolder, recdat.recname);

          % revfolder = fullfile(recdat.tdtfolder,'RecManager');
          % revfiles  = dir(fullfile(revfolder,[recdat.recname,'.reviewed*']));
          % if isempty(revfiles)
          %   recdat.reviewtxt = "";
          % else
          %   [~,~,revtxt] = fileparts(revfiles(1).name);
          %   recdat.reviewtxt = string(revtxt);
          % end

          recdat.ImplantType = db.grandmousetable.ImplantType(recdat.Mouse);
          recdat.ExpGroup    = db.grandmousetable.ExpGroup(recdat.Mouse);
        end

      else
        if ~isfieldT(recdat,'ImplantType')
          recdat.ImplantType = "";
        end
        if ~isfieldT(recdat,'ExpGroup')
          recdat.ExpGroup = "";
        end
      end

      matfile    = fullfile(recdat.tdtfolder,recdat.recname);
      app.tdtdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile);
      sfields    = fieldnames(app.tdtdat.streams);
      rqdata     = startsWith(sfields, {'Raw','EEG','GC','RC','IG','IR','Wav','Lux'});
      app.tdtdat = sunlab.tdt.getstreamdata(app.tdtdat, sfields(rqdata));
      app.recdat = recdat;
      app.dirty_flag = false;

      % load expcfg INI
      if isempty(app.tdtdat.expcfg_ini) || isfield(app.tdtdat.expcfg_ini,'expcfg')

        % Hack for OP7xx quartet problem
        if startsWith(app.tdtdat.info.mouse,'OP7') && app.tdtdat.info.Subject(end) == 'D' && ...
            startsWith(app.tdtdat.info.date,'2021')
          app.tdtdat.info.mouse = strrep(app.tdtdat.info.mouse,'OP7','OP27');
        end

        expcfg = struct();
        expcfg.ExpInfo.Recording    = extractBefore(app.tdtdat.info.blockname, lettersPattern(0,1)+textBoundary('end'));
        expcfg.ExpInfo.Mouse        = app.tdtdat.info.mouse;
        expcfg.ExpInfo.ExpProtocol  = app.tdtdat.info.Experiment;
        expcfg.ExpInfo.StimProtocol = sunlab.tdt.getExpProtocol(app.tdtdat);
        expcfg.ExpInfo.ExpNotes     = app.tdtdat.notes;

        app.tdtdat.expcfg_ini = expcfg;

      else
        if isfield(app.tdtdat.expcfg_ini.ExpInfo,'ExpNotes')
          app.tdtdat.notes = app.tdtdat.expcfg_ini.ExpInfo.ExpNotes;
        end
      end

      if ~isfield(app.tdtdat.expcfg_ini,'OptostimInfo') && any(isfield(app.tdtdat.epocs,{'Pls_','Prb_'}))
        
        expcfg.OptostimInfo.LightSource                    = app.LIGHTSRC_OPTIONS{1};
        expcfg.OptostimInfo.DriverPort                     = 1;
        expcfg.OptostimInfo.MaxPower__mA                   = 1000;
        expcfg.OptostimInfo.MeasuredPower__percent         = 100;
        expcfg.OptostimInfo.MeasuredPower_as_displayed__mW = 0;
        expcfg.OptostimInfo.PowerMode                      = app.POWERMODE_OPTIONS{2};
        expcfg.OptostimInfo.PulsePeriod__ms                = 10;
        expcfg.OptostimInfo.PulseDutyCycle__percent        = 50;
        if isfield(app.tdtdat.info,'bank') && ~isempty(app.tdtdat.info.bank)
          switch app.tdtdat.info.bank(1)
            case 'B'
              expcfg.OptostimInfo.DriverPort = 2;
            case 'C'
              expcfg.OptostimInfo.DriverPort = 3;
            case 'D'
              expcfg.OptostimInfo.DriverPort = 5;
          end
        end

        if contains(app.tdtdat.info.Experiment,{'Kindling','KiPh'})
          expcfg.OptostimInfo.PulsePeriod__ms                = 20;
          expcfg.OptostimInfo.PulseDutyCycle__percent        = 25;
        end

        if isfield(app.tdtdat.expcfg_ini,'expcfg')
          expcfg.OptostimInfo.LightSource                    = app.tdtdat.expcfg_ini.expcfg.LightSource;
          expcfg.OptostimInfo.DriverPort                     = app.tdtdat.expcfg_ini.expcfg.DriverPort;
          expcfg.OptostimInfo.MaxPower__mA                   = app.tdtdat.expcfg_ini.expcfg.MaxPower__mA;
          expcfg.OptostimInfo.MeasuredPower__percent         = app.tdtdat.expcfg_ini.expcfg.MeasuredPower__percent;
          expcfg.OptostimInfo.MeasuredPower_as_displayed__mW = app.tdtdat.expcfg_ini.expcfg.MeasuredPower__mW;
          expcfg.OptostimInfo.PowerMode                      = app.POWERMODE_OPTIONS{1};
        end

        app.tdtdat.expcfg_ini.OptostimInfo = expcfg.OptostimInfo;
      end

      % Update mousename on tdtdat from recdat
      if isfieldT(recdat,'Mouse')
        app.tdtdat.info.mouse = char(recdat.Mouse);
        app.tdtdat.expcfg_ini.ExpInfo.Mouse = char(recdat.Mouse);
      end        

      % New: Channel labels
      if ~isfield(app.tdtdat.expcfg_ini,'ChannelLabel') || isempty(app.tdtdat.expcfg_ini.ChannelLabel)
        ch_label = {};
        ch_name  = strings(0);
        sfields  = fieldnames(app.tdtdat.streams);
        eegid    = sfields(startsWith(sfields,'EEG'));
        if ~isempty(eegid)
          eegid = eegid{1};
          nchan = size(app.tdtdat.streams.(eegid).data,1);
          ch_name = "Ch" + (1:nchan);
          switch nchan
            case 12
              ch_label = {"iCA1","cCA1","iDG","cDG","iEC","cEC","iTH","cTH","iMC","cMC","",""};
            case 10
              ch_label = {"L.CA1","R.CA1","L.DG","R.DG","L.vHip","R.vHip","L.BLA","R.BLA","",""};
            case 6
              ch_label = {"iCA1","cCA1","iDG","cDG","",""};
            case 2
              ch_label = {"iCA1","cCA1"};
            case 1
              ch_label = {"iCA1"};
            otherwise
              ch_label = num2cell(ch_name);
          end
        end

        % Photometry
        gcamp = sfields(startsWith(sfields,'GC'));
        rcamp = sfields(startsWith(sfields,'RC'));

        % Dual-hemisphere photometry hacks
        gca_name = ["GCa","GCa2"];
        rca_name = ["RCa","RCa2"];
        if numel(gcamp) == 2 && numel(rcamp) == 1
          if contains(rcamp{1},'2')
            rca_name = rca_name(2);
          end
        end
        if numel(rcamp) == 2 && numel(gcamp) == 1
          if contains(gcamp{1},'2')
            gca_name = gca_name(2);
          end
        end
        gca_name  = gca_name(1:numel(gcamp));
        rca_name  = rca_name(1:numel(rcamp));
        gca_label = repmat({""},size(gca_name));
        rca_label = repmat({""},size(rca_name));

        Channels = table(ch_label{:}, gca_label{:}, rca_label{:}, ...
          'VariableNames', [ch_name, gca_name, rca_name]);

        % Overwrite with recdat content
        if istable(recdat)
          subch = intersect(Channels.Properties.VariableNames, recdat.Properties.VariableNames);
          if ~isempty(subch)
            valid = ~ismissing(recdat(:,subch)) & recdat{:,subch} ~= "";
            Channels(:,subch(valid)) = recdat(:,subch(valid));
          end
        end
        Channels = convertvars(Channels,@isstring,'cellstr');
        app.tdtdat.expcfg_ini.ChannelLabel = table2struct(Channels);

      end

      % review tag
      revtxt = string(app.recdat.reviewtxt);
      if isempty(revtxt) || ismissing(revtxt) || revtxt == ""
        revtxt = 'New';
      else
        revtxt = char(revtxt);
        revtxt = revtxt(2:end);
        revtxt(1) = upper(revtxt(1));
      end
      app.tdtdat.expcfg_ini.ExpInfo.ReviewTag = revtxt;

    end

    function loadNewSeg(app, src, evt)
      segid = src.String;
      if isempty(segid) || strcmp(segid,'-'), return; end

      % Check modifications are saved
      if app.dirty_flag || strcmp(app.ui.btn.savecfg.Enable,'on')
        resp = questdlg( ...
          'Please save current events list to database before loading a new data segment.', 'Load New Segment', ...
          'Continue and Discard', 'Cancel', 'Cancel');
        if strcmp(resp,'Cancel'), return; end

      elseif app.ui.lst.review.Value == 1
        % Warn if recording is not marked as reviewed
        resp = questdlg( ...
          {'Current segment has not been marked as reviewed yet.','Please save to database before continuing.'}, 'Load New Segment', ...
          'Continue to Next Segment', 'Cancel', 'Cancel');
        if strcmp(resp,'Cancel'), return; end

      end

      % Work out how to load new data
      recdat  = app.recdat;
      recname = char(recdat.recname);
      recname = [recname(1:end-1), segid];
      recdat.recname   = string(recname);
      % recdat.EXPID     = app.tdtdat.expcfg_ini.ExpInfo.EXPID;
      recdat.reviewtxt = app.loadReviewTag(recdat.tdtfolder, recdat.recname);
      wb = waitbar(0.1, sprintf('Loading segment "%s" ...', recname), 'WindowStyle', 'modal');

      app.loadTDTDat(app.db, recdat)
      if isempty(app.tdtdat), app.mode = "Error: Experiment not found"; return; end
      waitbar(0.5,wb)

      app.fillUIExpInfo();
      app.setDb(app.db)
      % app.ui.tbl.evtlist.BackgroundColor = [1 1 1];
      % app.updateSaveProgress();

      app.setRecPlotter();

      % tdtdat = app.tdtdat;
      % if app.mode == "CommonModeRemoval"
      %   rm_common  = sunlab.eeggo.RemoveCommon(tdtdat, ...
      %     struct('blkpath', app.recdat.tdtfolder, 'save_output', false));
      %   EEG = fieldnames(rm_common.cleandata);
      %   for ff = 1:numel(EEG)
      %     tdtdat.streams.(EEG{ff}).data = ...
      %       [rm_common.cleandata.(EEG{ff});
      %       rm_common.commonsig.(EEG{ff})];
      %     tdtdat.streams.(EEG{ff}).rmcommon = true;
      %   end
      % end
      % 
      % app.recplot = sunlab.seizurego.RecPlotter(tdtdat);
      % if app.recplot.has_raweeg
      %   app.ui.btn.eegsrc.Enable = 'on';
      % else
      %   app.ui.btn.eegsrc.Enable = 'off';
      % end
      waitbar(0.75,wb)
      
      app.plotExp();
      waitbar(1,wb)
      close(wb)
    end

    function setDb(app, db)
      if isempty(db) || ~db.is_valid
        return;
      end

      app.db = db;
      app.updateMouse();

      app.loadDBSeizures();
      app.updateSaveProgress();
      %       app.ui.txt.savedb.String = 'Empty typed rows are ignored when exporting';
      %       app.ui.txt.savedb.BackgroundColor = 'w';

      % Update seizure list
      if isfield(app.tdtdat.epocs,'Brst')
        epval = app.szdb.szlist.Epoch;
      else
        epval = floor((app.szdb.szlist.DivergentPoint__sec+eps)/3600);
      end

      if ismissing(app.recdat.EXPID)
        app.recdat.EXPID = string(app.szdb.expid);
      end

      % Merge from existing seizures
      eptable2          = table();
      eptable2.SzID     = app.szdb.szlist.SeizureID;
      eptable2.Ep       = epval(:);
      eptable2.Time     = app.szdb.szlist.DivergentPoint__sec;
      eptable2.Response = repmat({'seizure'}, height(eptable2), 1);
      eptable2.RS       = app.szdb.szlist.RacineScore;
      eptable2.Scorer   = app.szdb.szlist.Scorer;
      eptable2.hasSnip  = true(height(eptable2),1);
      eptable2.inDB     = true(height(eptable2),1);
      eptable2.inPlot   = eptable2.Time >= app.tdtdat.time_ranges(1) & eptable2.Time <= app.tdtdat.time_ranges(2);
      eptable2.rs_original = eptable2.RS;

      if ismember('SnipFile',app.szdb.szlist.Properties.VariableNames)
        eptable2.hasSnip  = app.szdb.szlist.SnipFile;
        eptable2.Response = cellstr(app.szdb.szlist.SnipType);
      end

      % Merge events
      evts = db.recevtdb(db.recevtdb.EXPID == app.recdat.EXPID,:);
      % evts = evts(evts.EvOnset__sec >= app.tdtdat.time_ranges(1) & evts.EvOnset__sec <= app.tdtdat.time_ranges(2),:);

      % FIXME: Hack to remove events within 60s of a seizure
      % Link up seizures and evts so evt time can be updated accordingly
      for ee = height(evts):-1:1
        if ~ismember(evts.EvLabel(ee), ["seizure","oad","opd"]), continue; end
        if any(abs(evts.EvOnset__sec(ee) - eptable2.Time) < 60)
          evts(ee,:) = [];
        end
      end

      % Merge from Epoch events table
      eptable = app.ui.tbl.evtlist.UserData;
      if ~isempty(evts)
        evts.Time = evts.EvOnset__sec;
        eptable   = outerjoin(eptable, evts(:,{'Time','EvLabel','Epoch'}), 'Keys', 'Time', 'MergeKeys', true);
        valid     = ~ismissing(eptable.EvLabel);
        eptable.Response(valid)    = cellstr(eptable.EvLabel(valid));
        eptable.RS(valid)          = -1;
        eptable.rs_original(valid) = -1;
        eptable.Scorer(valid)      = "";
        eptable.SzID(valid)        = "";
        eptable.hasSnip(valid)     = false;
        eptable.inDB(valid)        = false;
        eptable.inPlot             = eptable.Time >= app.tdtdat.time_ranges(1) & eptable.Time <= app.tdtdat.time_ranges(2);
        if isfield(app.tdtdat.epocs,'Brst')
          eptable.Ep(valid)        = eptable.Epoch(valid);
        else
          eptable.Ep = floor(eptable.Time / 3600);
        end
        eptable = removevars(eptable,{'EvLabel','Epoch'});
      end

      % Remove hourly or Epoch markers if there are stored events for that hour or epoch
      epmask  = ismember(eptable.Ep, eptable2.Ep) & cellfun(@isempty, strip(eptable.Response));
      % szmask  = ismember(eptable.Time, eptable2.Time);
      eptable(epmask,:) = [];
      eptable = [eptable; eptable2];
      eptable = sortrows(eptable, {'Time','Ep'});
      eptable.Response(eptable.Response == "oad" &  eptable.hasSnip) = {'oad (snip)'};
      eptable.Response(eptable.Response == "oad" & ~eptable.hasSnip) = {'oad (no-snip)'};
      eptable.Response(eptable.Response == "opd" &  eptable.hasSnip) = {'opd (snip)'};
      eptable.Response(eptable.Response == "opd" & ~eptable.hasSnip) = {'opd (no-snip)'};
      idx = find(eptable.inPlot,1);
      app.updateEventTable(eptable, [idx 2]);

      % Enable ui components
      app.enableEvents(true);
    end

    function updateChannelLabels(app)
      % Update Channel labels
      chanid    = string(fieldnames(app.tdtdat.expcfg_ini.ChannelLabel));
      chanlabel = string(struct2cell(app.tdtdat.expcfg_ini.ChannelLabel));
      chanlabel = chanid + " - " + chanlabel;

      % Common mode signal
      cms_chan = 0;
      if app.mode == "CommonModeRemoval"
        cms_chan = size(app.recplot.data.streams.EEG.data,1);
        if isfield(app.recplot.data.streams.EEG,'channel')
          channels = app.recplot.data.streams.EEG.channel;
        else
          channels = app.recplot.data.streams.EEG.channels;
        end
        if cms_chan ~= channels(end)
          chanid(end+1) = "Ch" + num2str(cms_chan);
          chanlabel(end+1) = chanid(end) + " - ~";
        end
      end
      app.recplot.setChannelLabel(chanid, chanlabel);
      if cms_chan > 0
        app.recplot.setChannelColor(cms_chan, [0.8 0.8 0.8], app.ui.ax.naveeg);
        app.recplot.setChannelColor(cms_chan, [0.8 0.8 0.8], app.ui.ax.zoomeeg);
        app.ui.btn.cms = app.ui.btn.ch{cms_chan};
      else
        app.ui.btn.cms = [];
      end

      chtable = app.recplot.chlabel;

      % Update Toggle buttons
      nchan = numel(app.ui.btn.ch);
      % app.ui.btn.cms = [];
      for ii = 1:nchan
        chstr = "Ch" + num2str(ii);
        idx   = find(chstr == chtable.ChannelID);
        if isempty(idx)
          app.ui.lay.pltctrls.Heights(ii+2) = 0;
          app.ui.btn.ch{ii}.Visible = 'off';
        else
          app.ui.btn.ch{ii}.String = chtable.label(idx);
          app.ui.btn.ch{ii}.BackgroundColor = chtable.cmap(idx,:);
          app.ui.lay.pltctrls.Heights(ii+2) = 22;
          app.ui.btn.ch{ii}.Visible = 'on';
        end

        % chstr = "Ch" + num2str(ii);
        % chmask = chstr == chanid;
        % if any(chmask)
        %   app.ui.btn.ch{ii}.String = chanlabel(chmask);
        %   app.ui.lay.pltctrls.Heights(ii+2) = 22;
        %   if ii == cms_chan
        %     app.ui.btn.ch{ii}.BackgroundColor = [0.7 0.7 0.7];
        %     app.ui.btn.cms = app.ui.btn.ch{ii};
        %   else
        %     app.ui.btn.ch{ii}.BackgroundColor = app.recplot.cmap.eeg(ii,:);
        %   end
        %   app.ui.btn.ch{ii}.Visible = 'on';
        % else
        %   app.ui.lay.pltctrls.Heights(ii+2) = 0;
        %   app.ui.btn.ch{ii}.Visible = 'off';
        % end
      end

      PHOTOM     = ["GCa","GCa2","RCa","RCa2"];
      ph_buttons = [app.ui.btn.gcamp, app.ui.btn.gcamp2, app.ui.btn.rcamp, app.ui.btn.rcamp2];
      %       ph_cmap    = {'gcamp','gcamp2','rcamp','rcamp2'};
      for ii = 1:numel(PHOTOM)
        % chmask = PHOTOM(ii) == chanid;
        idx   = find(PHOTOM(ii) == chtable.ChannelID);
        if isempty(idx)
          app.ui.lay.pltctrls.Heights(ii+nchan+2) = 0;
          ph_buttons(ii).Visible = 'off';
        else
          phcolor = app.recplot.cmap.(lower(PHOTOM(ii)));
          app.recplot.setChannelColor(chtable.ChannelID(idx), phcolor, app.ui.ax.naveeg);
          app.recplot.setChannelColor(chtable.ChannelID(idx), phcolor, app.ui.ax.zoomeeg);
          ph_buttons(ii).String = chtable.label(idx);
          ph_buttons(ii).BackgroundColor = phcolor;
          ph_buttons(ii).Visible = 'on';
          app.ui.lay.pltctrls.Heights(ii+nchan+2) = 22;
        end

        % if any(chmask)
        %   ph_buttons(ii).String = chanlabel(chmask);
        %   ph_buttons(ii).BackgroundColor = app.recplot.cmap.(lower(PHOTOM(ii)));
        %   ph_buttons(ii).Visible = 'on';
        %   app.ui.lay.pltctrls.Heights(ii+nchan+2) = 22;
        % else
        %   app.ui.lay.pltctrls.Heights(ii+nchan+2) = 0;
        %   ph_buttons(ii).Visible = 'off';
        % end
      end

    end

    function plotExp(app, mode)

      if ~exist('mode','var')
        mode = "replot";
      end

      % Background pool callbacks are flaky on macOS during initial GUI
      % construction; render synchronously there so the full plots appear.
      use_async_plot = ~ismac && ~isempty(which('backgroundPool'));

      % Start working on eeg plot in the background
      cfg = struct('chan',0,'photom',1,'parfeval',use_async_plot);
      cfg.plotcfg = struct('plot_orgdata',{false true}, ...
        'XLim', {app.recplot.data.time_ranges(1) + [0 app.NAVPAGESIZE__SEC], ...
                 app.recplot.data.time_ranges(1) + app.ZOOMPAGESIZE__SEC - app.ZOOMPAGESIZE__SEC(1)});
      F_eegReady = app.recplot.plotEEG([app.ui.ax.naveeg, app.ui.ax.zoomeeg], cfg);
      % we'll get back to this future event later in this function

      % Start working on spectrogram in the background
      scfg = struct('parfeval',use_async_plot,'spwin__s',2/3,'spovl__pc',0,'movwin__s',1,...
        'getnew',false,'chan',0,'merged',true,'maxfreq',250,'wfilt2',[3 2]);
      F_cbSpectro = app.recplot.plotSpectro([app.ui.ax.navspc, app.ui.ax.zoomspc], scfg);
%       afterAll(F_cbSpectro, @(x) app.plotSpectroReady(x), 0);

      % Start working on the Pulsogram in the background
      F_cbPulso = {};
      pulsogram = [];
      if isfield(app.recplot.data.epocs,'Pls_')
        [F_cbPulso, pulsogram] = app.recplot.plotPulso(app.ui.ax.zoompls, struct('chan',0,'hotkeys','hgvc','parfeval',use_async_plot));
%         afterAll(F_cbPulso, @(x,y) app.plotPulsoReady(x,y), 0);
      else
        app.ui.ax.zoompls.UserData = struct();
        app.ui.ax.zoompls.UserData.setChannelLabel = @() false;
        app.ui.mnu.zoompls = struct();
        app.ui.mnu.zoompls.mvmark    = nan;
        app.ui.mnu.zoompls.marknplay = nan;
        app.ui.mnu.zoompls.addevt    = struct();
      end
      xtickformat(app.ui.ax.zoompls,'%g');

      % Plot Power axis
      axcfg = sunlab.seizurego.TDTPlotter.saveAxAppearance(app.ui.ax.navpow);
      app.ui.plt.powscat = scatter(app.ui.ax.navpow, nan, nan, 15, [1 0 0], 'filled');
      hold(app.ui.ax.navpow,'on')
      app.ui.plt.powline = plot(app.ui.ax.navpow, [0 0], [0 1], 'k');
      hold(app.ui.ax.navpow,'off')
      app.ui.ax.navpow.UserData = struct();
      app.ui.ax.navpow.UserData.markers.startline = ...
        xline(app.ui.ax.navpow, 0,'LineWidth',1,'Color','k');
      %       app.ui.ax.navpow.UserData.markers.startline = ...
      %         drawline(app.ui.ax.navpow, 'Position', [0 0; 0 1]','LineWidth',1,'Color','k','Interaction','none');
      sunlab.seizurego.TDTPlotter.restoreAxAppearance(app.ui.ax.navpow, axcfg);
      %       xtickformat(app.ui.ax.navpow,'%g');
      %       app.ui.ax.navpow.Toolbar.Visible = 'off';
      disableDefaultInteractivity(app.ui.ax.navpow);
      axtoolbar(app.ui.ax.navpow);
      app.updateEventTable();

      % plot stim
      app.recplot.plotStim(app.ui.ax.navstim);
      H = app.recplot.plotStim(app.ui.ax.zoomstim,"power",true);
      H.stim.ButtonDownFcn = @(s,e) app.processAxClick(app.ui.ax.zoomstim, e, "double");
      axtoolbar(app.ui.ax.navstim);
      app.ui.ax.zoomstim.Toolbar.Visible = 'off';
      disableDefaultInteractivity(app.ui.ax.navstim);
      disableDefaultInteractivity(app.ui.ax.zoomstim);
      set(app.ui.ax.navpow, 'XTick', app.ui.ax.navstim.XTick, 'YLim', [0 1], 'YTick', [0 1]);

      % process EEG plot
      if ~iscell(F_eegReady)
        wait(F_eegReady)
      end
      app.recplot.scaleEEG(app.ui.ax.naveeg, 0.5);
      app.recplot.setEEGContextMenu(app.ui.ax.naveeg,  'vc.fd');
      app.recplot.setEEGContextMenu(app.ui.ax.zoomeeg, 'hgvc.fd');
      app.ui.mnu.zoomeeg = app.addMarkerContextMenus(app.ui.ax.zoomeeg);
      axtoolbar(app.ui.ax.naveeg);
      disableDefaultInteractivity(app.ui.ax.naveeg);
      axtoolbar(app.ui.ax.zoomeeg,'default');
      enableDefaultInteractivity(app.ui.ax.zoomeeg);
      app.ui.ax.zoomeeg.XAxis.Exponent = 0;
      xtickformat(app.ui.ax.zoomeeg,'%g');

      % process Spectro and Pulso plots
      if iscell(F_cbSpectro)
        app.plotSpectroReady(F_cbSpectro);
      else
        afterAll(F_cbSpectro, @(x) app.plotSpectroReady(x), 0);
      end
      if ~isempty(F_cbPulso)
        if isstruct(F_cbPulso)
          app.plotPulsoReady(F_cbPulso, pulsogram);
        else
          afterAll(F_cbPulso, @(x,y) app.plotPulsoReady(x,y), 0);
        end
      end
      
      % Update Channel Labels
      if mode == "newplot"
        app.updateChannelLabels();

        % De-highlight Common signal
        if ~isempty(app.ui.btn.cms)
          app.ui.btn.cms.UserData = 1;
          app.toggleEEG(app.ui.btn.cms);
        end

        % orgdata hack
        if isfield(app.ui.ax.zoomeeg.UserData, 'photom')
          phtable = app.ui.ax.zoomeeg.UserData.photom;
          hasorg  = @(ph) ismember(ph,phtable.chanid) && ~isempty(phtable.plot_org{ph});
          if hasorg('GCa')
            uimenu(app.ui.btn.gcamp.ContextMenu, 'Text', 'Show original TDT signal', ...
              'Checked', 'off', 'Separator', 'on', ...
              'MenuSelectedFcn', {@app.toggleOrgdata, 'GCa_org'});
          end
          if hasorg('GCa2')
            uimenu(app.ui.btn.gcamp2.ContextMenu, 'Text', 'Show original TDT signal', ...
              'Checked', 'off', 'Separator', 'on', ...
              'MenuSelectedFcn', {@app.toggleOrgdata, 'GCa2_org'});
          end
          if hasorg('RCa')
            uimenu(app.ui.btn.rcamp.ContextMenu, 'Text', 'Show original TDT signal', ...
              'Checked', 'off', 'Separator', 'on', ...
              'MenuSelectedFcn', {@app.toggleOrgdata, 'RCa_org'});
          end
          if hasorg('RCa2')
            uimenu(app.ui.btn.rcamp2.ContextMenu, 'Text', 'Show original TDT signal', ...
              'Checked', 'off', 'Separator', 'on', ...
              'MenuSelectedFcn', {@app.toggleOrgdata, 'RCa2_org'});
          end
        end        

      else
      
        app.toggleRawEEG();
        for ii = 1:numel(app.ui.btn.ch)
          app.toggleEEG(app.ui.btn.ch{ii},[],false);
        end
        for ii = 1:numel(app.ui.btn.ph)
          app.toggleEEG(app.ui.btn.ph{ii},[],false);
        end

      end

      % YLabels
      if ~app.recplot.is_multichan
        ylabel(app.ui.ax.zoomeeg, 'uV')
        ylabel(app.ui.ax.zoomspc, 'Hz')
      end


      % Set Xlim
      % xl0   = app.ui.ax.navstim.Children.XData([1 end]);
      % xl    = xl0;
      % xl(2) = min(xl(2),xl(1)+app.NAVPAGESIZE__SEC);
      % linkaxes([app.ui.ax.navstim,  app.ui.ax.naveeg,  app.ui.ax.navspc,  app.ui.ax.navpow], 'x');
      % linkaxes([app.ui.ax.zoomstim, app.ui.ax.zoomeeg, app.ui.ax.zoompls, app.ui.ax.zoomspc],'x');

      xl = xlim(app.ui.ax.naveeg);
      app.linkprop_nav = linkprop([app.ui.ax.navstim,  app.ui.ax.naveeg,  app.ui.ax.navpow, app.ui.ax.navspc], 'XLim');
      % linkprop([app.ui.ax.zoomstim, app.ui.ax.zoomeeg],'XLim');
      app.linkprop_zoom = linkprop([app.ui.ax.zoomstim, app.ui.ax.zoomeeg, app.ui.ax.zoompls, app.ui.ax.zoomspc],'XLim');
      xlim(app.ui.ax.navstim,xl);
      app.xshiftAx([], [], app.ui.ax.naveeg, 0);
      % if xl(2) < app.ui.ax.navstim.Children.XData(end)
      %   app.ui.btn.navright.Enable = 'on';
      % else
      %   app.ui.btn.navright.Enable = 'off';
      % end
      
      if isfield(app.tdtdat.epocs,'Brst')
        bon = app.tdtdat.epocs.Brst.onset(app.tdtdat.epocs.Brst.onset > xl(1));
        app.setZoomWindow(bon(1));
      else
        app.setZoomWindow(xl(1)-app.ZOOMPAGESIZE__SEC(1));
      end

      % Add seizure onset
      [app.ui.mnu.zoomeeg.addevt.Enable] = deal(~isempty(app.db));
     
    end



    function processHotKey(app, src, event)
      % event
      key = event.Key;
      if ismember(key,{'shift','control','alt'}), return; end
      tag = [];
      if isprop(app.ui.fig.CurrentObject,'Tag')
        tag = app.ui.fig.CurrentObject.Tag;
      end
      if isempty(tag) && ~isempty(app.ui.fig.CurrentObject) && ...
          isprop(app.ui.fig.CurrentObject,'Parent') && ...
          isprop(app.ui.fig.CurrentObject.Parent,'Tag')
        tag = app.ui.fig.CurrentObject.Parent.Tag;
      end
      if isempty(tag), return; end
      valid_tag = true;

      ax = [];
      switch tag
        case {'NavEEG'}
          ax = app.ui.ax.naveeg;
          haskey = app.recplot.processHotKey(ax, event);
        case {'NavSpectro'}
          ax = app.ui.ax.navspc;
          haskey = app.recplot.processHotKey(ax, event);
        case {'NavPower'}
          ax = app.ui.ax.navpow;
          haskey = app.recplot.processHotKey(ax, event);
        case {'ZoomEEG'}
          ax = app.ui.ax.zoomeeg;
          haskey = app.recplot.processHotKey(ax, event);
        case {'ZoomPulso'}
          ax = app.ui.ax.zoompls;
          haskey = app.recplot.processHotKey(ax, event);
        case {'ZoomSpectro'}
          ax = app.ui.ax.zoomspc;
          haskey = app.recplot.processHotKey(ax, event);
        case {'EpochTable'}
          ax = [];
        otherwise
          valid_tag = false;
      end

      % Common keys
      %       scale_expand = 2;
      %       scale_shrink = 0.5;
      shift_small  = 0.1;
      shift_big    = 1/3;
      if ~isempty(ax)
        switch key
          case 'x'
            % move marker to next epoch or by 120s
            app.setZoomMarker([], [], 1);
          case 'z'
            % move marker to previous epoch or by 120s
            app.setZoomMarker([], [], -1);
          case 'd'
            % move marker forward 1s
            app.setZoomMarker([], [], 1/120);
          case 'a'
            % move marker backwards 1s
            app.setZoomMarker([], [], -1/120);

          % Set events
          case 'e'
            % electrographic seizure
            if event.Character == 'E'
              app.addEvent([],[],"electrographic", false);
            end
          case 's'
            % seizure
            if event.Character == 'S'
              app.addEvent([],[],"seizure",true);
            end


          case {'leftbracket','leftarrow'}
            if numel(event.Modifier)
              app.xshiftAx([],[],ax,-shift_big);
            else
              app.xshiftAx([],[],ax,-shift_small);
            end
          case {'rightbracket','rightarrow'}
            if numel(event.Modifier)
              app.xshiftAx([],[],ax,shift_big);
            else
              app.xshiftAx([],[],ax,shift_small);
            end
        end
      elseif strcmp(tag,'EpochTable')
        if strcmp(app.ui.btn.savedb.Enable,'off'), return; end
        selcells = app.szlist_selcell;
        for rr = 1:size(selcells,1)
          row = selcells(rr,1);
          if row < 1 || ~app.ui.tbl.evtlist.UserData.inPlot(row), continue; end
          event = struct('Indices', [row,selcells(rr,2)], 'PreviousData', app.ui.tbl.evtlist.Data{row,3});
          switch key
            case 'a'        % evolving
              app.ui.tbl.evtlist.Data{row,3} = 'oad (snip)';
            case 'e'        % evolving
              app.ui.tbl.evtlist.Data{row,3} = 'evolving';
            case 'f'        % flat
              app.ui.tbl.evtlist.Data{row,3} = 'flat';
            case {'i','c'}  % silencing suppressing, no ictal discharges
              app.ui.tbl.evtlist.Data{row,3} = 'silencing';
            case 'm'        % evolving
              app.ui.tbl.evtlist.Data{row,3} = 'stim';
            case 'n'        % none
              app.ui.tbl.evtlist.Data{row,3} = 'none';
            case 'o'        % other
              app.ui.tbl.evtlist.Data{row,3} = 'other';
            case 'p'        % evolving
              app.ui.tbl.evtlist.Data{row,3} = 'opd (snip)';
            case {'s','z'}  % seizure
              app.ui.tbl.evtlist.Data{row,3} = 'seizure';
            case {'g','0'}  % electrographic
              app.ui.tbl.evtlist.Data{row,3} = 'electrographics';
            case {'u','q','?'}  % unclear
              app.ui.tbl.evtlist.Data{row,3} = 'unclear';
            case {'delete'}
              app.ui.tbl.evtlist.Data{row,3} = 'delete';
            case {'backquote'}
              app.ui.tbl.evtlist.Data{row,3} = '~';
            otherwise
              return;
              %           case {'1','2','3','4','5','6','7','8','9','0','backquote'}
              %           otherwise       % clear response type
              %             app.ui.tbl.evtlist.Data{row,3} = ' ';
          end
          event.NewData = app.ui.tbl.evtlist.Data{row,3};
          app.updateResponseType(event);
        end
      end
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
      try
        if app.dirty_flag || strcmp(app.ui.btn.savecfg.Enable,'on')
          resp = questdlg( ...
            'Onset list will be lost. Continue?', 'Close', ...
            'Close Figure', 'Cancel', 'Cancel');
          confirmed = strcmp(resp,'Close Figure');
        end
      end
    end

    function fillUIExpInfo(app)

      % Figure name
      figname = [char(app.recdat.recname), ' - ', app.VERSION];
      if app.mode ~= "Normal"
        figname = [figname, ': ', char(app.mode)];
      end
      app.ui.fig.Name = figname;

      % Meta data
      app.ui.txt.mouse.String     = app.tdtdat.expcfg_ini.ExpInfo.Mouse;
      app.ui.txt.bank.String      = app.tdtdat.info.bank;
      app.ui.txt.expdate.String   = app.tdtdat.info.date;
      app.ui.txt.expproc.String   = app.tdtdat.info.Experiment;
      app.ui.txt.expnotes.String  = app.tdtdat.notes;

      proclist = [app.tdtdat.expcfg_ini.ExpInfo.StimProtocol, sunlab.tdt.getExpProtocol(app.tdtdat), app.PROTOCOL_OPTIONS];
      proclist = unique(proclist,'stable');
      app.ui.lst.stimproc.Model = javax.swing.DefaultComboBoxModel(proclist);

      % Disable callback and update item
      tmp = app.ui.lst.stimproc.ActionPerformedCallback;
      app.ui.lst.stimproc.ActionPerformedCallback = [];
      app.ui.lst.stimproc.SelectedItem = app.tdtdat.expcfg_ini.ExpInfo.StimProtocol;
      app.ui.lst.stimproc.ActionPerformedCallback = tmp;

      % Fill in mouse info
      app.updateMouse();

      % extract start time
      blkname_split = split(app.tdtdat.info.blockname,'-');
      exptime = blkname_split{end};
      app.ui.txt.exptime.String = [exptime(1:2),':',exptime(3:4)];

      % segment navigator
      if ~isempty(app.tdtdat.info.segment) && size(app.tdtdat.info.segtimes,1) > 1
        if (app.tdtdat.info.segment - 'a') > 0
          app.ui.btn.navsegprev.String = char(app.tdtdat.info.segment - 1);
        else
          app.ui.btn.navsegprev.String = '-';
        end
        if (app.tdtdat.info.segment - 'a') < size(app.tdtdat.info.segtimes,1)-1
          app.ui.btn.navsegnext.String = char(app.tdtdat.info.segment + 1);
        else
          app.ui.btn.navsegnext.String = '-';
        end
      end

      recdur = seconds(Inf);
      if isfield(app.tdtdat.info,'duration')
        recdur = duration(app.tdtdat.info.duration,'Format','dd:hh:mm:ss');
        app.ui.txt.expdur.String = sprintf('%.2f',hours(recdur));
      else
        streamfields = fieldnames(app.tdtdat.streams);
        eegfield = streamfields(startsWith(streamfields,'EEG'));
        if isempty(eegfield)
          app.ui.txt.expdur.String = '';
        else
          recdur = size(app.tdtdat.streams.(eegfield{1}).data,2) / app.tdtdat.streams.(eegfield{1}).fs;
          recdur = seconds(recdur);
          app.ui.txt.expdur.String  = sprintf('%.2f',hours(recdur));
          app.tdtdat.info.duration  = datestr(recdur,'dd:hh:MM:ss');
        end
      end

      [~,blkname] = fileparts(app.recdat.tdtfolder);
      app.ui.txt.blkname.String = blkname;
      if isempty(blkname) || blkname == ""
        app.ui.txt.blkname.String = app.tdtdat.info.blockname;
      end

      % Review tag drop-down
      revidx = strcmpi(erase(app.ui.lst.review.String,' '), app.tdtdat.expcfg_ini.ExpInfo.ReviewTag);
      if ~any(revidx)
        app.ui.lst.review.Value = 1;
      else
        app.ui.lst.review.Value = find(revidx);
      end

      % Fill in seizure/epoch list
      eptable = table();
      if isfield(app.tdtdat.epocs,'Brst')
        eptable.Ep   = (1:numel(app.tdtdat.epocs.Brst.onset))';
        eptable.Time = app.tdtdat.epocs.Brst.onset(:);
      elseif isfield(app.tdtdat.info,'duration')
        recstart = floor(app.tdtdat.time_ranges(1)/3600) + 1;
        if ~isinf(app.tdtdat.time_ranges(2))
          recend = ceil(app.tdtdat.time_ranges(2)/3600);
        else
          recend = ceil(hours(recdur));
        end
        eptable.Ep   = (recstart:recend)';
        eptable.Time = 3600*(eptable.Ep-1);
        app.ui.tbl.evtlist.ColumnName{1} = 'Hr';
      else
        eptable.Ep   = 1;
        eptable.Time = 3600*(eptable.Ep-1);
        app.ui.tbl.evtlist.ColumnName{1} = 'Hr';
      end
      eptable.Response(:) = {' '};
      eptable.RS      = -ones(height(eptable),1);
      eptable.Scorer(:) = "";
      eptable.hasSnip = false(height(eptable),1);
      eptable.inDB    = false(height(eptable),1);
      eptable.inPlot  = eptable.Time >= app.tdtdat.time_ranges(1) & eptable.Time <= app.tdtdat.time_ranges(2);
      eptable.SzID(:) = "";
      eptable.rs_original = eptable.RS;
      app.updateEventTable(eptable);

    end

    function initUI(app)

      sunlabroot = which('sunlab.app.RecViewer');
      sunlabroot = fileparts(fileparts(sunlabroot));
      addpath(fullfile(sunlabroot,'icons'));

      app.ui = struct();
      ui.fig = figure('Name',['Rec - ', app.VERSION], ...
        'NumberTitle','off','MenuBar','none','Toolbar','none', ...
        'WindowKeyPressFcn', @app.processHotKey, 'CloseRequestFcn', @app.closeFig);
      ui.fig.Position(2)   = 50; %ui.fig.Position(2) + ui.fig.Position(4) - app.FIGSIZE(2);
      ui.fig.Position(3:4) = app.FIGSIZE;

      warning off
      ui.lay.main      = uix.VBox    ('Parent', ui.fig,      'Padding', 20, 'Spacing', 10);
      ui.lay.mainmeta  = uix.VBox    ('Parent', ui.lay.main, 'Padding',  0, 'Spacing',  5);
      ui.lay.mainplots = uix.VBoxFlex('Parent', ui.lay.main, 'Padding',  0, 'Spacing', 24);
      ui.lay.main.Heights = [70, -1];

      ui.lay.mainnav  = uix.HBox ('Parent', ui.lay.mainplots, 'Padding',  0, 'Spacing',  30);
      ui.lay.mainzoom = uix.HBox ('Parent', ui.lay.mainplots, 'Padding',  0, 'Spacing',  15);
      ui.lay.mainplots.Heights = [-2, -6];

      warning on
      app.ui = ui;

      app.initUIMetaHeader();
      app.initUINavPan();
      app.initUIZoomPan();
      app.initUIEventsList();

    end


    function initUIMetaHeader(app)
      warning off
      ui = app.ui;

      % Overall layout
      ui.lay.metarow1 = uix.HBox('Parent', ui.lay.mainmeta, 'Padding', 0, 'Spacing', 5);
      ui.lay.metarow2 = uix.HBox('Parent', ui.lay.mainmeta, 'Padding', 0, 'Spacing', 5);
      %       ui.lay.metarow3 = uix.HBox('Parent', ui.lay.mainmeta, 'Padding', 0, 'Spacing', 5);
      ui.lay.mainmeta.Heights = [22, 22];

      % Row 1
      uix.Empty  ('Parent', ui.lay.metarow1);
      ui.txt.mouse     = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'edit', 'String', '', ...
        'Callback', @app.enableExpCfgSave, app.HIGHLIGHT_TEXT{:}, 'ForegroundColor', [1 1 0.8]);
      ui.txt.bank      = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'edit', 'String', '', 'Enable', 'inactive');
      uix.Empty  ('Parent', ui.lay.metarow1);
      ui.lab.blkname   = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'text', 'String', 'Block Name:', app.LABEL_STYLE{:});
      ui.txt.blkname   = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'edit', 'String', '',            'Enable', 'inactive');
      ui.txt.expdate   = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'edit', 'String', '',            'Enable', 'inactive');
      ui.txt.exptime   = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'edit', 'String', '',            'Enable', 'inactive');
      ui.txt.expdur    = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'edit', 'String', '',            'Enable', 'inactive');
      ui.lab.expdur    = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'text', 'String', 'hrs',         'HorizontalAlignment', 'left');
      ui.lab.stimproc  = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'text', 'String', 'Exp/Stim Protocol:', app.LABEL_STYLE{:});
      ui.txt.expproc   = uicontrol  ('Parent', ui.lay.metarow1, 'Style', 'edit', 'String', '',            'Enable', 'inactive');
      ui.lst.stimproc  = uicomponent('Parent', ui.lay.metarow1, 'Style', 'JComboBox', 'Editable', 1, ...
        'ActionPerformedCallback', @app.enableExpCfgSave);
      %, 'StateChangedCallback',  @app.enableExpCfgSave);
      ui.lay.metarow1.Widths = [25, 150, 30, 95, -4, -9, -2, -1, 40, 20, 115, -3, 115];

      % Row 2
      ui.btn.editmouse = uicontrol  ('Parent', ui.lay.metarow2, 'Style', 'pushbutton', 'CData', loadicon('guideicon.gif'), ...
        'Callback', @app.openMouseViewer, 'BackgroundColor', [0 0 0], 'Tooltip', 'Open MouseViewer');
      ui.txt.implant   = uicontrol  ('Parent', ui.lay.metarow2, 'Style', 'edit', 'String', '[Implant]',   'Enable', 'inactive', app.HIGHLIGHT_TEXT{:}, 'FontSize', 8);
      ui.txt.mgroup    = uicontrol  ('Parent', ui.lay.metarow2, 'Style', 'edit', 'String', '[Exp Group]', 'Enable', 'inactive', app.HIGHLIGHT_TEXT{:}, 'FontSize', 8);
      uix.Empty  ('Parent', ui.lay.metarow2);
      ui.lab.expnotes  = uicontrol  ('Parent', ui.lay.metarow2, 'Style', 'text', 'String', 'Notes:',       app.LABEL_STYLE{:});
      ui.txt.expnotes  = uicontrol  ('Parent', ui.lay.metarow2, 'Style', 'edit', 'String', '', ...
        'Callback', @app.enableExpCfgSave, 'BackgroundColor', [1 1 0.8], 'HorizontalAlignment', 'left');
      ui.lst.review    = uicontrol  ('Parent', ui.lay.metarow2, 'Style', 'popupmenu', 'String', app.REVIEW_OPTIONS, ...
        'Callback', @(~,~) app.saveExpCfg("header"), 'FontAngle', 'italic', 'BackgroundColor', [1 1 0.8]);
      ui.btn.savecfg   = uicontrol  ('Parent', ui.lay.metarow2, 'Style', 'pushbutton', 'CData',  loadicon('file_save.png'),  ...
        'Callback', @(~,~) app.saveExpCfg("header"), 'Enable', 'off');
      ui.lay.metarow2.Widths = [25, 150, 220, 124, -1, -5, 85, 25];

      ui.mnu.savecfg  = uicontextmenu(app.ui.fig);
      ui.mui.fullcfg  = uimenu(ui.mnu.savecfg, 'Text', 'Open full experiment config and save ...', 'MenuSelectedFcn', @(~,~) app.saveExpCfg("full"));
      ui.btn.savecfg.ContextMenu = ui.mnu.savecfg;

      proclist = string(app.PROTOCOL_OPTIONS(:));
      ui.lst.stimproc.Model = javax.swing.DefaultComboBoxModel(proclist);
      ed = get(ui.lst.stimproc.Editor,'EditorComponent');
      fn = get(ed.getFont);
      ed.setOpaque(1);
      ed.setBackground(javax.swing.plaf.ColorUIResource(1, 1, 0.8));
      ed.setFont(javax.swing.plaf.FontUIResource(fn.Family, fn.Style, 11));

      app.ui = ui;
      warning on
    end

    function initUINavPan(app)
      ui = app.ui;

      % Nav buttons
      ui.lay.navleft  = uix.VBox     ('Parent', ui.lay.mainnav, 'Padding', 0, 'Spacing', 5);
      ui.lay.navplots = uix.VBoxFlex ('Parent', ui.lay.mainnav, 'Padding', 0, 'Spacing', 5);
      ui.lay.navright = uix.VBox     ('Parent', ui.lay.mainnav, 'Padding', 0, 'Spacing', 5);
      ui.lay.mainnav.Widths = [25 -1 25];

      ui.btn.navsegprev = uicontrol  ('Parent', ui.lay.navleft, 'Style', 'pushbutton', 'String', '-', 'Callback', @app.loadNewSeg, 'Enable','off', 'Tooltip', 'Load previous segment');
      ui.btn.navleft    = uicontrol  ('Parent', ui.lay.navleft, 'Style', 'pushbutton', 'String', '<');
      ui.lay.navleft.Heights = [25 -1];

      ui.btn.navsegnext = uicontrol  ('Parent', ui.lay.navright, 'Style', 'pushbutton', 'String', '-', 'Callback', @app.loadNewSeg, 'Enable', 'off', 'Tooltip', 'Load next segment');
      ui.btn.navright   = uicontrol  ('Parent', ui.lay.navright, 'Style', 'pushbutton', 'String', '>');
      ui.lay.navright.Heights = [25 -1];

      % Nav plots
      ui.ax.navstim   = app.initax(ui.lay.navplots, 0, -15, app.AXES_STYLE{:}, 'XAxisLocation', 'top');
      ui.ax.naveeg    = app.initax(ui.lay.navplots, 0,   0, app.AXES_STYLE{:}, ...
        'Tag', 'NavEEG', 'ButtonDownFcn', @app.processAxClick);
      ui.ax.navspc    = app.initax(ui.lay.navplots, 0,   0, app.AXES_STYLE{:}, 'Visible', 'off', ...
        'Tag', 'NavSpectro', 'ButtonDownFcn', @app.processAxClick);
      ui.ax.navpow    = app.initax(ui.lay.navplots, 0,  15, app.AXES_STYLE{:}, ...
        'Tag', 'NavPower', 'ButtonDownFcn', @app.processAxClick);
      ui.lay.navplots.Heights = [20, -3 -1 25];

      % Callback
      ui.btn.navleft.Callback  = {@app.xshiftAx, ui.ax.navstim, -0.5};
      ui.btn.navright.Callback = {@app.xshiftAx, ui.ax.navstim, 0.5};

      app.ui = ui;
    end

    function initUIEventsList(app)
      ui = app.ui;
  
      % Progress buttons
      ui.lay.pbar     = uix.HBox  ('Parent', ui.lay.evtlist, 'Padding', 0, 'Spacing', 5);
      ui.box.pbar(1)  = uicontrol ('Parent', ui.lay.pbar, 'Style', 'edit', 'BackgroundColor', 'w', 'Enable', 'inactive');
      ui.box.pbar(2)  = uicontrol ('Parent', ui.lay.pbar, 'Style', 'edit', 'BackgroundColor', 'w', 'Enable', 'inactive');
      ui.box.pbar(3)  = uicontrol ('Parent', ui.lay.pbar, 'Style', 'edit', 'BackgroundColor', 'w', 'Enable', 'inactive');
      ui.box.pbar(4)  = uicontrol ('Parent', ui.lay.pbar, 'Style', 'edit', 'BackgroundColor', 'w', 'Enable', 'inactive');
      ui.box.pbar(5)  = uicontrol ('Parent', ui.lay.pbar, 'Style', 'edit', 'BackgroundColor', 'w', 'Enable', 'inactive');
      ui.box.pbar(6)  = uicontrol ('Parent', ui.lay.pbar, 'Style', 'edit', 'BackgroundColor', 'w', 'Enable', 'inactive');
      ui.lay.pbar.Widths = -1*ones(1,6);

      % Seizure list
      ui.lay.szbtns   = uix.HBox  ('Parent', ui.lay.evtlist, 'Padding', 0, 'Spacing', 5);
      uix.Panel ('Parent', ui.lay.evtlist, 'BackgroundColor', 'k');
      ui.tbl.evtlist  = uitable   ('Parent', ui.lay.evtlist, 'Tag', 'EpochTable', 'RowName', [], ...
        'ColumnName',     {'Ep','Time','Response','RS','Snip'}, ...
        'ColumnWidth',    {25, 45, 100, 45, 45}, ...
        'ColumnEditable', [false false true true false], ...
        'ColumnFormat',   {[], [], app.RESPONSE_OPTIONS, app.RACINE_OPTIONS, 'logical'}, ...
        'CellSelectionCallback', @app.SzTableSelected, ...
        'CellEditCallback',      @app.SzTableChanged);
      cm  = uicontextmenu(ui.fig);
      uimenu(cm, 'Text', 'Play video from Marker', 'MenuSelectedFcn', @app.openavi);
      ui.tbl.evtlist.ContextMenu = cm;
      ui.lay.evtlist.Heights = [10, 50 1 -1];

      ui.lay.savedb = uix.HBox  ('Parent', ui.lay.szbtns, 'Padding', 1, 'Spacing', 0, 'BackgroundColor', [0.55 0.55 0.55]);
      ui.txt.savedb = uicontrol ('Parent', ui.lay.savedb, 'Style', 'text', 'FontSize', 8);
      ui.btn.savedb = uicontrol ('Parent', ui.lay.szbtns, 'Style', 'pushbutton', 'CData', loadicon('Export_16.png'), 'Enable', 'off', ...
        'BackgroundColor', [0.7 1 0.7], 'Callback', @(~,~) app.export2Db, 'Tooltip', 'Save seizure and reponse type list');
      ui.lay.szbtns.Widths = [-1 50];
      app.centerTextControl(ui.txt.savedb);
      app.updateSaveProgress("nodb");

      % Create additional save options
      ui.mnu.savedb  = uicontextmenu(app.ui.fig);
      ui.mui.saverex = uimenu(ui.mnu.savedb, 'Text', 'Save and Re-extract existing seizures', 'MenuSelectedFcn', @(~,~) app.export2Db("re-extract"));
      ui.mui.saverex = uimenu(ui.mnu.savedb, 'Text', 'Customized options', 'MenuSelectedFcn', @(~,~) app.export2Db("custom"));
      ui.btn.savedb.ContextMenu = ui.mnu.savedb;

      app.ui = ui;      
    end
    
    function initUIZoomPan(app)
      ui = app.ui;

      % Main layout
      ui.lay.zoomplots = uix.VBoxFlex ('Parent', ui.lay.mainzoom, 'Padding', 0, 'Spacing', 5);
      ui.lay.pltctrls  = uix.VBox     ('Parent', ui.lay.mainzoom);
      %       ui.lay.zmspacer  = uix.VBox     ('Parent', ui.lay.mainzoom, 'Padding', 0, 'Spacing', 5);
      ui.lay.evtlist    = uix.VBox    ('Parent', ui.lay.mainzoom, 'Padding', 0, 'Spacing', 7);
      ui.lay.mainzoom.Widths = [-1 80, 280];

      % Zoomed plots
      % BUttodnDown interferes with axes zoom/pan interactions
      ui.ax.zoomstim = app.initax(ui.lay.zoomplots, 55,  0, app.AXES_STYLE{:}, 'XTickMode', 'auto', ...
        'Visible', 'off', 'ButtonDownFcn', @(s,e) app.processAxClick(s,e,"double"));
      ui.ax.zoomeeg  = app.initax(ui.lay.zoomplots, 55, 15, app.AXES_STYLE{:}, 'XTickMode', 'auto', ...
        'Tag', 'ZoomEEG'); %, 'ButtonDownFcn', @(s,e) app.processAxClick(s,e,"double"));
      ui.ax.zoompls  = app.initax(ui.lay.zoomplots, 55, 15, app.AXES_STYLE{:}, 'XTickMode', 'auto', ...
        'Tag', 'ZoomPulso', 'Color', 'k'); %, 'ButtonDownFcn', @(s,e) app.processAxClick(s,e,"double"));
      ui.ax.zoomspc  = app.initax(ui.lay.zoomplots, 55,  1, app.AXES_STYLE{:}, 'XTickMode', 'auto', ...
        'Tag', 'ZoomSpectro'); %, 'ButtonDownFcn', @(s,e) app.processAxClick(s,e,"double"));
      ui.lay.zoomplots.Heights = [10, -2 0 -1];
      %       h = pan;
      %       h.ButtonDownFilter = @app.axMouseClickFilter;
      %       h = zoom;
      %       h.ButtonDownFilter = @app.axMouseClickFilter;

      % Plot controls
      cmap = lines(18);
      ui.btn.eegsrc   = uicontrol ('Parent', ui.lay.pltctrls, 'Style', 'togglebutton', 'String', 'TDT Filtered', ...
        'Tooltip', 'Toggle to show Raw TDT EEG', 'BackgroundColor', 'w', 'ForegroundColor', 'k', 'Callback', @app.toggleRawEEG);
      ui.spc.pltctrls = uix.Empty ('Parent', ui.lay.pltctrls);
      for cc = 1:18
        chlabel = ['Ch',num2str(cc)];
        ui.btn.ch{cc} = uicontrol ('Parent', ui.lay.pltctrls, 'Style', 'pushbutton', 'String', chlabel, ...
          'UserData', 1, 'BackgroundColor', cmap(cc,:), 'ForegroundColor', 'w', 'Callback', @app.toggleEEG);
        ui.btn.ch{cc}.ContextMenu  = app.getEEGContextMenu(chlabel);
      end

      ui.btn.gcamp    = uicontrol ('Parent', ui.lay.pltctrls, 'Style', 'pushbutton', 'String', 'G1', ...
        'UserData', 1, 'BackgroundColor', cmap(1,:).^0.5, 'ForegroundColor', 'w', 'Callback', @app.toggleEEG);
      ui.btn.gcamp2   = uicontrol ('Parent', ui.lay.pltctrls, 'Style', 'pushbutton', 'String', 'G2', ...
        'UserData', 1, 'BackgroundColor', cmap(5,:).^0.5, 'ForegroundColor', 'w', 'Callback', @app.toggleEEG);
      ui.btn.rcamp    = uicontrol ('Parent', ui.lay.pltctrls, 'Style', 'pushbutton', 'String', 'R1', ...
        'UserData', 1, 'BackgroundColor', cmap(2,:).^0.5, 'ForegroundColor', 'w', 'Callback', @app.toggleEEG);
      ui.btn.rcamp2   = uicontrol ('Parent', ui.lay.pltctrls, 'Style', 'pushbutton', 'String', 'R2', ...
        'UserData', 1, 'BackgroundColor', cmap(3,:).^0.5, 'ForegroundColor', 'w', 'Callback', @app.toggleEEG);
      ui.btn.ph = {ui.btn.gcamp, ui.btn.gcamp2, ui.btn.rcamp, ui.btn.rcamp2};
      ui.lay.pltctrls.Heights = [25, 5, 22*ones(1,22)];

      ui.btn.gcamp.ContextMenu  = app.getPhotomContextMenu('GCa');
      ui.btn.gcamp2.ContextMenu = app.getPhotomContextMenu('GCa2');
      ui.btn.rcamp.ContextMenu  = app.getPhotomContextMenu('RCa');
      ui.btn.rcamp2.ContextMenu = app.getPhotomContextMenu('RCa2');

      mnu = uicontextmenu(app.ui.fig);
      ui.mnu.cmr = uimenu(mnu, 'Text', 'Remove Common Signal', 'MenuSelectedFcn', @app.setCommonSignalMode, 'Checked', 'off');
      ui.btn.eegsrc.ContextMenu = mnu;

      app.ui = ui;
    end

    function flag = axMouseClickFilter(app, src, evt)
      flag = ~ismember(src, [app.ui.ax.zoomstim, app.ui.ax.zoomeeg, app.ui.ax.zoompls, app.ui.ax.zoomeeg, app.ui.ax.zoomspc]);
    end

    function mnu = getEEGContextMenu(app, label)
      mnu = uicontextmenu(app.ui.fig);
      uimenu(mnu, 'Text', 'Scale ++', 'MenuSelectedFcn', {@app.scaleEEG, label, 4});
      uimenu(mnu, 'Text', 'Scale +',  'MenuSelectedFcn', {@app.scaleEEG, label, 2});
      uimenu(mnu, 'Text', 'Scale -',  'MenuSelectedFcn', {@app.scaleEEG, label, 1/2});
      uimenu(mnu, 'Text', 'Scale --', 'MenuSelectedFcn', {@app.scaleEEG, label, 1/4});
      chmenu = uimenu(mnu, 'Text', 'Channel Label', 'Separator', 'on');
      uimenu(chmenu, 'Text', '', 'MenuSelectedFcn', {@app.setChannelLabel, label, ''})
      for ii = 1:numel(app.EEGLABEL_OPTIONS)
        uimenu(chmenu, 'Text', app.EEGLABEL_OPTIONS{ii}, 'MenuSelectedFcn', {@app.setChannelLabel, label, app.EEGLABEL_OPTIONS{ii}})
      end
      uimenu(chmenu, 'Text', '~', 'MenuSelectedFcn', {@app.setChannelLabel, label, '~'})
    end

    function mnu = getPhotomContextMenu(app, label)
      mnu = uicontextmenu(app.ui.fig);
      uimenu(mnu, 'Text', 'Scale ++', 'MenuSelectedFcn', {@app.scaleEEG, label, 4});
      uimenu(mnu, 'Text', 'Scale +',  'MenuSelectedFcn', {@app.scaleEEG, label, 2});
      uimenu(mnu, 'Text', 'Scale -',  'MenuSelectedFcn', {@app.scaleEEG, label, 1/2});
      uimenu(mnu, 'Text', 'Scale --', 'MenuSelectedFcn', {@app.scaleEEG, label, 1/4});
      chmenu = uimenu(mnu, 'Text', 'Channel Label', 'Separator', 'on');
      uimenu(chmenu, 'Text', '', 'MenuSelectedFcn', {@app.setChannelLabel, label, ''})
      for ii = 1:numel(app.PHLABEL_OPTIONS)
        uimenu(chmenu, 'Text', app.PHLABEL_OPTIONS{ii}, 'MenuSelectedFcn', {@app.setChannelLabel, label, app.PHLABEL_OPTIONS{ii}})
      end
    end

    function mui = addMarkerContextMenus(app, ax)
      cm = ax.ContextMenu;

      mui.mvmark    = uimenu(cm, 'Text', 'Move marker to here',         'MenuSelectedFcn', @app.setZoomMarker);
      mui.marknplay = uimenu(cm, 'Text', 'Move & Play video from here', 'MenuSelectedFcn', @(s,e) cellfun(@(f) feval(f,s,e), {@app.setZoomMarker, @app.openavi}));
      mui.video     = uimenu(cm, 'Text', 'Play video from Marker',      'MenuSelectedFcn', @app.openavi);

      mui.subevt     = uimenu(cm, 'Text', 'Add Event', 'Separator','on');
      mui.addevt(1)  = uimenu(mui.subevt, 'Text', '(S) Seizure (+snip)',                  'MenuSelectedFcn', {@app.addEvent,"seizure", true},          'Enable', 'off');
      mui.addevt(2)  = uimenu(mui.subevt, 'Text', '(E) Electrographic seizure (no snip)', 'MenuSelectedFcn', {@app.addEvent,"electrographic", false},  'Enable', 'off');
      mui.addevt(3)  = uimenu(mui.subevt, 'Text', 'Possible seizure (no snip)',           'MenuSelectedFcn', {@app.addEvent,"possible", false},        'Enable', 'off');
      mui.addevt(4)  = uimenu(mui.subevt, 'Text', 'After discharge (+snip)',              'MenuSelectedFcn', {@app.addEvent,"oad", true},              'Enable', 'off');
      mui.addevt(5)  = uimenu(mui.subevt, 'Text', 'Interictal spiking (no snip)',         'MenuSelectedFcn', {@app.addEvent,"iis", false},             'Enable', 'off');
      mui.addevt(6)  = uimenu(mui.subevt, 'Text', 'Unclear event (no snip)',              'MenuSelectedFcn', {@app.addEvent,"unclear", false},         'Enable', 'off');
      mui.addevt(7)  = uimenu(mui.subevt, 'Text', 'SysKA injection (no snip)',            'MenuSelectedFcn', {@app.addEvent,"syska", false},           'Enable', 'off');
      mui.addevt(8)  = uimenu(mui.subevt, 'Text', 'Status epilepticus (no snip)',         'MenuSelectedFcn', {@app.addEvent,"status_ep", false},       'Enable', 'off');
      mui.addevt(9)  = uimenu(mui.subevt, 'Text', 'Mouse died (no snip)',                 'MenuSelectedFcn', {@app.addEvent,"death", false},           'Enable', 'off');
      mui.addevt(10) = uimenu(mui.subevt, 'Text', 'Custom event (no snip)',               'MenuSelectedFcn', {@app.addEvent,"custom", false},          'Enable', 'off', 'separator', 'on');
      mui.addevt(11) = uimenu(mui.subevt, 'Text', 'Custom event (+snip)',                 'MenuSelectedFcn', {@app.addEvent,"custom", true},           'Enable', 'off');

      cm.Children = cm.Children([5:end 1 2 3 4]);
      cm.Children(end-4).Separator = 'On';
      cm.Children(end-3).Separator = 'On';
    end

    function ax = initax(app, parent, leftpad, botpad, varargin)
      if botpad >= 0
        axpad = uix.Grid ('Parent', parent, 'Padding',  0, 'Spacing', 0);
        uix.Empty('Parent', axpad,  'Visible', 'off');
        uix.Empty('Parent', axpad,  'Visible', 'off');
        ax    = axes     ('Parent', axpad,  app.AXES_STYLE{:}, varargin{:});
        axpad.Widths  = [leftpad -1];
        axpad.Heights = [-1 botpad];
      elseif botpad < 0
        toppad = abs(botpad);
        axpad = uix.Grid ('Parent', parent, 'Padding',  0, 'Spacing', 0);
        uix.Empty('Parent', axpad,  'Visible', 'off');
        uix.Empty('Parent', axpad,  'Visible', 'off');
        uix.Empty('Parent', axpad,  'Visible', 'off');
        ax    = axes     ('Parent', axpad,  app.AXES_STYLE{:}, varargin{:});
        axpad.Widths  = [leftpad -1];
        axpad.Heights = [toppad -1];
      end
    end

    function loadDBSeizures(app)
      if isempty(app.db), return; end
      szdb        = struct();
      trange      = app.tdtdat.time_ranges;
      szdb.expid  = app.db.findExpID(app.tdtdat);
      %       szdb.szlist = app.db.getExpSeizureList(szdb.expid, trange);
      szdb.szlist = app.db.getExpSeizureList(szdb.expid);
      szdb.szlist.inPlot = szdb.szlist.DivergentPoint__sec > app.tdtdat.time_ranges(1) & ...
        szdb.szlist.EndTime__sec        < app.tdtdat.time_ranges(2);
      app.szdb = szdb;
    end

    function SzTableSelected(app, src, event)
      if ~isempty(event.Indices)
        app.szlist_selcell = event.Indices;
        app.setZoomMarker(src,event);
      end
    end

    function SzTableChanged(app, src, event)
      if isempty(event.Indices), return; end
      row = event.Indices(1);
      if ~app.ui.tbl.evtlist.UserData.inPlot(row)
        errordlg('Edits to event outside plotted range is not allowed.','Error');
        app.ui.tbl.evtlist.Data{event.Indices(1),event.Indices(2)} = event.PreviousData;
        return;
      end
      if event.Indices(2) == 3
        app.updateResponseType(event)
      elseif event.Indices(2) == 4
        app.updateRacineScore(event)
      end
    end

    function updateResponseType(app, event)
      
  % FIXME: Change or delete inDB response type

      eptable = app.ui.tbl.evtlist.UserData;
      idx = event.Indices(1);

      % Database entries: Need to delete seizure if non-snip response selected
      if eptable.inDB(idx) && ...
          (~strcmp(event.NewData,'seizure') && ~startsWith(event.NewData,'snip'))

        resp = questdlg('Snippet data and seizure table entries will be deleted.','Change Response Type','Yes','Cancel','Cancel');
        if strcmp(resp,'Yes')
          pbar   = waitbar(0.5, 'Deleting seizure files ...', 'WindowStyle', 'modal');
          szid   = eptable.SzID(idx);
          szlock = app.db.lockSeizureFile(szid, randi(999999), true);
          isok   = false;
          if ~isempty(szlock)
            isok = app.db.deleteSeizure(szid);
          end
          close(pbar);

          if isok
            msgbox(sprintf('%s deleted.',szid),'Delete Seizure','modal');
            if strcmp(event.NewData, 'delete')
              app.deleteEvent(event.Indices);
              return;
            end
          else
            errordlg(sprintf('Problems deleting %s. Maybe, get Spencer?',szid),'Delete Seizure');
            app.ui.tbl.evtlist.Data{event.Indices(1),3} = event.PreviousData;
            return;
          end
        else
          app.ui.tbl.evtlist.Data{event.Indices(1),3} = event.PreviousData;
          return;
        end

        % Delete an new entry from the current session
      elseif strcmp(event.NewData, 'delete')
        msg  = sprintf('Delete entry at Time = %ds?',round(eptable.Time(idx)));
        resp = questdlg(msg, 'Delete', 'Yes', 'No', 'No');
        if ~strcmp(resp,'Yes')
          app.ui.tbl.evtlist.Data{event.Indices(1),3} = event.PreviousData;
          return
        end
        app.deleteEvent(event.Indices);
        %         ep1  = eptable(eptable.Ep == eptable.Ep(idx),:);
        %         eptable(idx,:) = [];
        %
        %         % restore epoch/hour reference if the only entry was deleted
        %         if height(ep1) == 1 && ep1.Ep ~= 0
        %           warning off
        %           eptable.Ep(end+1) = ep1.Ep;
        %           eptable.Response{end} = ' ';
        %           eptable.RS(end)   = -1;
        %           warning on
        %           if isfield(app.tdtdat.epocs,'Brst')
        %             eptable.Time(end) = app.tdtdat.epocs.Brst.onset(ep1.Ep);
        %           else
        %             eptable.Time(end) = 3600*(ep1.Ep-1);
        %           end
        %           eptable = sortrows(eptable,'Time');
        %         end
        %         app.dirty_flag = true;
        %         app.updateEventTable(eptable, event.Indices);
        return;
      end

      % All other response type re-selections
      eptable.Response{idx} = event.NewData;
      eptable.hasSnip(idx)  = false;
      switch event.NewData
        case {'electrographic'}
          eptable.RS(idx)      = 0;
        case {'seizure'}
          eptable.hasSnip(idx) = true;
        case {'oad (snip)','opd (snip)','snip-stim'}
          eptable.RS(idx)      = -9;
          eptable.hasSnip(idx) = true;

        otherwise
          eptable.RS(idx)      = -1;
      end

      app.dirty_flag = true;
      app.ui.tbl.evtlist.Data{idx,4} = eptable.RS(idx);
      app.ui.tbl.evtlist.Data{idx,5} = eptable.hasSnip(idx);
      app.ui.tbl.evtlist.UserData = eptable;
      app.plotEventMarker(eptable);
      %       app.updateEventTable(eptable, event.Indices);
    end

    function eptable = deleteEvent(app, idx)
      eptable = app.ui.tbl.evtlist.UserData;
      ep1 = eptable(idx(1),:);
      eptable(idx(1),:) = [];

      % restore epoch/hour reference if the only entry was deleted
      if sum(eptable.Ep == ep1.Ep) == 0 && ep1.Ep ~= 0
        warning off
        eptable.Ep(end+1) = ep1.Ep;
        eptable.Response{end} = ' ';
        eptable.RS(end)   = -1;
        warning on
        if isfield(app.tdtdat.epocs,'Brst')
          eptable.Time(end) = app.tdtdat.epocs.Brst.onset(ep1.Ep);
        else
          eptable.Time(end) = 3600*ep1.Ep;
        end
        eptable.inPlot(end) = eptable.Time(end) >= app.tdtdat.time_ranges(1) & eptable.Time(end) <= app.tdtdat.time_ranges(2);
        eptable = sortrows(eptable,'Time');
      end
      app.dirty_flag = true;
      app.updateEventTable(eptable, idx);
    end

    function updateRacineScore(app, event)
      eptable = app.ui.tbl.evtlist.UserData;
      idx = event.Indices(1);
      newrs = str2double(strtok(event.EditData));
      eptable.RS(idx) = newrs;
      app.dirty_flag = true;
      app.updateEventTable(eptable, event.Indices);
    end

    function updateEventTable(app, eptable, selidx)
      % FIXME: this adds too much delay, streamline

      if exist('eptable','var')
        eptable_ = eptable(:,{'Ep','Time','Response','RS','hasSnip'});
        eptable_.Time = round(eptable_.Time);
        eptable_.Ep   = string(eptable_.Ep);
        eptable_.Ep(eptable.inDB)    = eptable_.Ep(eptable.inDB) + "*";
        eptable_.Ep(~eptable.inPlot) = "." + eptable_.Ep(~eptable.inPlot);
        eptable_.Ep   = cellstr(eptable_.Ep);
        app.ui.tbl.evtlist.Data = table2cell(eptable_);
        app.ui.tbl.evtlist.UserData = eptable;
        app.ui.tbl.evtlist.BackgroundColor = [1 1 1];
        custom_resp = setdiff(eptable_.Response, app.ui.tbl.evtlist.ColumnFormat{3});
        if ~isempty(custom_resp)
          app.ui.tbl.evtlist.ColumnFormat{3} = [custom_resp(:); app.ui.tbl.evtlist.ColumnFormat{3}(:)]';
        end
      else
        eptable = app.ui.tbl.evtlist.UserData;
      end

      % Update scroll
      if exist('selidx','var')
        % disable callback
        cb = app.ui.tbl.evtlist.CellSelectionCallback;
        app.ui.tbl.evtlist.CellSelectionCallback = [];

        % Select cell programmatically        
        app.selectEventTableCell(selidx);
        %         scroll(app.ui.tbl.evtlist,'cell',selidx);

        % enable callback
        app.ui.tbl.evtlist.CellSelectionCallback = cb;
      end

      app.plotEventMarker(eptable);

    end

    function plotEventMarker(app, eptable)

      resp  = string(strtrim(eptable.Response));

      % Plot location of seizures
      issz  = ismember(resp, {'seizure','electrographic'});
      szval = eptable.Time(issz);
      xdata = szval;
      ydata = 0.7*ones(size(szval));
      cdata = repmat([1 0 0], numel(szval), 1);

      % Set database events
      dbmask = eptable.inDB(issz);
      cdata(dbmask,:) = repmat([0 0.7 0], sum(dbmask), 1);

      % Non-seizure events
      isevt = resp ~= "" & ~issz;
      evt   = eptable.Time(isevt);
      xdata2 = evt;
      ydata2 = 0.3*ones(size(evt));
      cdata2 = repmat([0.7 0.7 0.7], numel(evt), 1);
      dbmask = eptable.hasSnip(isevt);
      ydata2(dbmask)   = 0.7*ones(sum(dbmask),1);
      cdata2(dbmask,:) = repmat([0 0 0.7], sum(dbmask), 1);

      app.ui.plt.powscat.XData = [xdata; xdata2];
      app.ui.plt.powscat.YData = [ydata; ydata2];
      app.ui.plt.powscat.CData = [cdata; cdata2];

    end

  end

  % Callbacks
  methods (Access=protected)

    % function plotSpectroReady(app, src, evt)
    % H = evt.EventData;
    function plotSpectroReady(app, H)

      app.recplot.setSpectroContextMenu(app.ui.ax.navspc,  'vc');
      app.recplot.setSpectroContextMenu(app.ui.ax.zoomspc, 'hgvc');
      app.ui.mnu.zoomspc = app.addMarkerContextMenus(app.ui.ax.zoomspc);
      H{1}.spectroplot.ButtonDownFcn = @(s,e) app.processAxClick(app.ui.ax.navspc,  e);
      %       H{2}.spectroplot.ButtonDownFcn = @(s,e) app.processAxClick(app.ui.ax.zoomspc, e, "double");
      app.ui.plt.spectroplot = H;

      %       app.ui.ax.navspc.Toolbar.Visible = 'off';
      axtoolbar(app.ui.ax.navspc);
      disableDefaultInteractivity(app.ui.ax.navspc);
      axtoolbar(app.ui.ax.zoomspc,'default');
      enableDefaultInteractivity(app.ui.ax.zoomspc);

      [app.ui.mnu.zoomspc.addevt.Enable] = deal(~isempty(app.db));

      % Link x-aixs
      xl = xlim(app.ui.ax.naveeg);
      % linkprop([app.ui.ax.navstim,  app.ui.ax.naveeg,  app.ui.ax.navspc,  app.ui.ax.navpow], 'XLim');
      xlim(app.ui.ax.naveeg,xl);
      xval = app.ui.ax.naveeg.UserData.markers.startline.Value;
      app.ui.ax.navspc.UserData.markers.startline.Value = xval;

      xl = xlim(app.ui.ax.zoomeeg);
      % linkprop([app.ui.ax.zoomstim, app.ui.ax.zoomeeg, app.ui.ax.zoompls, app.ui.ax.zoomspc],'XLim');
      xlim(app.ui.ax.zoomeeg,xl);
      xval = app.ui.ax.zoomeeg.UserData.markers.startline.Value;
      app.ui.ax.zoomspc.UserData.markers.startline.Value = xval;

    end

    function plotPulsoReady(app, H, pulsogram)
      app.ui.mnu.zoompls = app.addMarkerContextMenus(app.ui.ax.zoompls);
      axtoolbar(app.ui.ax.zoompls,'default');
      enableDefaultInteractivity(app.ui.ax.zoompls);
      if app.recplot.is_multichan
        app.ui.lay.zoomplots.Heights(2:4) = [-3 -2 -1];
      else
        ylim(app.ui.ax.zoompls,[0 50]);
        app.ui.lay.zoomplots.Heights(2:4) = [-2 -1 -1];
      end
      [app.ui.mnu.zoompls.addevt.Enable] = deal(~isempty(app.db));

      xl = xlim(app.ui.ax.zoomeeg);
      xlim(app.ui.ax.zoomeeg,xl);
      xval = app.ui.ax.zoomeeg.UserData.markers.startline.Value;
      app.ui.ax.zoompls.UserData.markers.startline.Value = xval;

    end

    function saveReviewTag(app, rtag)

      recmgrd = fullfile(char(app.recdat.tdtfolder),'RecManager');

      % delete all reviewed files
      revfiles = fullfile(recmgrd,[char(app.recdat.recname),'.reviewed*']);
      delete(revfiles);

      rtag = lower(string(rtag));
      rtag = erase(rtag," ");
      if rtag ~= "new"
        revfile = fullfile(recmgrd,[char(app.recdat.recname),'.reviewed']);
        if rtag ~= "reviewed"
          revfile = [revfile,'.',char(rtag)];
        end
        if ~exist(recmgrd,'dir')
          mkdir(recmgrd);
        end
        % update save file
        fid = fopen(revfile,'w+');
        fprintf(fid,'%s\n%s\n',datetime,rtag);
        fclose(fid);
        app.recdat.reviewtxt = "." + rtag;
        app.recdat.reviewed  = true;
      else
        app.recdat.reviewtxt = "";
        app.recdat.reviewed  = false;
      end
      app.tdtdat.reviewtag = app.recdat.reviewtxt;
    end

    function enableExpCfgSave(app, ~, ~)
      app.ui.btn.savecfg.Enable = 'on';
    end

    function [isok, szxcfg] = saveExpCfg(app, mode)

      isok = false;
      szxcfg = [];

      % Update info from UI
      app.tdtdat.expcfg_ini.ExpInfo.Mouse        = app.ui.txt.mouse.String;
      app.tdtdat.expcfg_ini.ExpInfo.StimProtocol = app.ui.lst.stimproc.SelectedItem;
      app.tdtdat.expcfg_ini.ExpInfo.ExpNotes     = app.ui.txt.expnotes.String;
      app.tdtdat.expcfg_ini.ExpInfo.ReviewTag    = app.ui.lst.review.String{app.ui.lst.review.Value};

      % Need a reason for marking bad
      if mode == "header" && strcmp(app.tdtdat.expcfg_ini.ExpInfo.ReviewTag,'Bad')
        resp = inputdlg('Exp Notes (reason for marking recording bad):','Bad recording',1,{app.tdtdat.expcfg_ini.ExpInfo.ExpNotes});
        if ~isempty(resp) && ~isempty(resp{1})
          app.ui.txt.expnotes.String = resp{1};
          app.tdtdat.expcfg_ini.ExpInfo.ExpNotes = resp{1};
        end
      end

      % open up full config window on request
      if mode == "full" || mode == "custom_extraction"

        % drop-down menu
        expcfg = app.tdtdat.expcfg_ini;
        expcfg.ExpInfo.ReviewTag         = [app.ui.lst.review.String(:)',  expcfg.ExpInfo.ReviewTag];
        if isfield(expcfg, 'OptostimInfo')
          expcfg.OptostimInfo.LightSource = [app.LIGHTSRC_OPTIONS,  expcfg.OptostimInfo.LightSource];
          expcfg.OptostimInfo.PowerMode   = [app.POWERMODE_OPTIONS, expcfg.OptostimInfo.PowerMode];
          if ~isnumeric(expcfg.OptostimInfo.MeasuredPower__percent)
            expcfg.OptostimInfo.MeasuredPower__percent = str2double(expcfg.OptostimInfo.MeasuredPower__percent);
            if isnan(expcfg.OptostimInfo.MeasuredPower__percent)
              expcfg.OptostimInfo.MeasuredPower__percent = 100;
            end
          end
        end
        if isfield(expcfg, 'ChannelLabel')
          FF = fieldnames(expcfg.ChannelLabel);
          for ff = 1:numel(FF)
            opts = [];
            if startsWith(FF{ff},'Ch')
              opts = [FF{ff}, ' ', app.EEGLABEL_OPTIONS, '~'];
            elseif startsWith(FF{ff},{'GC','RC'})
              opts = [FF{ff}, ' ', app.PHLABEL_OPTIONS];
            end
            selidx = find(strcmp(opts,expcfg.ChannelLabel.(FF{ff})));
            if isempty(selidx)
              opts{end+1} = expcfg.ChannelLabel.(FF{ff});
              selidx = numel(opts);
            end
            expcfg.ChannelLabel.(FF{ff}) = [opts, {''}, {{selidx}}];
          end
        end
        if ~isfield(expcfg.ExpInfo,'ExpProtocol') || isempty(expcfg.ExpInfo.ExpProtocol)
          expcfg.ExpInfo.ExpProtocol = '-';
        end
        if isempty(expcfg.ExpInfo.StimProtocol)
          expcfg.ExpInfo.StimProtocol = '-';
        end

        if mode == "custom_extraction"
          szxcfg = struct();

          if app.recplot.has_burst
            Bdata = app.recplot.data.epocs.Brst;
            maxBurstTime = ceil(max(Bdata.offset-Bdata.onset));
            szxcfg.Pre_Seizure_Onset_Segment__sec  = max(450, maxBurstTime+30);
            szxcfg.Post_Seizure_Onset_Segment__sec = max(300, maxBurstTime+210);
          else
            szxcfg.Pre_Seizure_Onset_Segment__sec  = 450;
            szxcfg.Post_Seizure_Onset_Segment__sec = 300;
          end
          szxcfg.Seizure_Segment_Mode = {'auto','user input','auto'};
          szxcfg.Photometry_Moving_Median_Window__sec = 600;
          szxcfg.Keep_Raw_EEG_Signal  = {'No Raw EEG Data','No Raw EEG Data'};
          szxcfg.ReExtract_Seizures   = {'Yes','No','Yes'};

          if app.recplot.has_raweeg
            szxcfg.Keep_Raw_EEG_Signal = {'Yes','No','Yes'};
          end
          expcfg.SeizureExtraction = szxcfg;
        elseif isfield(expcfg,'SeizureExtraction')
          expcfg = rmfield(expcfg,'SeizureExtraction');
        end

        P = PropPane(expcfg, 'Experiment Configuration');
        if ~P.isok, app.updateSaveProgress("expcfg_cancelled"); return; end

        app.tdtdat.expcfg_ini = P.Params;
        if mode == "custom_extraction"
          szxcfg = app.tdtdat.expcfg_ini.SeizureExtraction;
        end
      end

      % Correction for empty strings
      if isfield(app.tdtdat.expcfg_ini, 'ChannelLabel')
        app.tdtdat.expcfg_ini.ChannelLabel = ...
          structfun(@char, app.tdtdat.expcfg_ini.ChannelLabel, 'UniformOutput', false);
      end

      pd = waitbar(0, 'Updating experiment config ...');

      % Update UI
      app.ui.txt.mouse.String    = app.tdtdat.expcfg_ini.ExpInfo.Mouse;
      app.ui.txt.expnotes.String = app.tdtdat.expcfg_ini.ExpInfo.ExpNotes;
      app.ui.lst.review.Value    = find(strcmp(app.ui.lst.review.String,app.tdtdat.expcfg_ini.ExpInfo.ReviewTag));
      app.ui.lst.stimproc.SelectedItem = app.tdtdat.expcfg_ini.ExpInfo.StimProtocol;

      % Save review tag
      app.saveReviewTag(app.tdtdat.expcfg_ini.ExpInfo.ReviewTag);

      % Save INI file
      matroot = extractBefore(app.recdat.recname,lettersPattern(0,1)+textBoundary('end'));
      expcfgfile = fullfile(app.recdat.tdtfolder, matroot+"_expcfg.ini");
      sunlab.utils.struct2ini(expcfgfile, app.tdtdat.expcfg_ini);
      %       app.recdat.hasExpCfg = true;

      % Save tdtdat.info
      waitbar(0.5,pd)
      app.tdtdat.notes = app.ui.txt.expnotes.String;
      if ~strcmp(app.tdtdat.info.mouse, app.tdtdat.expcfg_ini.ExpInfo.Mouse)
        app.tdtdat.info.mouse = app.tdtdat.expcfg_ini.ExpInfo.Mouse;
        notes   = app.tdtdat.notes;
        info    = app.tdtdat.info;
        matfile = fullfile(app.recdat.tdtfolder,app.recdat.recname);
        save(matfile,'-append','notes','info');
      end

      % Delete old notes files
      recmgrd   = fullfile(app.recdat.tdtfolder,'RecManager');
      notesfile = fullfile(recmgrd,[char(app.recdat.recname),'.notes']);
      if exist(notesfile,'file')
        delete(notesfile);
      end

      % Automatic update database if linked
      if mode ~= "full" && ~isempty(app.db)
        app.db.addExperiments(app.tdtdat, true, false);
      end

      app.ui.btn.savecfg.Enable = 'off';
      waitbar(1,pd)
      app.updateChannelLabels();
      app.ui.ax.zoomeeg.UserData.setChannelLabel();
      app.ui.ax.zoompls.UserData.setChannelLabel();
      close(pd)
      if mode ~= "full"
        notify(app, 'RecUpdate');
      end
      app.updateSaveProgress("expcfg_saved");
      isok = true;
    end

    function setZoomMarker(app, src, event, epochStep)
      adjwindow = true;
      if isempty(src)
        curpos = app.ui.ax.naveeg.UserData.markers.startline.Value(1);
        if isfield(app.tdtdat.epocs,'Brst')
          bon = app.tdtdat.epocs.Brst.onset;
          bmask = bon >= app.ui.ax.navstim.Children.XData(1) & ...
            bon <  app.ui.ax.navstim.Children.XData(end);
          bon = bon(bmask);
          if epochStep >= 0
            epidx = find(bon > curpos, 1, 'first');
          else
            epidx = find(bon < curpos, 1, 'last');
          end
          if isempty(epidx)
            value = curpos;
          else
            value = bon(epidx);
          end
        else
          value = curpos + epochStep * 120;
        end
      else
        switch src
          case app.ui.tbl.evtlist
            % only activate if Time/Ep columns are selected
            if isempty(event.Indices) || event.Indices(2) > 2, return; end
            value = app.ui.tbl.evtlist.UserData.Time(event.Indices(1));
          case {app.ui.mnu.zoomeeg.mvmark, app.ui.mnu.zoomeeg.marknplay}
            value = app.ui.ax.zoomeeg.CurrentPoint;
            adjwindow = false;
          case {app.ui.mnu.zoompls.mvmark, app.ui.mnu.zoompls.marknplay}
            value = app.ui.ax.zoompls.CurrentPoint;
            adjwindow = false;
          case {app.ui.mnu.zoomspc.mvmark, app.ui.mnu.zoomspc.marknplay}
            value = app.ui.ax.zoomspc.CurrentPoint;
            adjwindow = false;
          otherwise
            value = src.CurrentPoint;
            adjwindow = ~ismember(src,[app.ui.ax.zoomstim,app.ui.ax.zoomeeg,app.ui.ax.zoompls,app.ui.ax.zoomspc]);
        end
      end
      if adjwindow
        app.setZoomWindow(value(1));
      else
        app.moveZoomMarker(value(1));
      end
    end

    function setZoomWindow(app, szstart)
      set(app.ui.ax.zoomeeg, 'XLim', szstart + app.ZOOMPAGESIZE__SEC)
      app.moveZoomMarker(szstart);
    end

    function moveZoomMarker(app, xval)
      app.ui.ax.naveeg. UserData.markers.startline.Value = xval;
      app.ui.ax.navspc. UserData.markers.startline.Value = xval;
      app.ui.ax.navpow. UserData.markers.startline.Value = xval;
      app.ui.ax.zoomeeg.UserData.markers.startline.Value = xval;
      app.ui.ax.zoompls.UserData.markers.startline.Value = xval;
      app.ui.ax.zoomspc.UserData.markers.startline.Value = xval;

      trange = app.ui.ax.navstim.UserData.trange(2) - app.ui.ax.navstim.UserData.trange(1);

      % Move nav window into view
      while (1)
        xl = app.ui.ax.navstim.XLim;
        % app.ui.ax.navstim.UserData.trange
        % xval

        % Have 5 minutes of visual before marker
        if     xval < xl(1)+300 && xl(1) > app.ui.ax.navstim.UserData.trange(1)
          app.xshiftAx([],[],app.ui.ax.navstim,-1/3);
          if trange < 900, break; end % hack, don't loop

        % Have 10 minutes of visual after marker
        elseif xval > xl(2)-600 && xl(2) < app.ui.ax.navstim.UserData.trange(2)
          app.xshiftAx([],[],app.ui.ax.navstim,1/3);
          if trange < 900, break; end % hack, don't loop

        else
          break;
        end
      end
    end

    function processZoomMarkerMoved(app, src, evt)
      newpos = app.ui.ax.zoomeeg.UserData.markers.startline.Value(1);
      app.moveZoomMarker(newpos);
      disableDefaultInteractivity(app.ui.ax.zoomeeg);
      enableDefaultInteractivity(app.ui.ax.zoomeeg);
    end

    function processAxClick(app, src, event, mode)
      if event.Button == 1
        if ~exist('mode','var')
          app.setZoomMarker(src, event);
        elseif mode == "double" && strcmp(app.ui.fig.SelectionType,'open')
          app.setZoomMarker(src, event);
        end
      end
    end

    function xshiftAx(app, src, event, ax, shift)
      xl    = ax.XLim;
      xwin  = diff(xl);
      dx    = xwin * shift;
      newxl = xl + dx;

      % check limits
      if ismember(ax, [app.ui.ax.navstim, app.ui.ax.naveeg, app.ui.ax.navspc, app.ui.ax.navpow])
        minT  = app.ui.ax.navstim.Children.XData(1);
        maxT  = app.ui.ax.navstim.Children.XData(end);
        if newxl(1) < minT
          newxl = minT + [0 xwin];
        elseif newxl(2) > maxT
          newxl = [max(minT,maxT-xwin) maxT];
        end

        % update nav buttons
        if newxl(1) == minT
          app.ui.btn.navleft.Enable = 'off';
          if ~strcmp(app.ui.btn.navsegprev,'-')
            app.ui.btn.navsegprev.Enable = 'on';
          end
        else
          app.ui.btn.navleft.Enable = 'on';
          app.ui.btn.navsegprev.Enable = 'off';
        end
        if newxl(2) == maxT
          app.ui.btn.navright.Enable = 'off';
          if ~strcmp(app.ui.btn.navsegnext,'-')
            app.ui.btn.navsegnext.Enable = 'on';
          end
        else
          app.ui.btn.navright.Enable = 'on';
          app.ui.btn.navsegnext.Enable = 'off';
        end
      end

      % adjust UI
      ax.XLim = newxl;

    end

    function addEvent(app, src, event, mode, snip)
      value = app.ui.ax.zoomeeg.UserData.markers.startline.Value(1);
      eptable = app.ui.tbl.evtlist.UserData;
      sz = strcmp(eptable.Response,'seizure');
      if any(abs(eptable.Time(sz) - value) < 30)
        resp = questdlg({'Seizure event already marked nearby.','Create new event?'},'Add Event','Continue','Cancel','Cancel');
        if strcmp(resp,'Cancel'), return; end
        % msgbox({'Seizure event already marked nearby.','Please use existing entry instead.'},'Error');
        % return;
      end

      if ~exist('mode','var')
        mode = 'seizure';
        snip = true;
      elseif ~exist('snip','var')
        snip = false;
      end

      % custom event names
      if strcmp(mode, 'custom')
        evtname = inputdlg("Event Name:","Add Event",1,"other");
        if isempty(evtname) || isempty(strtrim(evtname{1}))
          errordlg("Event name cannot be empty.","Add Event");
          return;
        else          
          mode = strtrim(evtname{1});
          if strcmp(lower(mode),'delete')
            errordlg("Event name cannot be 'delete'.","Add Event");
            return;
          end
        end
      end

      warning off
      eptable.Ep(end+1)        = -1;
      eptable.Time(end)        = value;
      eptable.Response{end}    = char(mode);
      eptable.RS(end)          = -1 * ~ismember(mode,{'electrographic','snip-oad'});
      eptable.hasSnip(end)     = snip;
      eptable.rs_original(end) = eptable.RS(end);
      eptable.inPlot(end)      = true;
      warning on;
      eptable = sortrows(eptable,'Time');
      szidx = find(eptable.Ep == -1, 1);
      if szidx == 1
        eptable.Ep(szidx) = 0;
      else
        eptable.Ep(szidx) = eptable.Ep(szidx-1);
      end
      switch mode
        case {'electrographic','snip-oad'}
          eptable.RS(end) = 0;
        case {'seizure'}
          eptable.RS(end) = -1;
        otherwise
          if snip
            eptable.RS(end) = -9;
          else
            eptable.RS(end) = -1;
          end
      end

      app.updateEventTable(eptable,[szidx,2]);
      app.dirty_flag = true;
    end

    function enableEvents(app, enable)
      ENSTR  = {'off','on'};
      enable = enable ~= 0;
      enstr  = ENSTR{enable+1};

      app.ui.tbl.evtlist.ColumnEditable(3:4) = enable;
      app.ui.btn.savedb.Enable = enstr;
      [app.ui.btn.savedb.ContextMenu.Children.Enable] = deal(enstr);
      [app.ui.mnu.zoomeeg.addevt.Enable] = deal(enstr);
      [app.ui.mnu.zoompls.addevt.Enable] = deal(enstr);
      [app.ui.mnu.zoomspc.addevt.Enable] = deal(enstr);
    end

    function isok = export2Db(app, mode, nochecks)

    isok = false;
    try
      blink_timer = [];

      if ~exist('mode','var')
        mode = "";
      end

      if ~exist('nochecks','var'), nochecks = false; end
      if ~nochecks
        isok = app.checkBeforeExport();
        if ~isok, return; end
      end

      % Confirm experiment config
      % Tick "Reviewed" and save info
      old_revval = app.ui.lst.review.Value;
      if app.ui.lst.review.Value == 1
        app.ui.lst.review.Value = 2;
      end

      if mode == "custom"
        [isok, szxcfg] = app.saveExpCfg("custom_extraction");
      else
        isok = app.saveExpCfg("full");
      end

      if ~isok
        app.ui.lst.review.Value = old_revval;
        return;
      end

      % Build epoch response list
      eptable = app.ui.tbl.evtlist.UserData;
      eptable.Response = string(strtrim(eptable.Response));
      eptable.Response(eptable.Response == "oad (snip)") = "oad";
      eptable.Response(eptable.Response == "opd (snip)") = "opd";
      
      % Build snip response list
      szmask  = eptable.hasSnip & eptable.inPlot;
      sztable = eptable(szmask,{'SzID','Time','RS','Scorer','hasSnip','Response'});
      sztable.Properties.VariableNames = {'SeizureID','DivergentPoint__sec','RacineScore','Scorer','SnipFile','SnipType'};

      % Check for Racine score changes
      rs_update  =  eptable.inDB(szmask) & eptable.RS(szmask) ~= eptable.rs_original(szmask);
      rs_update2 = ~eptable.inDB(szmask) & eptable.RS(szmask) >= 0;
      if any(rs_update | rs_update2)
        resp = inputdlg('Save new Racine scores under Scorer Tag:','Racine Update',1,{''});
        if isempty(resp) || isempty(resp{1}), return; end
        sztable.Scorer(rs_update | rs_update2) = string(resp{1});
        if exist('szxcfg','var')
          szxcfg.Scorer = string(resp{1});
        end
      end

      % Set up events table
      recevents = eptable(:,{'Ep','Time','Response'});
      recevents = renamevars(recevents, {'Ep','Time','Response'}, {'Epoch','EvOnset__sec','EvLabel'});
      recevents.EvLabel = string(strtrim(recevents.EvLabel));
      recevents = recevents(recevents.EvLabel ~= "",:);

      % Set event table background to red and
      app.enableEvents(false);
      cb = app.ui.tbl.evtlist.CellSelectionCallback;
      app.ui.tbl.evtlist.CellSelectionCallback = [];
      app.ui.tbl.evtlist.BackgroundColor = [1 0.7 0.7];
      pause(0.1);  % prevents callback execution
      app.ui.tbl.evtlist.CellSelectionCallback = cb;      
      blink_timer = timer('ExecutionMode','fixedRate','Period',0.25,'TimerFcn',@(~,~) timerblink(3,[0.7 1 0.7]));
      start(blink_timer)
      app.updateSaveProgress("addevents");

      recevents
      sztable
     
      % If Mouse ID changed, then update EXPID
      if ~ismissing(app.recdat.EXPID) && app.recdat.EXPID ~= "" % && app.recdat.Mouse ~= app.tdtdat.info.mouse
        isok = app.db.updateEXPID(app.recdat.EXPID, app.tdtdat);
        if ~isok
          % close(pd);
          app.enableEvents(true);
          return;
        end
      end

      % Update seizure database table
      [isok, addsz] = app.db.addSeizures(sztable, app.tdtdat, recevents);
      if ~isok
        app.enableEvents(true);
        return;
      end
      app.recdat.EXPID = addsz.expid;

      % Update events table and clear dirty flag
      app.loadDBSeizures();
      app.dirty_flag = false;

      % Update eptable and put put + against new seizures added
      szidx = find(szmask);
      for ii = 1:numel(szidx)
        if ~eptable.inDB(szidx(ii))
          eptable.inDB(szidx(ii)) = true;
          app.ui.tbl.evtlist.Data{szidx(ii)} = [num2str(eptable.Ep(szidx(ii))),'+'];
        end
      end
      if any(szmask)
        eptable.SzID(szmask)   = addsz.szid_all;
        eptable.Scorer(szmask) = sztable.Scorer;
      end
      eptable.rs_original = eptable.RS;
      eptable.Response    = cellstr(eptable.Response);
      app.ui.tbl.evtlist.UserData = eptable;

      % FIXME: DbViewer EXPID not updated
      notify(app, 'RecUpdate');
      stop(blink_timer)
      app.updateSaveProgress("dbready");
      blink_timer.TimerFcn = @(~,~) timerblink(5,[0.7 1 0.7]);
      start(blink_timer);

      szmask = app.szdb.szlist.inPlot & app.szdb.szlist.SnipFile;
      inplot_szlist = app.szdb.szlist(szmask,:);
      newsz  = [];
      if ~isempty(inplot_szlist)% && ~isempty(szval)
        if exist('szxcfg','var')
          cfg.overwrite_existing = strcmp(szxcfg.ReExtract_Seizures, 'Yes');
          cfg.keep_raw           = strcmp(szxcfg.Keep_Raw_EEG_Signal,'Yes');
          cfg.photom_movmedian__sec = szxcfg.Photometry_Moving_Median_Window__sec;
          if strcmp(szxcfg.Seizure_Segment_Mode,'user input')
            cfg.seizurerange__sec(1) = -szxcfg.Pre_Seizure_Onset_Segment__sec;
            cfg.seizurerange__sec(2) = szxcfg.Post_Seizure_Onset_Segment__sec;
          end
        else
          cfg = struct();
          cfg.overwrite_existing = exist('mode','var') && mode == "re-extract";
          cfg.keep_raw = endsWith(app.tdtdat.info.Experiment,'_DC');
        end

        % Get seizure snippets
        % F = parfeval(backgroundPool, @sunlab.seizurego.tdtmat, 1, ...
        %   app.tdtdat.tdtfolder, app.tdtdat, inplot_szlist, app.db.dbsettings.SzDbFolder, cfg);
        % newsz = fetchOutputs(F);
        newsz = sunlab.seizurego.tdtmat(app.tdtdat.tdtfolder, app.tdtdat, ...
          inplot_szlist, app.db.dbsettings.SzDbFolder, cfg);

        % if ~isempty(newsz)
        %   msgbox('Seizures extracted. Please use sunlab.SzViewer to review and score.', 'Message', 'modal');
        % end

        stop(blink_timer);
      end

      % Finish extraction, turn
      app.updateEventTable();
      cb = app.ui.tbl.evtlist.CellSelectionCallback;
      app.ui.tbl.evtlist.CellSelectionCallback = [];
      app.ui.tbl.evtlist.BackgroundColor = [0.7 1 0.7];
      pause(0.1);  % prevents callback execution
      app.ui.tbl.evtlist.CellSelectionCallback = cb;            
      if isempty(newsz)
        app.updateSaveProgress("complete");
      else
        app.updateSaveProgress("szready");
      end
      delete(blink_timer)
      app.enableEvents(true);
      isok = true;

    catch Err
      Err.getReport()
      delete(blink_timer)
      app.updateSaveProgress("error");
      app.enableEvents(true);
    end

      function timerblink(idx, color)
        bg = app.ui.box.pbar(idx).BackgroundColor;
        if sum(bg) == 3
          app.ui.box.pbar(idx).BackgroundColor = color;
        else
          app.ui.box.pbar(idx).BackgroundColor = 'w';
        end
        drawnow;
      end

    end

    function openavi(app, src, evt)
      pd = waitbar(0, 'Opening video ...', 'Name', 'Play Video');
      starttime = app.ui.ax.zoomeeg.UserData.markers.startline.Value(1);
      waitbar(1/3, pd);
      if isempty(app.db)
         isok = sunlab.szdb.SunLabExcelDb4.openVideo_static(app.tdtdat.tdtfolder, starttime);
      else
         isok = app.db.openVideo(app.tdtdat.tdtfolder, starttime);
      end
      close(pd);
      if ~isok
        errordlg(sprintf('Unable to find any videos in "%s".',app.tdtdat.tdtfolder),'Open Vidoe', 'error', 'modal');
      end
    end

    function toggleEEG(app, src, evt, modechange)

      if ~exist('modechange','var')
        modechange = true;
      end
      
      % Toggle between display modes
      GRAY = [0.85 0.85 0.85];
      if modechange
        switch  src.UserData
          case 0  % Hidden -> Show
            src.BackgroundColor = src.ForegroundColor;
            src.ForegroundColor = 'w';
            src.UserData = 1;
          case 1  % Show -> Gray
            src.ForegroundColor = GRAY;
            src.UserData = 2;
          case 2  % Gray -> Hide
            src.ForegroundColor = src.BackgroundColor;
            src.BackgroundColor = GRAY;
            src.UserData = 0;
        end
      end

      label = strtok(src.String);
      switch  src.UserData
        case 0  % Hide
          app.recplot.hideEEG(app.ui.ax.zoomeeg, label);
          app.recplot.hideEEG(app.ui.ax.naveeg,  label);
        case 1  % Show
          app.recplot.setEEGColor(app.ui.ax.zoomeeg, src.BackgroundColor, label, 1);
          app.recplot.setEEGColor(app.ui.ax.naveeg,  src.BackgroundColor, label, 1);
          app.recplot.showEEG(app.ui.ax.zoomeeg, label);
          app.recplot.showEEG(app.ui.ax.naveeg,  label);
        case 2  % Gray
          app.recplot.setEEGColor(app.ui.ax.zoomeeg, GRAY, label, -1);
          app.recplot.setEEGColor(app.ui.ax.naveeg,  GRAY, label, -1);
      end

    end

    function scaleEEG(app, src, event, label, scale)
      app.recplot.scaleSingleEEG(app.ui.ax.zoomeeg, scale, label);
      app.recplot.scaleSingleEEG(app.ui.ax.naveeg,  scale, label);
    end

    function setChannelLabel(app, src, event, ch, label)
      app.tdtdat.expcfg_ini.ChannelLabel.(ch) = label;
      app.updateChannelLabels();
      app.ui.ax.zoomeeg.UserData.setChannelLabel();
    end

    function toggleOrgdata(app, src, event, label)
      if strcmp(src.Checked,'off')
        app.recplot.showEEG(app.ui.ax.zoomeeg, label);
        src.Checked = 'on';
      else
        app.recplot.hideEEG(app.ui.ax.zoomeeg, label);
        src.Checked = 'off';
      end
    end

    function [chid, chlabel, dbmask] = extractChannelLabels(app, implant, mgroup)
      % Guestimate channel labels based on implant and mouse group
      chid    = {};
      chlabel = {};

      % Deduce EEG channels from Implant Type
      if startsWith(implant,'m12')
        if startsWith(implant,'m12-mf')
          chid    = { 'Ch1',   'Ch2', 'Ch3', 'Ch4',   'Ch5',   'Ch6',  'Ch7',  'Ch8'};
          chlabel = {'L.CA1','R.CA1','L.DG','R.DG','L.vHip','R.vHip','L.BLA','R.BLA'};
        else
          chid    = { 'Ch1', 'Ch2','Ch3','Ch4','Ch5','Ch6','Ch7','Ch8','Ch9','Ch10'};
          chlabel = {'iCA1','cCA1','iDG','cDG','iEC','cEC','iTH','cTH','iMC','cMC'};
        end
        
      elseif startsWith(implant,'mini6')
        chid    = { 'Ch1', 'Ch2','Ch3','Ch4'};
        chlabel = {'iCA1','cCA1','iDG','cDG'};
        if contains(implant,'vHIP')
          chid{end+1}    = 'Ch5';
          chlabel{end+1} = 'ivHIP';
        elseif contains(implant,'vEC')
          chid{end+1}    = 'Ch5';
          chlabel{end+1} = 'ivEC';
        end
        
      elseif startsWith(implant,'3ch-mono')
        chid    = { 'Ch1'};
        chlabel = {'iCA1'};
      elseif startsWith(implant,'3ch-bilat')
        chid    = { 'Ch1', 'Ch2'};
        chlabel = {'iCA1','cCA1'};
      elseif startsWith(implant,'3ch-bipol')
        chid    = {  'Ch1',  'Ch2'};
        chlabel = {'iCA1a','iCA1b'};
      else
        switch implant
        end
      end

      % Deduce photometry channels from Mouse group
      PHPARTS  = { 'CKR',   'CKG',   'PVR',  'PVG',  'CKRPVG',      'CKGPVR',      'cCKR',  'cCKG',  'cPVR', 'cPVG', 'c2RG',         'c2GR',        'd4RG'};
      PHIDS    = {{'RCa'}, {'GCa'}, {'RCa'},{'GCa'},{'RCa', 'GCa'},{'GCa', 'RCa'},{'RCa'}, {'GCa'}, {'RCa'},{'GCa'},{'RCa2','GCa2'},{'GCa2','RCa2'},{'GCa','RCa', 'GCa2','RCa2'}};
      PHLABELS = {{'iCMK'},{'iCMK'},{'iPV'},{'iPV'},{'iCMK','iPV'},{'iCMK','iPV'},{'cCMK'},{'cCMK'},{'cPV'},{'cPV'},{'cCMK','cPV'}, {'cCMK','cPV'}, {'iPV','iCMK','cPV', 'cCMK'}};
      mparts   = split(mgroup,'-');
      phmatch  = ismember(PHPARTS,mparts);
      phid     = PHIDS(phmatch);
      phlabel  = PHLABELS(phmatch);
      chid     = [chid,    cat(2,phid{:})];
      chlabel  = [chlabel, cat(2,phlabel{:})];
      dbmask   = false(size(chid));

      % Overwrite with recdat labels
      if ~isempty(app.recdat) && ~isempty(chid)
        recdat = app.recdat;
        if ~istable(recdat)
          recdat = struct2table(recdat);
        end
        [chmask,idx] = intersect(chid,recdat.Properties.VariableNames);
        chlabel_     = recdat{:,chmask};
        empty_label  = ismissing(chlabel_) | (chlabel_ == "");
        idx     (empty_label) = [];
        chlabel_(empty_label) = [];
        chlabel(idx)          = cellstr(chlabel_);
        dbmask(idx)           = true;

        % Overwrite with db labels
        if ~isempty(app.db) && isfieldT(app.recdat,'EXPID') && ismember(app.recdat.EXPID,app.db.grandrectable.EXPID)
          recdat_ = app.db.grandrectable(app.recdat.EXPID,:);
          [chmask,idx] = intersect(chid,recdat_.Properties.VariableNames);
          chlabel_     = recdat_{:,chmask};
          empty_label  = chlabel_ == "";
          idx     (empty_label) = [];
          chlabel_(empty_label) = [];
          chlabel(idx)          = cellstr(chlabel_);
          dbmask(idx)           = true;
        end
      end

    end

    function openMouseViewer(app,~,~)
      if isempty(app.db) || ~app.db.is_valid, return; end
      mouse = app.ui.txt.mouse.String;
      if ~isempty(mouse)

        % Create new mouse
        if ~ismember(mouse,app.db.grandmousetable.Mouse)
          resp = questdlg( ...
            sprintf('Mouse "%s" is not is the database. Create new Mouse?', mouse), ...
            'Unknown Mouse ID', 'Create Mouse', 'Cancel', 'Cancel');
          if strcmp(resp,'Cancel'), return; end

          % Formatting
          newmouse    = struct();
          newmouse.Mouse          = string(mouse);
          newmouse.Genotype       = "Pvalbm-cre +/+";
          newmouse.Gender         = "";
          newmouse.DoB            = NaT;
          newmouse.ExpGroup       = "";
          newmouse.ImplantType    = "";
          newmouse.InjectionCombo = "";
          newmouse = struct2table(newmouse,'AsArray',true);
          isok = app.db.updateMouse(newmouse);
          if ~isok
            errordlg('Problem creating Mouse. Check Matlab command-line error.')
            return;
          end
        end

        mviewer = sunlab.app.MouseViewer(app.db,mouse);
        addlistener(mviewer,'MouseUpdate', @(src,evt) app.updateMouse);
      end
    end

    function updateMouse(app,~,~)
      % Update implant type and expgroup from db
      mouse = app.ui.txt.mouse.String;

      % load from database
      if ~isempty(app.db) && app.db.is_valid && ismember(mouse,app.db.grandmousetable.Mouse)
        implant = app.db.grandmousetable.ImplantType(mouse);
        mgroup  = app.db.grandmousetable.ExpGroup(mouse);
      else
        implant = app.recdat.ImplantType;
        mgroup  = app.recdat.ExpGroup;
      end

      editmouse = false;
      if ismissing(implant) || implant== ""
        app.ui.txt.implant.String          = '[Implant]';
        app.ui.txt.implant.BackgroundColor = [1 0 0];
        editmouse = true;
      else
        app.ui.txt.implant.String = implant;
        app.ui.txt.implant.BackgroundColor = [0 0 0];
      end

      if ismissing(mgroup) || mgroup == ""
        app.ui.txt.mgroup.String          = '[ExpGroup]';
        app.ui.txt.mgroup.BackgroundColor = [1 0 0];
        editmouse = true;
      else
        app.ui.txt.mgroup.String = mgroup;
        app.ui.txt.mgroup.BackgroundColor = [0 0 0];
      end

      if editmouse
        app.ui.btn.editmouse.BackgroundColor = [1 0 0];
      else
        app.ui.btn.editmouse.BackgroundColor = [0 0 0];
      end

      if ~isempty(app.db) && app.db.is_valid
        app.ui.btn.editmouse.Enable = 'on';
      else
        app.ui.btn.editmouse.Enable = 'off';
      end

      % Fill in channel labels
      [chid, chlabel, dbmask] = app.extractChannelLabels(app.ui.txt.implant.String, app.ui.txt.mgroup.String);
      for ii = 1:numel(chid)
        if dbmask(ii) || (isfield(app.tdtdat.expcfg_ini.ChannelLabel,chid{ii}) && isempty(app.tdtdat.expcfg_ini.ChannelLabel.(chid{ii})))
          app.tdtdat.expcfg_ini.ChannelLabel.(chid{ii}) = chlabel{ii};
        end
      end

    end

    function isok = checkBeforeExport(app)

      persistent lastmode;
      if isempty(lastmode), lastmode = 0; end

      isok = false;

      % Prompt on short duration recordings if not already in database
      recdur = duration(app.tdtdat.info.duration,'InputFormat','dd:hh:mm:ss');
      if minutes(recdur) < 5 && ~app.recdat.indb
        resp = questdlg({'This appears to be a short recording.','If it was a mistaken recording, you do not need to register it to the database.'}, ...
          'Export to DB', 'Continue', 'Cancel', 'Cancel');
        if ~strcmp(resp,'Continue'), return; end
      end

      % Check mouse name
      if ~startsWith(app.ui.txt.mouse.String,lettersPattern) && lastmode == 0
        app.updateSaveProgress("mousename");
        lastmode = 1;
        return;
      end

      % Check for Mouse implant and exp group
      dbcheck = ~isempty(app.db) && app.db.is_valid;
      implant = app.ui.txt.implant.BackgroundColor(1) == 0;
      mgroup  = app.ui.txt.mgroup.BackgroundColor(1) == 0;
      if dbcheck && (~implant || ~mgroup) && lastmode == 0
        app.updateSaveProgress("updatemouse");
        lastmode = 1;
        return;
      end

      % Check for channel labels
      if isfield(app.tdtdat.expcfg_ini,'ChannelLabel') && lastmode == 1
        chid = fieldnames(app.tdtdat.expcfg_ini.ChannelLabel);
        for cc = 1:numel(chid)
          if isempty(app.tdtdat.expcfg_ini.ChannelLabel.(chid{cc}))
            % check signal levels
            lowsig = false;
            if startsWith(chid{cc},'Ch')
              eegch  = str2double(chid{cc}(3:end));
              if eegch < numel(app.recplot.data.streams.EEG.channels)
                dat    = app.recplot.data.streams.EEG.data(eegch,:);              
                lowsig = mad(dat,1) < 2e-6;
              else
                lowsig = true;
              end
            else % photometry
              dat    = app.recplot.data.streams.(chid{cc}).data;
              lowsig = mad(dat,1) < 0.01;
            end
            if ~lowsig
              %               chid{cc}
              app.updateSaveProgress("updatechlabels");
              lastmode = 2;
              return;
            end
          end
        end
      end

      % Good to go
      if lastmode == 0
        app.updateSaveProgress("goodtogo");
      else
        app.updateSaveProgress("bypass");
      end
      lastmode = 0;
      isok = true;
    end

    function updateSaveProgress(app, mode)

      if ~exist('mode','var'), mode = ""; end

      switch mode
        case "error"
          app.ui.txt.savedb.String = {'ERROR!!', app.ui.txt.savedb.String};
          app.ui.txt.savedb.FontWeight = 'bold';
        case "nodb"
          app.ui.txt.savedb.String = {'No database linked.','Link database from RecManager.'};
          app.ui.txt.savedb.FontWeight = 'normal';
          app.ui.txt.savedb.BackgroundColor = 'r';
          app.ui.btn.savedb.BackgroundColor = [0.7 1 0.7];
          [app.ui.box.pbar.BackgroundColor] = deal([0.7 0.7 0.7]);
        case "mousename"
          app.ui.txt.savedb.String = {'Mouse name expecting Alphabet prefix.','Click again to Bypass.'};
          app.ui.txt.savedb.FontWeight = 'bold';
          app.ui.txt.savedb.BackgroundColor = [1 0.7 0.7];
          app.ui.btn.savedb.BackgroundColor = [1 0.7 0.7];
          [app.ui.box.pbar.BackgroundColor] = deal('w');
          app.ui.box.pbar(1).BackgroundColor = [1 0 0];
        case "updatemouse"
          app.ui.txt.savedb.String = {'Implant type','and/or Experiment Group not set.','Click again to Bypass.'};
          app.ui.txt.savedb.FontWeight = 'bold';
          app.ui.txt.savedb.BackgroundColor = [1 0.7 0.7];
          app.ui.btn.savedb.BackgroundColor = [1 0.7 0.7];
          [app.ui.box.pbar.BackgroundColor] = deal('w');
          app.ui.box.pbar(1).BackgroundColor = [1 0 0];
        case "updatechlabels"
          app.ui.txt.savedb.String = {'Unlabeled channels found.','Click again to Bypass.'};
          app.ui.txt.savedb.FontWeight = 'bold';
          app.ui.txt.savedb.BackgroundColor = [1 0.7 0.3];
          app.ui.btn.savedb.BackgroundColor = [1 0.7 0.3];
          [app.ui.box.pbar.BackgroundColor] = deal('w');
          app.ui.box.pbar(1).BackgroundColor = [1 0 0];
          app.ui.box.pbar(2).BackgroundColor = [1 0 0];
        case "bypass"
          app.ui.txt.savedb.String = app.ui.txt.savedb.String(1:end-1);
          app.ui.txt.savedb.BackgroundColor = 'w';
          [app.ui.box.pbar.BackgroundColor] = deal('w');
          app.ui.box.pbar(1).BackgroundColor = [1 0.7 0];
          app.ui.box.pbar(2).BackgroundColor = [1 0.7 0];
        case "goodtogo"
          app.ui.txt.savedb.String = 'Mouse info checked.';
          app.ui.txt.savedb.FontWeight = 'normal';
          app.ui.txt.savedb.BackgroundColor = [0.7 1 0.7];
          app.ui.btn.savedb.BackgroundColor = [0.7 1 0.7];
          [app.ui.box.pbar.BackgroundColor] = deal('w');
          app.ui.box.pbar(1).BackgroundColor = [0 1 0];
          app.ui.box.pbar(2).BackgroundColor = [0 1 0];
        case "expcfg_cancelled"
          app.ui.txt.savedb.String = 'Cancelled.';
          app.ui.txt.savedb.FontWeight = 'normal';
        case "expcfg_saved"
          app.ui.txt.savedb.String = 'ExpCfg saved.';
          app.ui.txt.savedb.FontWeight = 'normal';
        case "addevents"
          app.ui.txt.savedb.String = 'Updating database ...';
          app.ui.txt.savedb.FontWeight = 'normal';
        case "dbready"
          app.ui.txt.savedb.String = 'Extracting seizures ...';
          app.ui.txt.savedb.FontWeight = 'normal';
          app.ui.box.pbar(3).BackgroundColor = [0 1 0];
          app.ui.box.pbar(4).BackgroundColor = [0 1 0];          
        case "complete"
          app.ui.txt.savedb.String = 'Complete.';
          app.ui.txt.savedb.FontWeight = 'normal';
          app.ui.box.pbar(5).BackgroundColor = [0 1 0];
          app.ui.box.pbar(6).BackgroundColor = [0 1 0];          
        case "szready"
          app.ui.txt.savedb.String = 'Complete. Review seizures in SzViewer.';
          app.ui.txt.savedb.FontWeight = 'normal';
          app.ui.box.pbar(5).BackgroundColor = [0 1 0];
          app.ui.box.pbar(6).BackgroundColor = [0 1 0];          
        otherwise
          app.ui.txt.savedb.String = 'Empty Response rows are not saved to DB.';
          app.ui.txt.savedb.FontWeight = 'normal';
          app.ui.txt.savedb.BackgroundColor = 'w';
          app.ui.btn.savedb.BackgroundColor = [0.7 1 0.7];
          [app.ui.box.pbar.BackgroundColor] = deal('w');
      end

    end

    function centerTextControl(~, hCtrl)
      try
        jh = findjobj(hCtrl);
        if ~isempty(jh)
          jh.setVerticalAlignment(javax.swing.JLabel.CENTER)
        end
      catch ME
        if ~strcmp(ME.identifier, 'YMA:findjobj:NonJavaFigure')
          rethrow(ME)
        end
      end
    end

    function selectEventTableCell(app, selidx)
      if isprop(app.ui.tbl.evtlist, 'Selection')
        try
          app.ui.tbl.evtlist.Selection = selidx(1:2);
          scroll(app.ui.tbl.evtlist, 'cell', selidx(1:2));
          return;
        catch
        end
      end

      try
        jUIScrollPane = findjobj(app.ui.tbl.evtlist);
        if isempty(jUIScrollPane), return; end
        jUITable = jUIScrollPane.getViewport.getView;
        jUITable.changeSelection(selidx(1)-1,selidx(2)-1, false, false);
      catch
      end
    end


    function toggleRawEEG(app, src, event)
      if app.ui.btn.eegsrc.Value
        app.ui.btn.eegsrc.Tooltip = 'Toggle to show Filtered TDT EEG';
        app.ui.btn.eegsrc.String  = 'TDT Raw';
        eegsrc = 'raweeg';
      else
        app.ui.btn.eegsrc.Tooltip = 'Toggle to show Raw TDT EEG';
        app.ui.btn.eegsrc.String  = 'TDT Filtered';
        eegsrc = 'filteeg';
      end
      app.recplot.showEEG(app.ui.ax.zoomeeg, eegsrc);
      app.recplot.showEEG(app.ui.ax.naveeg,  eegsrc);
    end

  end

  methods (Static)
  
    function revtag = loadReviewTag(tdtfolder, recname)
      revfolder = fullfile(char(tdtfolder),'RecManager');
      revfiles  = dir(fullfile(revfolder,[char(recname),'.reviewed*']));
      if isempty(revfiles)
        revtag = "";
      else
        [~,~,revtxt] = fileparts(revfiles(1).name);
        revtag = string(revtxt);
      end
    end

  end

end
