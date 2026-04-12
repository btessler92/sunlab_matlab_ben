function sztable = seizurego_KA(blockpath,mouse,sztable, outdir)
%% SZREVIEW.m
%   seizurego(blockpath, sztable, outdir)
% Process seizure data.

cfg.VERSION = 'Kainic Acid Protocol: v2.10 2021.4.13';

cfg.seizurerange__sec = [-60 240];
cfg.date = datetime();


%% Preparation
datapath_ = fullfile(blockpath,'matlab_eeggo_*');
datapath_ = dir(datapath_);
datapath  = [];
for ii = 1:numel(datapath_)
  mname = strtok(datapath_(ii).name(14:end),'-');
  if contains(mouse, mname)
    datapath = datapath_(ii);
    break;
  end
end
if isempty(datapath)
  error('No matlab_eeggo preprocessed data found.');
end
datapath = fullfile(datapath(1).folder, datapath(1).name);


%% Load EEG data
disp(['Loading data from "',datapath,'" ...']);

tdtmat_ = dir(fullfile(blockpath,'*.mat'));
tdtmat  = [];
if numel(tdtmat_) > 1
  for ii = 1:numel(tdtmat_)
    mname = strtok(tdtmat_(ii).name,'-');
    if contains(mouse, mname)
      tdtmat = tdtmat_(ii);
      break;
    end    
  end  
else
  tdtmat = tdtmat_;
end

if isempty(tdtmat)
  error('No raw TDT MAT file found.');
end
tdtmat = fullfile(blockpath,tdtmat.name);
data_raw = load(tdtmat);

data_filt   = load(fullfile(datapath,'data_filt'));
% eegpower    = load(fullfile(datapath,'eegpower'));
eegbands    = load(fullfile(datapath,'eegbands_filt'));
hfo         = load(fullfile(datapath,'hfo'));
% data_raw.streams.(RAWEEG).data = data_raw.streams.(RAWEEG).data(data_filt.ipsi_CA1_channel,:);

RAWEEG = data_filt.cfg.raweeg_stream;
data_raw.streams.(RAWEEG).data    = data_raw.streams.(RAWEEG).data(data_filt.ipsi_CA1_channel,:);
data_filt.streams.(RAWEEG).data   = data_filt.streams.(RAWEEG).data(data_filt.ipsi_CA1_channel,:);


fs          = data_filt.streams.(RAWEEG).fs;
eegtt       = (0:size(data_filt.streams.(RAWEEG).data,2)-1) / fs;
cfg.seizureidx  = round(fs * cfg.seizurerange__sec);
cfg.seizureidx  = cfg.seizureidx(1):cfg.seizureidx(2);
cfg.seizureTS__sec = cfg.seizureidx / fs;

cfg.eegbands    = eegbands.cfg;
% cfg.eegpower    = eegpower.cfg_eegbands;
cfg.hfo.ripple  = hfo.ripple.cfg;
cfg.hfo.fastrip = hfo.fastrip.cfg;
cfg.hfo.overlap = hfo.cfg_overlap;
cfg.hfo.ripple.sd  = hfo.ripple.sd;
cfg.hfo.fastrip.sd = hfo.fastrip.sd;

seizure0 = [];

%% Calculate power

% eeg.bandpass_eeg()
cfg.eegbands2 = struct();
cfg.eegbands2.band__hz.theta   = 8;
cfg.eegbands2.band__hz.beta    = [10  40];
cfg.eegbands2.fs__hz           = fs;

cfg.eegpower = struct();
cfg.eegpower.fs__hz        = fs;
cfg.eegpower.window__sec   = 0.5;
cfg.eegpower.normalized    = true;
cfg.eegpower.hampelwin__ms = 0; %50;

[eegbands2.data, cfg.eegbands2] = sunlab.eeg.bandpass_eeg_v4( ...
  data_filt.streams.(RAWEEG).data(data_filt.ipsi_CA1_channel,:), cfg.eegbands2);
FF = fieldnames(eegbands2.data);
for ff = 1:numel(FF)
  eegbands.data.(FF{ff}) = eegbands2.data.(FF{ff});
end

[eegpower.bands, eegpower.cfg] = ...
    sunlab.eeg.compute_eegpower(eegbands.data, cfg.eegpower);


%% Update EEG data
   
% Common data
sztable.TDTBlock(:)          = string(cfg.blockname);
sztable.EEGfs__hz(:)         = fs;
% sztable.HistBinsize__sec(:)  = hfo.ripple.hist_cfg.binsize__sec;


%% Process seizure data

getSZdata();


%% Save data
README = getREADME();

for ss = 1:height(sztable)

  szfile = fullfile(outdir,sztable.SeizureID{ss});
  fprintf('Saving seizure "%s" ...\n', szfile);
 
  % Save video
  vidrange = sztable.OnsetPatternStart__sec(ss) + cfg.seizurerange__sec;  
  [sztable.TSCam1{ss}, sztable.TSCam2{ss}] = ....
      sunlab.seizurego.extractVideo(data_filt, vidrange, blockpath, szfile);
  
  % Save previous SzViewer history data
  % FIXME: keep existing HFOs is changed in Reviewer App
  sz_ = table2struct(sztable(ss,:));
  sz_.README = README;
  sz_.cfg    = cfg;
  sz_.szviewerapp = struct();
  
  if exist([szfile,'.mat'],'file')
    vars = who('-file',[szfile,'.mat']);
    if ismember('szviewerapp',vars)
      szdat = load(szfile,'szviewerapp');
      sz_.szviewerapp = szdat.szviewerapp;
    end
  end
  save(szfile,'-struct','sz_');
    
  % Summary plot
  szfig = sunlab.seizurego.plot_seizure(blockname, sz_, cfg);
  print(szfig, '-djpeg', '-r300', [szfile,'.jpg'])  
