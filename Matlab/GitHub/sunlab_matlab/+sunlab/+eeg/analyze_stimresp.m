function mch = analyze_stimresp(eeg_stream, train_epoc, pulse_epoc, pulse_win__ms)
%% analyze_stimresp.m
%   mch = analyze_stimresp(eeg_stream, train_epoc, pulse_epoc, pulse_win__ms)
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
%   pulse_win__ms - EEG window to examine from the onset of each stim pulse
%                   in milliseconds

fs = eeg_stream.fs;
pulse_samples = round(pulse_win__ms/1000 * fs);

mch = struct();
mch.README        = getREADME();
mch.fs__hz        = eeg_stream.fs;
mch.pulse_win__ms = pulse_win__ms;

% Review stim pulse and power
pulseStart = round(pulse_epoc.onset  * fs) + 1;
pulseEnd   = round(pulse_epoc.offset * fs) + 1;
pulseidx   = 0:(pulse_samples-1);
refidx     = -pulse_samples:-1;

stim       = zeros(1,size(eeg_stream.data,2));
eegPulse   = cell(1,1,numel(pulse_epoc.onset));
eegPRef    = cell(1,1,numel(pulse_epoc.onset));
eegPStim   = cell(1,1,numel(pulse_epoc.onset));
for ee = 1:numel(pulse_epoc.onset)
  stim(pulseStart(ee):pulseEnd(ee)) = 1;
  eegPulse{ee} = eeg_stream.data(:,pulseStart(ee)+pulseidx);
  eegPRef{ee}  = eeg_stream.data(:,pulseStart(ee)+refidx);
  eegPStim{ee} = stim(pulseStart(ee)+pulseidx);
end

eegPulse = cat(3, eegPulse{:});
eegPRef  = cat(3, eegPRef{:});
eegPStim = cat(3, eegPStim{:});

mch.eegPulse.mean = mean(eegPulse,3);
mch.eegPRef.mean  = mean(eegPRef,3);
mch.eegPStim.mean = mean(eegPStim,3);
mch.eegPulse.sd   = std(eegPulse,[],3);
mch.eegPRef.sd    = std(eegPRef, [],3);
mch.eegPStim.sd   = std(eegPStim,[],3);
mch.eegPulse.varofmean = var(mch.eegPulse.mean,[],2);
mch.eegPRef.varofmean  = var(mch.eegPRef.mean,[],2);
mch.eegPStim.varofmean = var(mch.eegPStim.mean,[],2);

% Review stim train and power
trainStart = round(train_epoc.onset  * fs) + 1;
trainEnd   = round(train_epoc.offset * fs) + 1;
trainidx   = trainEnd(1) - trainStart(1) + 1;
refidx     = -trainidx:-1;
trainidx   = 0:(trainidx-1);

eegTrain   = cell(1,1,numel(train_epoc.onset));
eegTRef    = cell(1,1,numel(train_epoc.onset));
eegTStim   = cell(1,1,numel(train_epoc.onset));
for ee = 1:numel(train_epoc.onset)
  eegTrain{ee} = eeg_stream.data(:,trainStart(ee)+trainidx);
  eegTRef{ee}  = eeg_stream.data(:,trainStart(ee)+refidx);
  eegTStim{ee} = stim(trainStart(ee)+trainidx);
end

eegTrain = cat(3, eegTrain{:});
eegTRef  = cat(3, eegTRef{:});
eegTStim = cat(3, eegTStim{:});

mch.eegTrain.mean = mean(eegTrain,3);
mch.eegTRef.mean  = mean(eegTRef,3);
mch.eegTStim.mean = mean(eegTStim,3);
mch.eegTrain.sd   = std(eegTrain,[],3);
mch.eegTRef.sd    = std(eegTRef, [],3);
mch.eegTStim.sd   = std(eegTStim,[],3);
mch.eegTrain.varofmean = var(mch.eegTrain.mean,[],2);
mch.eegTRef.varofmean  = var(mch.eegTRef.mean,[],2);
mch.eegTStim.varofmean = var(mch.eegTStim.mean,[],2);


% Ispi CA1 channel best guess:
%   One with the high ratio of stim pulse driven response / reference
[~,mch.ipsi_CA1_channel] = max(mch.eegPulse.varofmean./mch.eegPRef.varofmean);




  %% Self-descriptions
  function readme = getREADME()
    readme = struct();
    readme.fs__hz              = 'EEG sampling rate in Hz';
    readme.pulse_win__ms       = 'Post-stim pulse examination window (ms)';
    readme.eegTrain.mean       = 'Mean stimulus train driven response [ch x time]';
    readme.eegTrain.varofmean  = 'Variance of the mean stimulus train driven response across time for each channel';
    readme.eegTRef.mean        = 'Mean of the matched Pre-stim train response [ch x time]';
    readme.eegTRef.varofmean   = 'Variance of the matched pre-stim train response across time for each channel (should be near 0)';
    readme.eegTStim.mean       = 'Mean of stimulus pulse trains';
    readme.eegTStim.varofmean  = 'Variance of stimulus pulse trains (should be 0)';
    readme.eegPulse.mean       = 'Mean stimulus pulse driven response [ch x time]';
    readme.eegPulse.varofmean  = 'Variance of the mean stimulus pulse driven response across time for each channel';
    readme.eegPRef.mean        = 'Mean of the matched Pre-stim pulse response [ch x time]';
    readme.eegPRef.varofmean   = 'Variance of the matched pre-stim pulse response across time for each channel (should be near 0)';
    readme.eegPStim.mean       = 'Mean of stimulus pulse';
    readme.eegPStim.varofmean  = 'Variance of stimulus pulses (should be 0)';
    readme.ipsi_CA1_channel    = 'EEG channel identified to be ipsilateral CA1 (highest stim-driven response)';
  end

end

