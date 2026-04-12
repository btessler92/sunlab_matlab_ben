function sztable = seizurego_ChR2(blockpath, mouse, sztable, outdir)
%% SZREVIEW.m
%   seizurego(blockpath, sztable, outdir)
% Process seizure data.

cfg.VERSION = 'Optostim Protocol: v3.7 2021.3.29';

cfg.seizurerange__sec = [-60 240];
cfg.date = datetime();


%% Preparation
[~,blockname] = fileparts(blockpath);
cfg.blockname = string(blockname);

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

data_filt       = load(fullfile(datapath,'data_filt'));
data_rmstim     = load(fullfile(datapath,'data_filt_rmstim'));
eegbands_filt   = load(fullfile(datapath,'eegbands_filt'));
eegbands_rmstim = load(fullfile(datapath,'eegbands_filt_rmstim'));
% eegpower_filt   = load(fullfile(datapath,'eegpower_filt'));
% eegpower_rmstim = load(fullfile(datapath,'eegpower_filt_rmstim'));
hfo_filt        = load(fullfile(datapath,'hfo_filt'));
hfo_rmstim      = load(fullfile(datapath,'hfo_filt_rmstim'));

RAWEEG = data_filt.cfg.raweeg_stream;
data_raw.streams.(RAWEEG).data    = data_raw.streams.(RAWEEG).data(data_filt.ipsi_CA1_channel,:);
data_filt.streams.(RAWEEG).data   = data_filt.streams.(RAWEEG).data(data_filt.ipsi_CA1_channel,:);
% data_rmstim.streams.Raw1.data = data_rmstim.streams.Raw1.data(data_filt.ipsi_CA1_channel,:);

fs    = data_filt.streams.(RAWEEG).fs;
eegtt = (0:size(data_filt.streams.(RAWEEG).data,2)-1) / fs;
cfg.seizureidx  = round(fs * cfg.seizurerange__sec);
cfg.seizureidx  = cfg.seizureidx(1):cfg.seizureidx(2);
cfg.seizureTS__sec = cfg.seizureidx / fs;

% histT = hfo.ripple.histT__sec;
% cfg.szhistidx = round(cfg.seizurerange__sec / hfo.ripple.hist_cfg.binsize__sec);
% cfg.szhistidx = cfg.szhistidx(1):cfg.szhistidx(2);
% cfg.histTS__sec = cfg.szhistidx * hfo.ripple.hist_cfg.binsize__sec;

cfg.eegbands    = eegbands_filt.cfg;
% cfg.eegpower    = eegpower_filt.cfg_eegbands;
cfg.hfo.ripple  = hfo_filt.ripple.cfg;
cfg.hfo.fastrip = hfo_filt.fastrip.cfg;
cfg.hfo.overlap = hfo_filt.cfg_overlap;


%% Calculate power

cfg.eegpower = struct();
cfg.eegpower.fs__hz        = fs;
cfg.eegpower.window__sec   = 0.5;
cfg.eegpower.normalized    = true;
cfg.eegpower.hampelwin__ms = 0; %50;

[eegpower_filt.bands, eegpower_filt.cfg] = ...
    sunlab.eeg.compute_eegpower(eegbands_filt.data, cfg.eegpower);
[eegpower_rmstim.bands, eegpower_rmstim.cfg] = ...
    sunlab.eeg.compute_eegpower(eegbands_rmstim.data, cfg.eegpower);


%% Pulse table (for use later)
P = table();
P.Onset__sec     = data_filt.epocs.Pls_.onset;
P.EpochNumber(:) = 0.0;
P.PulseNumber(:) = 0;
for bb = 1:numel(data_filt.epocs.Brst.onset)
  pmask = (data_filt.epocs.Pls_.onset >= data_filt.epocs.Brst.onset(bb));
  P.EpochNumber = P.EpochNumber + pmask;
  P.PulseNumber(pmask) = (1:sum(pmask))';
end

B = data_filt.epocs.Brst;
seizure0 = [];
% szhist0  = [];


%% Update EEG data
   
