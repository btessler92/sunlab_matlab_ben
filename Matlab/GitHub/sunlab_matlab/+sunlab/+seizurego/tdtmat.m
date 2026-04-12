function [sztable_new, cfg] = tdtmat(blockpath, data_raw, sztable, outdir, cfg_)
%% seizurego.tdtmat.m
%   [sztable_new, cfg] = tdtmat(blockpath, data_raw, sztable, outdir, cfg)
%   [sztable_new, cfg] = tdtmat(blockpath, mouseID,  sztable, outdir, cfg)
%   [sztable_new, cfg] = tdtmat(blockpath, matfname, sztable, outdir, cfg)
% Snip seizure data from TDT mat files.
%
% Input:
%   blockpath - path to the mat file
%   data_raw  - content to the tdt mat file or
%   mouseID   - scans the blockpath for TDT matfile of matching mouseID
%   matfname  - scans the blockpath for TDT matfile of matching matfname
%   sztable   - seizure table() must contain fields for SeizureID and DivergentPoint__sec
%   outdir    - folder to save the seizure snippets
%   cfg       - struct of optional settings
%
% Output:
%   sztable_new - updated seizure table with information from the TDT mat
%   cfg         - extraction settings with intermediate results
% 
% cfg struct fields:
%   overwrite_existing - true to replace existing snippets (default: false)
%   seizurerange__sec  - [start end] range to extract seizure relative to onset
%                        (default: [-60 240] seconds, 5 min snippets)
%                        (default with stim, [-stimtime-30 210] seconds repect to stim onset epoch)
%   photom_movmedian__sec - moving median window to estimate baseline photometry level
%                           (default: 600 seconds, 10 mins)
%   keep_raw           - true to snip raw EEG data if available (default: false)
%   date               - date time (default: current date/time)
%

%% Configuration
cfg = struct();
cfg.VERSION = 'Express TDT MAT file extract: v5.11 2026.3.30';
cfg.seizurerange__sec     = [];
cfg.photom_movmedian__sec = 600;
cfg.overwrite_existing    = false;
cfg.keep_raw              = false;
cfg.plot                  = 0;
cfg.date                  = datetime();

if exist('cfg_','var')
  FF = fieldnames(cfg_);
  for ff = 1:numel(FF)
    cfg.(FF{ff}) = cfg_.(FF{ff});
  end
end


%% Load Data

if ischar(data_raw) || isstring(data_raw)  % mouseID supplied instead
  if contains(data_raw,'-')  % matsrc file
    tdtmat = fullfile(blockpath,data_raw);
  else  % treat as mouse id
    mouse   = data_raw;
    tdtmat_ = dir(fullfile(blockpath,'*.mat'));
    tdtmat  = [];
    if numel(tdtmat_) > 1
      for ii = 1:numel(tdtmat_)
        mname = strtok(tdtmat_(ii).name,'-');
        if contains(mouse, mname)
          tdtmat = tdtmat_(ii);
          if ismember('MATSeg', sztable.Properties.VariableNames)
            if tdtmat_(ii).name(end-4) == sztable.matseg(1)
              tdtmat = tdtmat_(ii);
              break;
            end
          else
            break;
          end
        end    
      end  
    else
      tdtmat = tdtmat_;
    end  
    tdtmat = fullfile(blockpath,tdtmat.name);
  end
  data_raw = load(tdtmat);
  sfields  = fieldnames(data_raw.streams);  
  rqdata   = startsWith(sfields, {'Raw','EEG','GC','RC','IG','IR','Wav','Lux'});

  % Align data origin
  if ~isfield(data_raw.info,'blockdir') || ~strcmp(data_raw.info.blockdir, sztable.BLKPath(1))
    data_raw.info.blockdir     = char(sztable.BLKPath(1));
    data_raw.info.tankpath     = fileparts(sztable.BLKPath(1));
  end      

  if isfield(data_raw,'tdtheader')
    header_blockdir = fileparts(data_raw.tdtheader.tevPath);
    if ~strcmp(header_blockdir, sztable.BLKPath(1))
        data_raw.tdtheader.tevPath = strrep(data_raw.tdtheader.tevPath, header_blockdir, sztable.BLKPath(1));
    end
  end
  data_raw = sunlab.tdt.getstreamdata(data_raw, sfields(rqdata));
  
