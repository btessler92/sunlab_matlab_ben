function stimresp = analyze_stimresp2(data, cfg)
%% analyze_stimresp.m
%   mch = analyze_stimresp(eeg_stream, train_epoc, pulse_epoc, cfg.snipsamples__ms)
% Anaylzes EEG recording to identify the recording channel at ipsilateral CA1.
% This was not identified properly in the notes for multi-channel recordings.
% It does this by aligning EEG responses to the stimulus, then take the average
% across all stim periods. The ipsilateral CA1 channel is expected to show the
% largest % stimulus driven response (compared to a matched pre-stim reference).
%
% Inputs:
%   eeg_stream - TDT stream struct for EEG channel. Contains subtracts:
%     data     - [ch x time] of actual eeg data
%     fs       - Sampling rate in Hz
%   train_epoc - TDT epoch struct marking stimulus trains. Contains substructs:
%     onset    - Onset times of the train in seconds
%     offset   - Offset times of the train in seconds
%   pulse_epoc - TDT epoch struct marking each stimulus pulse. Contains substructs:
%     onset    - Onset times of each pulse in seconds
%     offset   - Offset times of the pulse in seconds
%   cfg.snipsamples__ms - EEG window to examine from the onset of each stim pulse
%                   in milliseconds

train_epoc = data.epocs.(cfg.tdt.stim_train);
pulse_epoc = data.epocs.(cfg.tdt.stim_pulse);
dat_stream{1} = data.streams.(cfg.tdt.filteredeeg_stream);
dat_labels{1} = 'EEG';

sfields    = fieldnames(data.streams);
cfg.photom = sfields(startsWith(sfields,{'GCa','RCa','Isb'}));
if numel(cfg.photom)
  for ii = 1:numel(cfg.photom)
    dat_stream{ii+1} = data.streams.(cfg.photom{ii});
    dat_labels{ii+1} = cfg.photom{ii}(1:3);
  end
end



%% Analyze EEG
stimresp = struct();
stimresp.README = getREADME();
stimresp.cfg    = cfg;
stimresp.pulse = pulse_epoc;
stimresp.train = train_epoc;

for dd = 1:numel(dat_stream)
  stimresp.(dat_labels{dd}) = analyze_stream(dat_stream{dd});
end

% Ispi CA1 channel best guess:
%   One with the high ratio of stim pulse driven response / reference
[~,stimresp.ipsi_CA1_channel] = max(stimresp.EEG.sigPulse.varofmean./stimresp.EEG.sigPRef.varofmean);


  function mch = analyze_stream(sdat)

    fs = sdat.fs;
%     pulse_samples      = round(cfg.snipsamples__ms/1000 * fs);
    pre_pulse  = round(cfg.pulsetime__ms(1)/1000 * fs);
    post_pulse = round(cfg.pulsetime__ms(2)/1000 * fs);
%     pulse_samples = pre_pulse + post_pulse;
    
    mch = struct();
    mch.fs__hz = sdat.fs;

    % Review stim pulse and power
    pulseStart = round(pulse_epoc.onset  * fs) + 1;
    pulseEnd   = round(pulse_epoc.offset * fs) + 1;
    pulseidx   = pre_pulse:(post_pulse-1);
    refidx     = -(-pre_pulse+post_pulse):-1;
    
    % Remove stims that went beyond the data stream
    nsamp      = size(sdat.data,2);
    pmask      = (pulseStart+pulseidx(end)) <= nsamp;
    pulseEnd   = pulseEnd(pmask);
    pulseStart = pulseStart(pmask);
    npulses    = numel(pulseStart);

    stim       = zeros(1,size(sdat.data,2));
    sigPulse   = cell(1,1,npulses);
    sigPRef    = cell(1,1,npulses);
    sigPStim   = cell(1,1,npulses);
    for ee = 1:npulses
      stim(pulseStart(ee):pulseEnd(ee)) = 1;
      sigPulse{ee} = sdat.data(:,pulseStart(ee)+pulseidx);
      sigPRef{ee}  = sdat.data(:,pulseStart(ee)+refidx);
      sigPStim{ee} = stim(pulseStart(ee)+pulseidx);
    end

    sigPulse = cat(3, sigPulse{:});
    sigPRef  = cat(3, sigPRef{:});
    sigPStim = cat(3, sigPStim{:});

    mch.pulseTT       = pulseidx / fs;
    mch.pulseON       = pulseidx >= 0;
    mch.sigPulse.dat  = sigPulse;
    mch.sigPRef.dat   = sigPRef;
    mch.sigPulse.mean = mean(sigPulse,3);
    mch.sigPRef.mean  = mean(sigPRef,3);
    mch.sigPStim.mean = mean(sigPStim,3);
    mch.sigPulse.sd   = std(sigPulse,[],3);
    mch.sigPRef.sd    = std(sigPRef, [],3);
    mch.sigPStim.sd   = std(sigPStim,[],3);
    mch.sigPulse.varofmean = var(mch.sigPulse.mean(:,mch.pulseON),[],2);
    mch.sigPRef.varofmean  = var(mch.sigPRef.mean(:,mch.pulseON),[],2);
    mch.sigPStim.varofmean = var(mch.sigPStim.mean(:,mch.pulseON),[],2);

    % Review stim train and power
    pre_train  = round(cfg.traintime__ms(1)/1000 * fs);
    post_train = round(cfg.traintime__ms(2)/1000 * fs);
    trainStart = round(train_epoc.onset  * fs) + 1;
    trainEnd   = round(train_epoc.offset * fs) + 1;
    trainDur   = trainEnd(1) - trainStart(1) + 1;
    post_train = round(1.5*trainDur);
    
    % Remove stims that went beyond the data stream
    tmask = (trainDur + post_train) <= nsamp;
    pre_train  = pre_train(tmask);
    post_train = post_train(tmask);    
    
    trainidx   = pre_train:(trainDur+post_train);
    refidx     = -(-pre_train+trainDur+post_train+1):-1;
    