% Common data
sztable.TDTBlock(:)          = string(cfg.blockname);
sztable.StimMode             = string(sztable.StimMode);
sztable.Burst(:)             = {data_filt.epocs.Brst};
sztable.Pulse(:)             = {data_filt.epocs.Pls_};
sztable.PulseWidth__ms(:)    = 1000*median(data_filt.epocs.Pls_.offset-data_filt.epocs.Pls_.onset);
sztable.PulseFreq__hz(:)     = 1/median(diff(data_filt.epocs.Pls_.onset));
sztable.StimDuration__sec(:) = median(data_filt.epocs.Brst.offset - data_filt.epocs.Brst.onset);
sztable.EEGfs__hz(:)         = fs;
% sztable.HistBinsize__sec(:)  = hfo_filt.ripple.hist_cfg.binsize__sec;


%% Process seizure data

% Update seizure data after review
getSZdata();

% Now get the reference baseline for subtraction
getNSZdata();
  
for ss = 1:height(sztable)
  bmask = sztable.Burst{ss}.onset  >= sztable.OnsetPatternStart__sec(ss)+cfg.seizurerange__sec(1) & ...
          sztable.Burst{ss}.onset  <= sztable.OnsetPatternStart__sec(ss)+cfg.seizurerange__sec(2);
  sztable.Burst{ss}.onset  = sztable.Burst{ss}.onset(bmask);
  sztable.Burst{ss}.offset = sztable.Burst{ss}.offset(bmask);
  sztable.Burst{ss}.data   = [];
  
  pmask = sztable.Pulse{ss}.onset  >= sztable.OnsetPatternStart__sec(ss)+cfg.seizurerange__sec(1) & ...
          sztable.Pulse{ss}.onset  <= sztable.OnsetPatternStart__sec(ss)+cfg.seizurerange__sec(2);
  sztable.Pulse{ss}.onset  = sztable.Pulse{ss}.onset(pmask);
  sztable.Pulse{ss}.offset = sztable.Pulse{ss}.offset(pmask);
  sztable.Pulse{ss}.data   = [];