end


%% Analyze data

RAWEEG  = 'Raw';
FILTEEG = 'EEG';
FPCFG   = {'Fi1i'};

STREAMS = fieldnames(data_raw.streams);
RAWEEG  = sort(STREAMS(startsWith(STREAMS,RAWEEG)));
FILTEEG = sort(STREAMS(startsWith(STREAMS,FILTEEG)));
if ~isempty(RAWEEG),  RAWEEG  = RAWEEG{1};  end
if ~isempty(FILTEEG), FILTEEG = FILTEEG{1}; end

PHOTOM  = STREAMS(startsWith(STREAMS,{'GC','RC','Isb','IG','IR'}));
PHOTOR  = STREAMS(startsWith(STREAMS,'Fi'));
if ~isempty(data_raw.scalars)
  FPCFG = sort(fieldnames(data_raw.scalars));
  FPCFG = FPCFG(matches(FPCFG,"Fi"+digitsPattern+"i"));

  % Photometry never turned on, don't extract
  if isempty(FPCFG), PHOTOM = {}; end
end


%% Pulse table (for use later)
isOpto = isfield(data_raw.epocs,'Brst');
Ptable = table();
Bdata  = [];

if isOpto
  Ptable.Onset__sec     = data_raw.epocs.Pls_.onset;
  Ptable.EpochNumber(:) = 0.0;
  Ptable.PulseNumber(:) = 0;
  for bb = 1:numel(data_raw.epocs.Brst.onset)
    pmask = (data_raw.epocs.Pls_.onset >= data_raw.epocs.Brst.onset(bb));
    Ptable.EpochNumber = Ptable.EpochNumber + pmask;
    Ptable.PulseNumber(pmask) = (1:sum(pmask))';
  end

  Bdata = data_raw.epocs.Brst;
  Bdata.maxBurstTime = ceil(max(Bdata.offset-Bdata.onset));
  if isempty(cfg.seizurerange__sec)
    cfg.seizurerange__sec(1) = min(-450,-Bdata.maxBurstTime-30);
    cfg.seizurerange__sec(2) = max(300, Bdata.maxBurstTime+210);    
  end
end

if isempty(cfg.seizurerange__sec)
  cfg.seizurerange__sec = [-450 300];
end
cfg.seizurerange__sec


% Identify stim stream      
cfg.stim_stream = [];      
if isfield(data_raw.streams,'Wav1')
  cfg.stim_stream = 'Wav1';
elseif isfield(data_raw.streams,'WavA')
  cfg.stim_stream = 'WavA';
else
  sfields = fieldnames(data_raw.streams);
  luxmask = startsWith(sfields,'Lux');
  if any(luxmask)
    cfg.stim_stream = sfields(luxmask);
    cfg.stim_stream = cfg.stim_stream{1};
  end
end    

% Extract Power % values
if isfield(data_raw.epocs,'Pls_')
  data_raw.epocs.Pls_.voltage = nan(size(data_raw.epocs.Pls_.onset));
  if ~isempty(cfg.stim_stream)
    stimfs = data_raw.streams.(cfg.stim_stream).fs;
    PSon   = data_raw.epocs.Pls_.onset  - data_raw.time_ranges(1);
    PSon   = round(PSon  * stimfs) + 3;
    PSmask = PSon >= 1 & PSon <= numel(data_raw.streams.(cfg.stim_stream).data);
    PSon   = PSon(PSmask);
    Pstim  = data_raw.streams.(cfg.stim_stream).data(PSon) * 10;            
    data_raw.epocs.Pls_.voltage(PSmask) = Pstim;  
  end
end

%% Prepare extraction indices

fs      = data_raw.streams.(FILTEEG).fs;
eegtt   = (0:size(data_raw.streams.(FILTEEG).data,2)-1) / fs;
eegtt   = eegtt + data_raw.time_ranges(1);

cfg.seizureidx  = round(fs * cfg.seizurerange__sec);
cfg.seizureidx  = cfg.seizureidx(1):cfg.seizureidx(2);