end


%%
  function getSZdata()

    sztable.Duration__sec = sztable.EndTime__sec - sztable.OnsetPatternStart__sec;
    
    seizure0 = zeros(height(sztable),1);
    seizureL = zeros(height(sztable),1);
    for jj = 1:height(sztable)
      [~, seizure0(jj)] = min(abs(eegtt - sztable.OnsetPatternStart__sec(jj)));
      [~, seizureL(jj)] = min(abs(eegtt - sztable.EndTime__sec(jj)));
    end
    seizureL = seizureL - seizure0;
    sztable.szEEGi(:,1)  = find(cfg.seizureidx==0);
    sztable.szEEGi(:,2)  = sztable.szEEGi(:,1)  + seizureL;

    [XX,YY] = meshgrid(cfg.seizureidx, seizure0);
    XY = XX + YY;
    XY(XY < 1) = 1;
    XY(XY > numel(data_raw.streams.(RAWEEG).data)) = numel(data_raw.streams.(RAWEEG).data);
    sztable.EEG_timestamp = XY / fs;

    szeeg = table();
    szeeg.EEG_raw           = data_raw.streams.(RAWEEG).data(XY);
    szeeg.EEG_filt          = data_filt.streams.(RAWEEG).data(XY);
    szeeg.EEG_ripple        = eegbands.data.ripple(XY)  / hfo.ripple.sd;
    szeeg.EEG_frip          = eegbands.data.fastrip(XY) / hfo.fastrip.sd;
    szeeg.Power_broadband   = eegpower.bands.base(XY);
    szeeg.Power_thetaband   = eegpower.bands.theta(XY);
    szeeg.Power_betaband    = eegpower.bands.beta(XY);
    szeeg.Power_rippleband  = eegpower.bands.ripple(XY);
    szeeg.Power_fripband    = eegpower.bands.fastrip(XY);
    sztable.EEG = szeeg;


    % HFO list
    hfotable   = table();
    warning off
    for jj = 1:height(sztable)
      ht = hfo.ripple.segments.start__sec >= sztable.EEG_timestamp(jj,1) & ...
           hfo.ripple.segments.start__sec <= sztable.EEG_timestamp(jj,end);
      hfotable.ripple{jj} = hfo.ripple.segments(ht,{'start__sec','end__sec','overlap'});
      if ~isempty(hfotable.ripple{jj})
        hfotable.ripple{jj}.start__sec = hfotable.ripple{jj}.start__sec - sztable.OnsetPatternStart__sec(jj);
        hfotable.ripple{jj}.end__sec   = hfotable.ripple{jj}.end__sec   - sztable.OnsetPatternStart__sec(jj);
        hfotable.ripple{jj}.normstart__pc = hfotable.ripple{jj}.start__sec / sztable.Duration__sec(jj);
      end
      
      ht = hfo.fastrip.segments.start__sec >= sztable.EEG_timestamp(jj,1) & ...
           hfo.fastrip.segments.start__sec <= sztable.EEG_timestamp(jj,end);
      hfotable.frip{jj} = hfo.fastrip.segments(ht,{'start__sec','end__sec','overlap'});
      if ~isempty(hfotable.frip{jj})
        hfotable.frip{jj}.start__sec = hfotable.frip{jj}.start__sec - sztable.OnsetPatternStart__sec(jj);
        hfotable.frip{jj}.end__sec   = hfotable.frip{jj}.end__sec   - sztable.OnsetPatternStart__sec(jj);
        hfotable.frip{jj}.normstart__pc = hfotable.frip{jj}.start__sec / sztable.Duration__sec(jj);
      end      
    end
    warning on
    sztable.HFOlist = hfotable;
    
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
    readme.OnsetPatternStart__sec = 'Start of the seizure in the recording in seconds';
    readme.EndTime__sec   = 'End of the seizure in the recording in seconds';
    readme.Duration__sec  = 'Duration of the seizure in seconds';

    readme.EEGfs__hz      = 'Sampling frequency of the recording';    
    readme.szEEGi         = '[start end] indices of the seizure in the clipped EEG';    
    readme.EEG_timestamp  = 'Seizure relative timestamps of the clippsed EEG';
    
    readme.Cam1TS__sec    = 'Frame time stamps for associated Cam1 video snippet';
    readme.Cam2TS__sec    = 'Frame time stamps for associated Cam2 video snippet';
    
    readme.EEG.EEG_raw           = 'Clipped raw seizure EEG';
    readme.EEG.EEG_filt          = 'Clipped line-noise filtered seizure EEG';
    readme.EEG.EEG_ripple        = 'Clipped line-noise filtered ripple-band seizure EEG';
    readme.EEG.EEG_frip          = 'Clipped line-noise filtered fast ripple band seizure EEG';
    readme.EEG.Power_broadband   = 'Clipped broad-band EEG signal power';
    readme.EEG.Power_thetaband   = 'Clipped 3-8 Hz EEG signal power';
    readme.EEG.Power_betaband    = 'Clipped 10-40 Hz EEG signal power';
    readme.EEG.Power_rippleband  = 'Clipped 80-200 Hz EEG signal power';
    readme.EEG.Power_fripband    = 'Clipped 250-500 Hz EEG signal power';
    
  end


end