end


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
    
  szfig = sunlab.seizurego.plot_seizure(blockname, sz_, cfg);
  print(szfig, '-djpeg', '-r300', fullfile(outdir,[sz_.SeizureID,'.jpg']));
  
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
    sztable.szEEGi(:,1)          = find(cfg.seizureidx==0);
    sztable.szEEGi(:,2)          = sztable.szEEGi(:,1)  + seizureL;
    
    for jj = 1:height(sztable)
      
      eidx = sum(round(sztable.OnsetPatternStart__sec(jj)) >= round(B.onset));
      if eidx == 0 
        sztable.Epoch(jj)            = 0;
        sztable.EpochOffset__sec(jj) = nan;
        sztable.PulseOffset(jj)      = nan;          
        sztable.StimFreeStart__sec(jj)    = 0;
        sztable.StimFreeDuration__sec(jj) = sztable.Duration__sec(jj);
        sztable.StimFreeEEGi(jj,1)        = sztable.szEEGi(jj,1);
      else
        sztable.Epoch(jj)            = eidx;
        sztable.EpochOffset__sec(jj) = sztable.OnsetPatternStart__sec(jj) - B.onset(eidx);
        sztable.PulseOffset(jj)      = sum(sztable.OnsetPatternStart__sec(jj) > P.Onset__sec(P.EpochNumber == eidx));          
        sztable.StimFreeStart__sec(jj)    = B.offset(eidx);
        sztable.StimFreeDuration__sec(jj) = sztable.EndTime__sec(jj) - B.offset(eidx);
        [~,sztable.StimFreeEEGi(jj,1)]    = min(abs(eegtt - B.offset(eidx)));
        sztable.StimFreeEEGi(jj,1)        = max(1,sztable.StimFreeEEGi(jj,1)  - seizure0(jj) + sztable.szEEGi(jj,1));
      end

      % Calculate stim-free end time
      if eidx >= numel(B.onset) || sztable.EndTime__sec(jj) < B.onset(eidx+1)
        sztable.StimFreeEEGi(jj,2)  = sztable.szEEGi(jj,2);
      else
        % these seizure runs into the next epoch        
        [~, sflen]  = min(abs(eegtt - B.onset(eidx+1)));
        sflen  = sflen  - seizure0(jj);
        
        sztable.StimFreeEEGi(jj,2)  = sztable.szEEGi(jj,1)  + sflen  - 1;
      end
      
    end

    [XX,YY] = meshgrid(cfg.seizureidx, seizure0);
    XY = XX + YY;
    sztable.EEG_timestamp = XY / fs;

    szeeg  = table();
    szeeg.EEG_raw           = data_raw.streams.(RAWEEG).data(XY);
    szeeg.EEG_filt          = data_filt.streams.(RAWEEG).data(XY);
    szeeg.EEG_ripple        = eegbands_filt.data.ripple(XY)  / hfo_filt.ripple.sd;
    szeeg.EEG_frip          = eegbands_filt.data.fastrip(XY) / hfo_filt.fastrip.sd;
    szeeg.Power_broadband   = eegpower_filt.bands.base(XY);
    szeeg.Power_thetaband   = eegpower_filt.bands.theta(XY);
    szeeg.Power_betaband    = eegpower_filt.bands.beta(XY);
    szeeg.Power_rippleband  = eegpower_filt.bands.ripple(XY);
    szeeg.Power_fripband    = eegpower_filt.bands.fastrip(XY);

    szeeg_rmstim  = table();
    szeeg_rmstim.EEG_rmstim        = data_rmstim.streams.(RAWEEG).data(XY);
    szeeg_rmstim.EEG_ripple        = eegbands_rmstim.data.ripple(XY)  / hfo_rmstim.ripple.sd;
    szeeg_rmstim.EEG_frip          = eegbands_rmstim.data.fastrip(XY) / hfo_rmstim.fastrip.sd;
    szeeg_rmstim.Power_broadband   = eegpower_rmstim.bands.base(XY);
    szeeg_rmstim.Power_thetaband   = eegpower_rmstim.bands.theta(XY);
    szeeg_rmstim.Power_betaband    = eegpower_rmstim.bands.beta(XY);
    szeeg_rmstim.Power_rippleband  = eegpower_rmstim.bands.ripple(XY);
    szeeg_rmstim.Power_fripband    = eegpower_rmstim.bands.fastrip(XY);
    
    sztable.EEG = szeeg;
    sztable.EEG_rmstim = szeeg_rmstim;

    
    % Extract HFO list
    hfotable          = table();
    hfotable_rmstim   = table();
    warning off
    for jj = 1:height(sztable)
      
      % Ripples
      ht = hfo_filt.ripple.segments.start__sec >= sztable.EEG_timestamp(jj,1) & ...
           hfo_filt.ripple.segments.start__sec <= sztable.EEG_timestamp(jj,end);
      hfotable.ripple{jj} = hfo_filt.ripple.segments(ht,{'start__sec','end__sec','overlap'});
      if ~isempty(hfotable.ripple{jj})
        hfotable.ripple{jj}.start__sec = hfotable.ripple{jj}.start__sec - sztable.OnsetPatternStart__sec(jj);
        hfotable.ripple{jj}.end__sec   = hfotable.ripple{jj}.end__sec   - sztable.OnsetPatternStart__sec(jj);
        hfotable.ripple{jj}.normstart__pc = hfotable.ripple{jj}.start__sec / sztable.Duration__sec(jj);
      end
      
      ht = hfo_rmstim.ripple.segments.start__sec >= sztable.EEG_timestamp(jj,1) & ...
           hfo_rmstim.ripple.segments.start__sec <= sztable.EEG_timestamp(jj,end);
      hfotable_rmstim.ripple{jj} = hfo_rmstim.ripple.segments(ht,{'start__sec','end__sec','overlap'});
      if ~isempty(hfotable_rmstim.ripple{jj})
        hfotable_rmstim.ripple{jj}.start__sec = hfotable_rmstim.ripple{jj}.start__sec - sztable.OnsetPatternStart__sec(jj);
        hfotable_rmstim.ripple{jj}.end__sec   = hfotable_rmstim.ripple{jj}.end__sec   - sztable.OnsetPatternStart__sec(jj);
        hfotable_rmstim.ripple{jj}.normstart__pc = hfotable_rmstim.ripple{jj}.start__sec / sztable.Duration__sec(jj);
      end
      
      % Fast ripples
      ht = hfo_filt.fastrip.segments.start__sec >= sztable.EEG_timestamp(jj,1) & ...
           hfo_filt.fastrip.segments.start__sec <= sztable.EEG_timestamp(jj,end);
      hfotable.frip{jj} = hfo_filt.fastrip.segments(ht,{'start__sec','end__sec','overlap'});
      if ~isempty(hfotable.frip{jj})
        hfotable.frip{jj}.start__sec = hfotable.frip{jj}.start__sec - sztable.OnsetPatternStart__sec(jj);
        hfotable.frip{jj}.end__sec   = hfotable.frip{jj}.end__sec   - sztable.OnsetPatternStart__sec(jj);
        hfotable.frip{jj}.normstart__pc = hfotable.frip{jj}.start__sec / sztable.Duration__sec(jj);
      end

      ht = hfo_rmstim.fastrip.segments.start__sec >= sztable.EEG_timestamp(jj,1) & ...
           hfo_rmstim.fastrip.segments.start__sec <= sztable.EEG_timestamp(jj,end);
      hfotable_rmstim.frip{jj} = hfo_rmstim.fastrip.segments(ht,{'start__sec','end__sec','overlap'});
      if ~isempty(hfotable_rmstim.frip{jj})
        hfotable_rmstim.frip{jj}.start__sec = hfotable_rmstim.frip{jj}.start__sec - sztable.OnsetPatternStart__sec(jj);
        hfotable_rmstim.frip{jj}.end__sec   = hfotable_rmstim.frip{jj}.end__sec   - sztable.OnsetPatternStart__sec(jj);
        hfotable_rmstim.frip{jj}.normstart__pc = hfotable_rmstim.frip{jj}.start__sec / sztable.Duration__sec(jj);
      end
            
    end
    warning on
    sztable.HFOlist = hfotable;
    sztable.HFOlist_rmstim = hfotable_rmstim;
    
  end