if ~isempty(PHOTOM)
  PHOTOM  = sort(PHOTOM);
  phfs    = data_raw.streams.(PHOTOM{1}).fs;
  photott = (0:size(data_raw.streams.(PHOTOM{1}).data,2)-1) / phfs;
  photott = photott + data_raw.time_ranges(1);
  cfg.photomidx  = round(phfs * cfg.seizurerange__sec);
  cfg.photomidx  = cfg.photomidx(1):cfg.photomidx(2);
  cfg.photom_movmedian = round(cfg.photom_movmedian__sec*phfs);
end


%% Update EEG data
   
% Common data
sztable.TDTBlock(:)          = string(data_raw.info.blockname);
sztable.EEGfs__hz(:)         = fs;

if isOpto
  sztable.Burst(:)             = {data_raw.epocs.Brst};
  sztable.Pulse(:)             = {data_raw.epocs.Pls_};
  sztable.PulseWidth__ms(:)    = 1000*median(data_raw.epocs.Pls_.offset-data_raw.epocs.Pls_.onset);
  sztable.PulseFreq__hz(:)     = 1/median(diff(data_raw.epocs.Pls_.onset));
  sztable.StimDuration__sec(:) = median(data_raw.epocs.Brst.offset - data_raw.epocs.Brst.onset);  
  
  for ss = 1:height(sztable)
    
    eidx = sum(round(sztable.DivergentPoint__sec(ss)) >= round(Bdata.onset)-5);
    if eidx == 0 
      sztable.Epoch(ss)            = 0;
      sztable.EpochStart__sec(ss)  = 0;
      sztable.EpochOffset__sec(ss) = nan;
      sztable.PulseOffset(ss)      = nan;          
    else
      sztable.Epoch(ss)            = eidx;
      sztable.EpochStart__sec(ss)  = sztable.Burst{ss}.onset(eidx);
      sztable.EpochOffset__sec(ss) = sztable.DivergentPoint__sec(ss) - Bdata.onset(eidx);
      sztable.PulseOffset(ss)      = sum(sztable.DivergentPoint__sec(ss) > Ptable.Onset__sec(Ptable.EpochNumber == eidx));          
    end
      
    bmask = sztable.Burst{ss}.onset  >= sztable.DivergentPoint__sec(ss)+cfg.seizurerange__sec(1) & ...
            sztable.Burst{ss}.onset  <= sztable.DivergentPoint__sec(ss)+cfg.seizurerange__sec(2);
    sztable.Burst{ss}.onset  = sztable.Burst{ss}.onset(bmask);
    sztable.Burst{ss}.offset = sztable.Burst{ss}.offset(bmask);
    sztable.Burst{ss}.data   = [];

    pmask = sztable.Pulse{ss}.onset  >= sztable.DivergentPoint__sec(ss)+cfg.seizurerange__sec(1) & ...
            sztable.Pulse{ss}.onset  <= sztable.DivergentPoint__sec(ss)+cfg.seizurerange__sec(2);
    sztable.Pulse{ss}.onset  = sztable.Pulse{ss}.onset(pmask);
    sztable.Pulse{ss}.offset = sztable.Pulse{ss}.offset(pmask);
    sztable.Pulse{ss}.data   = [];
    sztable.Pulse{ss}.voltage = sztable.Pulse{ss}.voltage(pmask);
  end
  
end


%% Process seizure data

getSZdata();

if ~isempty(PHOTOM)
  getPHdata();
end


%% Save data
README = getREADME();

szfile = cell(height(sztable),1);
szmask = true(height(sztable),1);
for ss = 1:height(sztable)
  szfile{ss} = fullfile(outdir,sztable.SeizureID{ss});
  if exist([szfile{ss},'.mat'], 'file') && ~cfg.overwrite_existing
    szmask(ss) = false;
  end
end
sztable_new = sztable(szmask,:);
szfile = szfile(szmask);

if ~exist(outdir, 'dir')
  mkdir(outdir);
end

for ss = 1:height(sztable_new)
  fprintf('Saving seizure "%s" ...\n', szfile{ss});

  % Save previous SzViewer history data
  sz_ = table2struct(sztable_new(ss,:));
  sz_.README = README;
  sz_.cfg    = cfg;
  sz_.cfg.seizureidx = sz_.cfg.seizureidx([1 end]);
  if isfield(cfg,'photomidx')
    sz_.cfg.photomidx  = sz_.cfg.photomidx([1 end]);
  end
  sz_.szviewerapp = struct();
  save(szfile{ss},'-struct','sz_');

