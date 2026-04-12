function [pg, eeg] = pulsogram_findpeaks2(eeg, cfg_)
%% pulsogram_findpeaks
%
%   pg = pulsogram_findpeaks2(eeg, cfg_)
%
% Configuration struct fields:
%   trigger_ch    - 0 for trigger each channel individually,
%                   else specify a common channel
%   bandpass__hz  - bandpass filter
%   snipwin__ms   -
%   pulso_sep__ms - 
%   sign_of_peak  -
%   threshold     -     

  % Default settings
  cfg = struct( ...
    'trigger_ch',             0, ...
    'bandpass__hz',     [10 80], ...
    'snipwin__ms',     [-40 70], ...
    'sign_of_peak',  "positive", ...
    'threshold',              5, ...
    'peak_sep__ms',          15 ...
    );

  % Override with user settings
  FF = fieldnames(cfg_);
  for ff = FF(:)'
    cfg.(ff{1}) = cfg_.(ff{1});
  end

  % Sanity checks
  if cfg.trigger_ch < 0 || cfg.trigger_ch > size(eeg.data,1)
    error('Trigger channel out of range');
  end  

  signOfPeaks = 1;
  switch cfg.sign_of_peak
    case "positive"
      signOfPeaks = 1;
    case "negative"
      signOfPeaks = -1;
    otherwise
      signOfPeaks = 0;
  end
  
  %% Process data

  eegtt   = (0:(size(eeg.data,2)-1)) / eeg.fs;
  snipwin_offset = cfg.snipwin__ms * eeg.fs / 1000;
  snipwin_offset = sign(snipwin_offset) .* ceil(abs(snipwin_offset));
  cfg.snipwin__ms = snipwin_offset / eeg.fs * 1000;
  sniplen = diff(cfg.snipwin__ms);

  % % eeg.data = smoothdata(eeg.data,2,'movmean',6);
  % num_channels = size(eeg.data, 1);
  % filtered_eeg_data = arrayfun(@(channel) bandpass(eeg.data(channel, :), ...
  %                     cfg.bandpass__hz, eeg.fs), 1:num_channels, 'UniformOutput', false);
  % eeg.data = cell2mat(filtered_eeg_data');
  orgeeg   = eeg.data;
  if ~isempty(cfg.bandpass__hz)
    eeg.data = bandpass(eeg.data', cfg.bandpass__hz, eeg.fs)';  
  end
  minsep   = round(cfg.peak_sep__ms*eeg.fs / 1000);

  % Puslogram for each channel separately
  if cfg.trigger_ch == 0
    pg_ = cell(size(eeg.data,1),1);
    eeg_data = eeg.data;
    parfor cc = 1:size(eeg.data,1)
      
      [pks, pklocs, tlocs, data_mad] = detectPeaks(eeg_data(cc,:),eegtt,signOfPeaks,minsep,cfg);
      
      snipstart = tlocs + cfg.snipwin__ms(1)/1000;
      mask = snipstart >= 0;

      eeg_ch = eeg;
      eeg_ch.data = eeg.data(cc,:);
      pg_{cc} = sunlab.pulso.pulsogram(eeg_ch, snipstart(mask), sniplen, 0);
      pg_{cc}.pulseOn__sec = pg_{cc}.pulseOn__sec - cfg.snipwin__ms(1)/1000;
      pg_{cc}.pulseT__ms   = pg_{cc}.pulseT__ms   + cfg.snipwin__ms(1);      
      pg_{cc}.pktime__sec  = tlocs(mask);
      pg_{cc}.pkindex      = pklocs(mask);
      pg_{cc}.mad          = data_mad;
      pg_{cc}.pkmad        = eeg_data(cc,pklocs(mask));
      pg_{cc}.cfg          = cfg;
    end

    % Tidy up
    pg = struct();
    pg.psnip         = cellfun(@(x) x.psnip, pg_, 'UniformOutput', false);
    pg.pulseT__ms    = pg_{1}.pulseT__ms;
    pg.pulseOn__sec  = cellfun(@(x) x.pulseOn__sec, pg_, 'UniformOutput', false);
    pg.stim          = [];
    pg.pulseOn__real = cellfun(@(x) x.pulseOn__real, pg_, 'UniformOutput', false);
    pg.pktime__sec   = cellfun(@(x) x.pktime__sec,   pg_, 'UniformOutput', false);
    pg.pkindex       = cellfun(@(x) x.pkindex,       pg_, 'UniformOutput', false);
    pg.mad           = cellfun(@(x) x.mad, pg_);
    pg.threshold     = pg.mad * cfg.threshold;
    pg.pkmad         = cellfun(@(x) x.pkmad, pg_, 'UniformOutput', false);
    pg.cfg           = cfg;

  % Pulsogram based on a reference channel
  else

    [pks, pklocs, tlocs, data_mad] = detectPeaks(eeg.data(cfg.trigger_ch,:),eegtt,signOfPeaks,minsep,cfg);
    snipstart = tlocs + cfg.snipwin__ms(1);
    mask = snipstart >= 0;
    pg = sunlab.pulso.pulsogram(eeg, snipstart(mask), sniplen, 0);
    pg.pulseT__ms    = pg.pulseT__ms   + cfg.snipwin__ms(1);      
    pg.pulseOn__sec  = pg.pulseOn__sec - cfg.snipwin__ms(1);
    pg.stim          = [];
    pg.pktime__sec   = tlocs(mask);
    pg.pkindex       = pklocs(mask);
    pg.mad           = data_mad;
    pg.threshold     = pg.mad * cfg.threshold;
    pg.pkmad         = eeg.data(:,pklocs(mask));
    pg.cfg           = cfg;
    
  end


end


function [pks, pklocs, tlocs, data_mad] = detectPeaks(eegdat,eegtt,signOfPeaks,minsep,cfg)

  % Bandpass signal
  % data_bp = bandpass(eegdat, cfg.bandpass__hz, eeg.fs)';
  data_bp = eegdat;
  
  % Calculate median absolute deviation
  data_mad = median(abs(data_bp));

  % Find peaks
  if signOfPeaks ~= 0
    data_signed = signOfPeaks*data_bp;
  else
    data_signed = abs(data_bp);
  end
  [pks, pklocs] = findpeaks(data_signed, 'MinPeakHeight', cfg.threshold*data_mad);
  % % [pks, pklocs] = findpeaks(data_signed, 'MinPeakHeight', cfg.threshold*data_mad, ...
  % %   'MinPeakDistance', minsep);

  % Implement separation distance
  % This keeps the first peak in series
  % FIXME: but if the series is continuous, then it removes all subsequent
  dlocs    = diff(pklocs);
  postdist = find(dlocs < minsep) + 1;
  pklocs(postdist) = [];
  pks(postdist)    = [];
  tlocs = eegtt(pklocs);

end