%%
  function getNSZdata()
    
    szEpochs = unique(sztable.Epoch);
    nzEpochs = setdiff(unique(P.EpochNumber), szEpochs);
    sztable.nzEpochs(:) = numel(nzEpochs);
    
    % Extraction power and EEG
    epoch0 = zeros(numel(B.onset),1);
%     ehist0 = zeros(numel(B.onset),1);
    for jj = 1:numel(B.onset)
      [~, epoch0(jj)] = min(abs(eegtt - B.onset(jj)));
%       [~, ehist0(jj)]  = min(abs(histT - B.onset(jj)));
    end
    
    % Set up control comparison
    nzeeg           = table();
    hfotable        = table();
    nzeeg_rmstim    = table();
    hfotable_rmstim = table();
    emptyhfo        = table([],[],[],'VariableNames',{'start__sec','end__sec','overlap'});
%     nzhist = table();

    maxEpoch = max(diff(B.onset));
    warning off
    for jj = 1:height(sztable)

      % offset from start of epoch
      eidx = sztable.Epoch(jj);
      valid = eidx > 0 && ...
              sztable.EpochOffset__sec(jj) < maxEpoch;

      if valid
        % average response from all non-seizure epochs at the same offset
        szoff = seizure0(jj) - epoch0(eidx);
        [XX,YY] = meshgrid(cfg.seizureidx, epoch0(nzEpochs)+szoff);
        XY = XX + YY;
        XY = XY(XY(:,end) < numel(data_raw.streams.(RAWEEG).data),:); % index protection

        nzeeg.EEG_raw(jj,:)           = mean(data_raw.streams.(RAWEEG).data(XY),1);
        nzeeg.EEG_filt(jj,:)          = mean(data_rmstim.streams.(RAWEEG).data(XY),1);
        nzeeg.Power_broadband(jj,:)   = mean(eegpower_filt.bands.base(XY),1);
        nzeeg.Power_thetaband(jj,:)   = mean(eegpower_filt.bands.theta(XY),1);
        nzeeg.Power_betaband(jj,:)    = mean(eegpower_filt.bands.beta(XY),1);
        nzeeg.Power_rippleband(jj,:)  = mean(eegpower_filt.bands.ripple(XY),1);
        nzeeg.Power_fripband(jj,:)    = mean(eegpower_filt.bands.fastrip(XY),1);