end


%%
  function getSZdata()

    if cfg.keep_raw 
      if ~isempty(RAWEEG)
        fprintf('Extracting Raw signal ... \n');
      else
        fprintf('No Raw signal available for extraction ... \n');
      end
    end
      
    sztable.Duration__sec = sztable.EndTime__sec - sztable.DivergentPoint__sec;
    
    seizure0 = zeros(height(sztable),1);
    seizureL = zeros(height(sztable),1);
    for jj = 1:height(sztable)
      [~, seizure0(jj)] = min(abs(eegtt - sztable.DivergentPoint__sec(jj)));
      [~, seizureL(jj)] = min(abs(eegtt - sztable.EndTime__sec(jj)));
    end
    seizureL = seizureL - seizure0;
    sztable.szEEGi(:,1)  = find(cfg.seizureidx==0);
    sztable.szEEGi(:,2)  = sztable.szEEGi(:,1)  + seizureL;

    [nchan, nsamp] = size(data_raw.streams.(FILTEEG).data);
    [XX,YY] = meshgrid(cfg.seizureidx, seizure0);
    XY = XX + YY;
    sztable.EEG_timestamp = XY / fs;
    sztable.EEG_timestamp = sztable.EEG_timestamp + data_raw.time_ranges(1);
    sztable.nChan(:) = nchan;

    XY(XY < 1) = 1;
    XY(XY > nsamp) = nsamp;
    XYt = XY';
    for cc = 1:nchan      
      szeeg = table();
      szeeg.EEG_filt = reshape(data_raw.streams.(FILTEEG).data(cc,XYt), size(XYt))';

      if cfg.keep_raw && ~isempty(RAWEEG)
        szeeg.EEG_raw  = reshape(data_raw.streams.(RAWEEG).data(cc,XYt), size(XYt))';
      end
      
      if cc == 1
        sztable.EEG = szeeg;
      else
        sztable.(['EEG',num2str(cc)]) = szeeg;
      end
    end
    
  end