%     trainidx   = trainEnd(1) - trainStart(1) + 1;
%     refidx     = -trainidx:-1;
%     trainidx   = 0:(trainidx-1);

    sigTrain   = cell(1,1,numel(train_epoc.onset));
    sigTRef    = cell(1,1,numel(train_epoc.onset));
    sigTStim   = cell(1,1,numel(train_epoc.onset));
    for ee = 1:numel(train_epoc.onset)
      trainmask = trainStart(ee)+trainidx > size(sdat.data,2);
      trainidx_ = trainidx;
      trainidx_(trainmask) = 1;
      sigTrain{ee} = sdat.data(:,trainStart(ee)+trainidx_);
      sigTRef{ee}  = sdat.data(:,trainStart(ee)+refidx);
      sigTStim{ee} = stim(trainStart(ee)+trainidx_);
      sigTrain{ee}(trainmask) = nan;
      sigTStim{ee}(trainmask) = nan;
    end

    sigTrain = cat(3, sigTrain{:});
    sigTRef  = cat(3, sigTRef{:});
    sigTStim = cat(3, sigTStim{:});

    mch.trainTT       = trainidx / fs;
    mch.trainON       = (trainidx >= 0) & (trainidx <= trainDur);
    mch.sigTrain.mean = mean(sigTrain,3,'omitnan');
    mch.sigTRef.mean  = mean(sigTRef,3);
    mch.sigTStim.mean = mean(sigTStim,3,'omitnan');
    mch.sigTrain.sd   = std(sigTrain,[],3);
    mch.sigTRef.sd    = std(sigTRef, [],3);
    mch.sigTStim.sd   = std(sigTStim,[],3);
    mch.sigTrain.varofmean = var(mch.sigTrain.mean(:,mch.trainON),[],2);
    mch.sigTRef.varofmean  = var(mch.sigTRef.mean(:,mch.trainON),[],2);
    mch.sigTStim.varofmean = var(mch.sigTStim.mean(:,mch.trainON),[],2);
  end





  %% Self-descriptions
  function readme = getREADME()
    readme = struct();
    readme.fs__hz              = 'EEG sampling rate in Hz';
    readme.snipsamples__ms     = 'Post-stim pulse examination window (ms)';
    readme.sigTrain.mean       = 'Mean stimulus train driven response [ch x time]';
    readme.sigTrain.varofmean  = 'Variance of the mean stimulus train driven response across time for each channel';
    readme.sigTRef.mean        = 'Mean of the matched Pre-stim train response [ch x time]';
    readme.sigTRef.varofmean   = 'Variance of the matched pre-stim train response across time for each channel (should be near 0)';
    readme.sigTStim.mean       = 'Mean of stimulus pulse trains';
    readme.sigTStim.varofmean  = 'Variance of stimulus pulse trains (should be 0)';
    readme.sigPulse.mean       = 'Mean stimulus pulse driven response [ch x time]';
    readme.sigPulse.varofmean  = 'Variance of the mean stimulus pulse driven response across time for each channel';
    readme.sigPRef.mean        = 'Mean of the matched Pre-stim pulse response [ch x time]';
    readme.sigPRef.varofmean   = 'Variance of the matched pre-stim pulse response across time for each channel (should be near 0)';
    readme.sigPStim.mean       = 'Mean of stimulus pulse';
    readme.sigPStim.varofmean  = 'Variance of stimulus pulses (should be 0)';
    readme.ipsi_CA1_channel    = 'EEG channel identified to be ipsilateral CA1 (highest stim-driven response)';
  end

end