%         nzeeg.Power_ripple_all(jj,:)  = mean(eegpower.ripple.allseg(XY),1);
%         nzeeg.Power_ripple_nono(jj,:) = mean(eegpower.ripple.isolate(XY),1);
%         nzeeg.Power_frip_all(jj,:)    = mean(eegpower.fastrip.allseg(XY),1);
%         nzeeg.Power_frip_nono(jj,:)   = mean(eegpower.fastrip.isolate(XY),1);

        nzeeg_rmstim.EEG_rmstim(jj,:)        = mean(data_rmstim.streams.(RAWEEG).data(XY),1);
        nzeeg_rmstim.Power_broadband(jj,:)   = mean(eegpower_rmstim.bands.base(XY),1);
        nzeeg_rmstim.Power_thetaband(jj,:)   = mean(eegpower_rmstim.bands.theta(XY),1);
        nzeeg_rmstim.Power_betaband(jj,:)    = mean(eegpower_rmstim.bands.beta(XY),1);
        nzeeg_rmstim.Power_rippleband(jj,:)  = mean(eegpower_rmstim.bands.ripple(XY),1);
        nzeeg_rmstim.Power_fripband(jj,:)    = mean(eegpower_rmstim.bands.fastrip(XY),1);
%         nzeeg_rmstim.Power_ripple_all(jj,:)  = mean(eegpower_rmstim.ripple.allseg(XY),1);
%         nzeeg_rmstim.Power_ripple_nono(jj,:) = mean(eegpower_rmstim.ripple.isolate(XY),1);
%         nzeeg_rmstim.Power_frip_all(jj,:)    = mean(eegpower_rmstim.fastrip.allseg(XY),1);
%         nzeeg_rmstim.Power_frip_nono(jj,:)   = mean(eegpower_rmstim.fastrip.isolate(XY),1);
        
        % HFO list
        hlist.ripple        = table();
        hlist.frip          = table();
        hlist_rmstim.ripple = table();
        hlist_rmstim.frip   = table();
        nzts = XY(:,[1 end]) / fs;
        for kk = 1:size(nzts,1)
          etime = B.onset(nzEpochs(kk)) + sztable.EpochOffset__sec(jj);
          
          % Ripples
          ht = hfo_filt.ripple.segments.start__sec >= nzts(kk,1) & ...
               hfo_filt.ripple.segments.start__sec <= nzts(kk,2);
          riplist = hfo_filt.ripple.segments(ht,{'start__sec','end__sec','overlap'});
          if ~isempty(riplist)
            riplist.start__sec = riplist.start__sec - etime;
            riplist.end__sec   = riplist.end__sec   - etime;
          end
          hlist.ripple = [hlist.ripple; riplist];

          ht = hfo_rmstim.ripple.segments.start__sec >= nzts(kk,1) & ...
               hfo_rmstim.ripple.segments.start__sec <= nzts(kk,2);
          riplist = hfo_rmstim.ripple.segments(ht,{'start__sec','end__sec','overlap'});
          if ~isempty(riplist)
            riplist.start__sec = riplist.start__sec - etime;
            riplist.end__sec   = riplist.end__sec   - etime;
          end
          hlist_rmstim.ripple = [hlist_rmstim.ripple; riplist];

          % Fast Ripples
          ht = hfo_filt.fastrip.segments.start__sec >= nzts(kk,1) & ...
               hfo_filt.fastrip.segments.start__sec <= nzts(kk,2);
          friplist = hfo_filt.fastrip.segments(ht,{'start__sec','end__sec','overlap'});
          if ~isempty(friplist)
            friplist.start__sec = friplist.start__sec - etime;
            friplist.end__sec   = friplist.end__sec   - etime;
          end
          hlist.frip = [hlist.frip; friplist];

          ht = hfo_rmstim.fastrip.segments.start__sec >= nzts(kk,1) & ...
               hfo_rmstim.fastrip.segments.start__sec <= nzts(kk,2);
          friplist = hfo_rmstim.fastrip.segments(ht,{'start__sec','end__sec','overlap'});
          if ~isempty(friplist)
            friplist.start__sec = friplist.start__sec - etime;
            friplist.end__sec   = friplist.end__sec   - etime;
          end
          hlist_rmstim.frip = [hlist_rmstim.frip; friplist];
          
        end
        hfotable.ripple{jj} = hlist.ripple;
        hfotable.frip{jj}   = hlist.frip;
        hfotable_rmstim.ripple{jj} = hlist_rmstim.ripple;
        hfotable_rmstim.frip{jj}   = hlist_rmstim.frip;
        
