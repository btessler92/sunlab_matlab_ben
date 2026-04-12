function pg = pulsogram_findpeaks(eeg, trigger_ch, bp, sniplen, snipoffset, varargin)
%% pulsogram_findpeaks
%
%   pg = pulsogram_findpeaks(eeg, trigger_ch, bp, sniplen, varargin)
%
% Create pulsogram by finding peaks in the eeg response based on
% 'trigger_ch' after bandpass between 'bp' frequencies.
%
% Additional findpeak paramster can be specified in varargin. Default:
%   'MinPeakHeight'   - std of trigger_ch eeg
%   'MinPeakDistance' - 20 ms

  MINPEAKDISTANCE = 0.025;

  if trigger_ch <= 0 || trigger_ch > size(eeg.data,1)
    error('Trigger channel out of range');
  end  
  if ~exist('bp','var') || isempty(bp)
    bp = [12 45];
  end

  % Bandpass signal
  data_bp = bandpass(eeg.data(trigger_ch,:)', bp, eeg.fs)';
  
  % Identify peak locations
  [pks, pklocs] = findpeaks(data_bp, ...
    'MinPeakHeight',   std(data_bp), ...
    'MinPeakDistance', round(eeg.fs*MINPEAKDISTANCE), ...
    varargin{:});

  % Convert peak locations to time
  tt = (0:size(eeg.data,2)-1)' / eeg.fs;
  pulseon = tt(pklocs);
  
  if exist('snipoffset','var')
    pulseon = tt(pklocs) - snipoffset/1000;
    pulseon(pulseon < 0) = [];
  end
  
  % Get Pulsogram
  if exist('sniplen','var')
    pg = sunlab.pulso.pulsogram(eeg, pulseon, sniplen, 1.5*MINPEAKDISTANCE);
  else
    pg = sunlab.pulso.pulsogram(eeg, pulseon, [], 1.5*MINPEAKDISTANCE);
  end
%   if exist('snipoffset','var')
%     pg.pulseT__ms = pg.pulseT__ms - snipoffset;
%   end
  
  % Add configuration
  pg.trigger_ch = trigger_ch;
  pg.bp__hz     = bp;
  pg.pks        = pks;
  pg.pklocs     = pklocs;
  pg.pulseon    = pulseon;

end