%%
  function getPHdata()

    sztable.PHOTOMfs__hz(:)    = phfs;
    sztable.PHOTOMmovmedian(:) = cfg.photom_movmedian;
    sztable.PHOTOMsetup        = repmat(mean(data_raw.scalars.(FPCFG{1}).data,2)', height(sztable), 1);
    if numel(FPCFG) > 1
      sztable.PHOTOMsetup2     = repmat(mean(data_raw.scalars.(FPCFG{2}).data,2)', height(sztable), 1);
    end
    % FIXME: need update for dual-optrode photometry
    
    seizure0 = zeros(height(sztable),1);
    seizureL = zeros(height(sztable),1);
    for jj = 1:height(sztable)
      [~, seizure0(jj)] = min(abs(photott - sztable.DivergentPoint__sec(jj)));
      [~, seizureL(jj)] = min(abs(photott - sztable.EndTime__sec(jj)));
    end
    seizureL = seizureL - seizure0;
    sztable.szPHOTOMi(:,1)  = find(cfg.photomidx==0);
    sztable.szPHOTOMi(:,2)  = sztable.szPHOTOMi(:,1)  + seizureL;

    nsamp = numel(data_raw.streams.(PHOTOM{1}).data);
    [XX,YY] = meshgrid(cfg.photomidx, seizure0);
    XY = XX + YY;
    sztable.PHOTOM_timestamp = XY / phfs;
    sztable.PHOTOM_timestamp = sztable.PHOTOM_timestamp + data_raw.time_ranges(1);
    XY(XY < 1) = 1;
    XY(XY > nsamp) = nsamp;

    for cc = 1:numel(PHOTOM)
      data = data_raw.streams.(PHOTOM{cc}).data';
      base = movmedian(data, cfg.photom_movmedian);
      
      szph = table();
      szph.PHOTOM_raw = reshape(data(XY), size(XY));
      szph.PHOTOM_F   = reshape(base(XY), size(XY));
      szph.PHOTOM_dF  = szph.PHOTOM_raw ./ szph.PHOTOM_F; 
      
      % name mapping
      ph_name = PHOTOM{cc};
      if numel(PHOTOR) == 1
        ph_name = ph_name(1:3);
      elseif numel(PHOTOR) == 2
        switch ph_name
          case {'GCa1','GC1A'}
            ph_name = 'GCa';
          case {'RCa1','RC1A'}
            ph_name = 'RCa';
          case {'Isb1','Is1A'}
            ph_name = 'Isb'; 
          case {'IGa1','IG1A'}
            ph_name = 'IGa';
          case {'IRa1','IR1A'}
            ph_name = 'IRa';            
          case {'GCa2','GC2A'}
            ph_name = 'GCa2';
          case {'RCa2','RC2A'}
            ph_name = 'RCa2';
          case {'Isb2','Is2A'}
            ph_name = 'Isb2'; 
          case {'IGa2','IG2A'}
            ph_name = 'IGa2';
          case {'IRa2','IR2A'}
            ph_name = 'IRa2';            
        end
      end
%       ['PHOTOM_',ph_name]
      sztable.(['PHOTOM_',ph_name]) = szph;
    end

  end

  for ff = 1:numel(PHOTOM)
    data_raw.streams.(PHOTOM{ff}).data = data_raw.streams.(PHOTOM{ff}).data';
    data_raw.streams.(PHOTOM{ff}).base = ...
      movmedian(data_raw.streams.(PHOTOM{ff}).data, cfg.photom_movmedian);
  end  

  
  %% Self description
  function readme = getREADME()
    readme = struct();
    
    readme.cfg.VERSION           = 'seizurego() script version';
    readme.cfg.date              = 'datetime() that the seizurego was executed';
    readme.cfg.blockname         = 'TDT data block name';
    readme.cfg.seizurerange__sec = 'Seizure data range clipped';
    readme.cfg.seizureTS__sec    = 'Vector of seizure timestamps for the clipped EEG';
    readme.cfg.review            = 'true for manual seizure timing review';

    readme.TDTBlock       = 'TDT data block name';
    readme.EXPID          = 'Unique ID for the TDT recording';
    readme.Mouse          = 'Mouse ID';

    readme.SeizureType    = 'HYP, LVF, Unclear, Unclassified';
    readme.RacineScore    = 'SunLab modified Racine score';
    readme.DivergentPoint__sec = 'Start of the seizure in the recording in seconds';
    readme.EndTime__sec   = 'End of the seizure in the recording in seconds';
    readme.Duration__sec  = 'Duration of the seizure in seconds';

    readme.EEGfs__hz      = 'Sampling frequency of the recording';    
    readme.szEEGi         = '[start end] indices of the seizure in the clipped EEG';    
    readme.EEG_timestamp  = 'Seizure relative timestamps of the clippsed EEG';
    
    readme.Cam1TS__sec    = 'Frame time stamps for associated Cam1 video snippet';
    readme.Cam2TS__sec    = 'Frame time stamps for associated Cam2 video snippet';
    
    readme.EEG.EEG_raw    = 'Clipped raw seizure EEG';
    readme.EEG.EEG_filt   = 'Clipped line-noise filtered seizure EEG';
    readme.EEG2           = 'EEG signal for recordings with Ch2; same structure as EEG.';
    readme.EEG3           = 'EEG signal for recordings with Ch3; same structure as EEG';
    readme.EEG4           = 'EEG signal for recordings with Ch4; same structure as EEG';
    readme.EEG5           = 'EEG signal for recordings with Ch5; same structure as EEG';
    readme.EEG6           = 'EEG signal for recordings with Ch6; same structure as EEG';
    readme.EEG7           = 'EEG signal for recordings with Ch7; same structure as EEG.';
    readme.EEG8           = 'EEG signal for recordings with Ch8; same structure as EEG';
    readme.EEG9           = 'EEG signal for recordings with Ch9; same structure as EEG';
    readme.EEG10          = 'EEG signal for recordings with Ch10; same structure as EEG';
    readme.EEG11          = 'EEG signal for recordings with Ch11; same structure as EEG';
    readme.EEG12          = 'EEG signal for recordings with Ch12; same structure as EEG';
    
  end


end