%         % Extract HFO histogram
%         szoff = szhist0(jj) - ehist0(eidx);
%         [XX,YY] = meshgrid(cfg.szhistidx, ehist0(nzEpochs)+szoff);
%         XY = XX + YY;
%         XY = XY(XY(:,end) < numel(hfo.ripple.hist), :);  % index protection
%         nzhist.ripple_all(jj,:)  = mean(hfo.ripple.hist(XY),1);
%         nzhist.ripple_nono(jj,:) = mean(hfo.ripple.isolate_hist(XY),1);
%         nzhist.frip_all(jj,:)    = mean(hfo.fastrip.hist(XY),1);
%         nzhist.frip_nono(jj,:)   = mean(hfo.fastrip.isolate_hist(XY),1);    
        
      else  % set values to nan: FIXME
        nzeeg{jj,:}           = nan;
        nzeeg_rmstim{jj,:}    = nan;
        hfotable{jj,:}        = {emptyhfo, emptyhfo};
        hfotable_rmstim{jj,:} = {emptyhfo, emptyhfo};
      end
    end
    warning on
    sztable.nzEEG     = nzeeg;
    sztable.nzHFOlist = hfotable;        
    sztable.nzEEG_rmstim     = nzeeg_rmstim;
    sztable.nzHFOlist_rmstim = hfotable_rmstim;        
%     sztable.nzHFOhist = nzhist;    
    
%     % Count of HFOs during seizure
%     %  1. For the entire durection
%     %  2. For secton Post-stim
%     hfocount = table();
%     hfocountSF = table();
%     warning off
%     for jj = 1:height(sztable)
%       hfocount.ripple_all__hz(jj)    = sum(nzhist.ripple_all (jj,sztable.szHisti(jj,1):sztable.szHisti(jj,2)),2) ./ sztable.Duration__sec(jj);
%       hfocount.ripple_nono__hz(jj)   = sum(nzhist.ripple_nono(jj,sztable.szHisti(jj,1):sztable.szHisti(jj,2)),2) ./ sztable.Duration__sec(jj);
%       hfocount.frip_all__hz(jj)      = sum(nzhist.frip_all   (jj,sztable.szHisti(jj,1):sztable.szHisti(jj,2)),2) ./ sztable.Duration__sec(jj);
%       hfocount.frip_nono__hz(jj)     = sum(nzhist.frip_nono  (jj,sztable.szHisti(jj,1):sztable.szHisti(jj,2)),2) ./ sztable.Duration__sec(jj);
%       hfocountSF.ripple_all__hz(jj)  = sum(nzhist.ripple_all (jj,sztable.StimFreeHisti(jj,1):sztable.StimFreeHisti(jj,2)),2) / sztable.StimFreeDuration__sec(jj);
%       hfocountSF.ripple_nono__hz(jj) = sum(nzhist.ripple_nono(jj,sztable.StimFreeHisti(jj,1):sztable.StimFreeHisti(jj,2)),2) / sztable.StimFreeDuration__sec(jj);
%       hfocountSF.frip_all__hz(jj)    = sum(nzhist.frip_all   (jj,sztable.StimFreeHisti(jj,1):sztable.StimFreeHisti(jj,2)),2) / sztable.StimFreeDuration__sec(jj);
%       hfocountSF.frip_nono__hz(jj)   = sum(nzhist.frip_nono  (jj,sztable.StimFreeHisti(jj,1):sztable.StimFreeHisti(jj,2)),2) / sztable.StimFreeDuration__sec(jj);
%     end
%     warning on
%     sztable.nzHFOcount = hfocount;
%     sztable.nzHFOcountSF = hfocountSF;
         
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

    readme.StimMode       = 'Stimulation mode';
    readme.PulseWidth__ms = 'Pulse width of the stim mode in milliseconds';
    readme.PulseFreq__hz  = 'Pulse frequency of the stim mode';
    readme.StimDuration__sec = 'Stim train duration of the stim mode';
    
    readme.Epoch          = 'Epoch number durign which seizure occured';
    readme.SeizureType    = 'HYP, LVF, Unclear, Unclassified';
    readme.RacineScore    = 'SunLab modified Racine score';
    readme.OnsetPatternStart__sec = 'Start of the seizure in the recording in seconds';
    readme.EndTime__sec   = 'End of the seizure in the recording in seconds';
    readme.Duration__sec  = 'Duration of the seizure in seconds';
    readme.EpochOffset__sec = 'Start of the seizure relative to Epoch onset in seconds';
    readme.PulseOffset    = 'Pulse number after which seizure started';
    readme.StimFreeStart__sec    = 'Start of the stimulus free portion of the seizure in the recording';
    readme.StimFreeDuration__sec = 'Duration of the stimulus free portion of the seizure';

    readme.EEGfs__hz      = 'Sampling frequency of the recording';    
    readme.HistBinsize__sec = 'Bin size of the HFO histograms in seconds';
    readme.szEEGi         = '[start end] indices of the seizure in the clipped EEG';    
    readme.szHisti        = '[start end] indices of the seizure in the clipped HFO histograms';    
    readme.StimFreeEEGi   = '[start end] indices of the stim-free seizure portion in the clipped EEG';    
    readme.StimFreeHisti  = '[start end] indices of the stim-free seizure portion in the clipped HFO histograms';    
    readme.EEG_timestamp  = 'Seizure relative timestamps of the clippsed EEG';
    readme.HFOhist_timestamp = 'Seizure relative timestamps of the clippsed HFO histograms';
    
    readme.EEG.EEG_raw           = 'Clipped raw seizure EEG';
    readme.EEG.EEG_filt          = 'Clipped stim response removed seizure EEG';
    readme.EEG.Power_broadband   = 'Clipped broad-band EEG signal power';
    readme.EEG.Power_thetaband   = 'Clipped 3-8 Hz EEG signal power';
    readme.EEG.Power_betaband    = 'Clipped 10-40 Hz EEG signal power';
    readme.EEG.Power_rippleband  = 'Clipped 80-200 Hz EEG signal power';
    readme.EEG.Power_fripband    = 'Clipped 250-500 Hz EEG signal power';
    readme.EEG.Power_ripple_all  = 'Clipped 80-200 Hz signal power for all ripple segment only';
    readme.EEG.Power_ripple_nono = 'Clipped 80-200 Hz signal power for non-overlapping ripple segment only';
    readme.EEG.Power_frip_all    = 'Clipped 250-500 Hz signal power for all fast ripple segment only';
    readme.EEG.Power_frip_nono   = 'Clipped 250-500 Hz signal power for non-overlapping fast ripple segment only';
    
    readme.HFOhist.ripple_all  = 'Clipped HFO histogram for all ripples';
    readme.HFOhist.ripple_nono = 'Clipped HFO histogram for non-overlapping ripples';
    readme.HFOhist.frip_all    = 'Clipped HFO histogram for all fast ripples';
    readme.HFOhist.frip_nono   = 'Clipped HFO histogram for non-overlapping fast ripples';

    readme.HFOcount.ripple_all__hz  = 'Overall ripple rate during the seizure';
    readme.HFOcount.ripple_nono__hz = 'Overall non-overlapping ripple rate during the seizure';
    readme.HFOcount.frip_all__hz    = 'Overall fast ripple rate during the seizure';
    readme.HFOcount.frip_nono__hz   = 'Overall non-overlapping fast ripple rate during the seizure';
    
    readme.HFOcountSF   = 'HFO rates for the stim-free duration of the seizure only. Contents same as sztable.HFOcount';
    readme.nzEEG        = 'Clipped EEG of time-matched non-seizure Epochs. Contents same as sztable.EEG';
    readme.nzHFOhist    = 'Clipped HFO histograms of time-matched non-seizure Epochs. Contents same as sztable.HFOhist';
    readme.nzHFOcount   = 'HFO rates of time-matched non-seizure Epochs. Contents same as sztable.HFOcount';
    readme.nzHFOcountSF = 'HFO rates for the time-matched stim-free duration in non-seizure Epochs. Contents same as sztable.HFOcount';
  end


end