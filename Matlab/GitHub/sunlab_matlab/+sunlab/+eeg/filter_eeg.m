function [sigout, cfg] = filter_eeg(sigin, cfg)
%% filter_eeg.m
%   [sigout, cfg] = filter_eeg(sigin, cfg)
% Apply general noise filters on the sigin EEG.
%
% Filtering is configured in the cfg struct wth fields:
%   fs__hz        - Sampling rate of the input signal
%   highpass__hz  - Frequency of highpass cutoff (butter())
%   lineF0__hz    - Fundamental frequency of the line noise
%   lineBw0__hz   - Fundamental frequency line notch filter bandwidth (butter())
%                   Actual bandwidth is adjusted for higher harmonics
%   lineHarmonics - Number of harmonics (include F0) to filter out.
%   lineFiltOrder - Filter order for line-noise.
%   hampelwin__ms - Window for applyign the hampel outlier filter
%   compressSDthresh - Dynamic range compression sd theshold
%   compressMinSD__V - Minimum SD value to use for threshold 
%                      (so that we don't reject real spikes)
%   compressRatio    - Dynamic range compression ratio
%
% Recommended starting values:
%   cfg.highpass__hz   = 3;
%   cfg.lineF0__hz     = 60;
%   cfg.lineBw0__hz    = 0.4;
%   cfg.lineHarmonics  = 7;
%   cfg.lineFiltOrder  = 4;
%   cfg.compressSDthresh = 10;
%   cfg.compressMinSD__V = 0.0001;
%   cfg.compressRatio    = 1/10;
%
% Additional cfg struct fields in output:
%   dfilt.hp   - Highpass butter() filter in dfilt format
%   dfilt.line - Cell array of line noise notch filters. Each cell contains
%                a filter for each harmonic in dfilt format.
%   dfilt.all  - Combined hp and line filter in 1. This is the filter
%                actually applied to obtain output.

cfg.VERSION = 'filter_eeg(), v3.0, 2020.10.22';
cfg.README = getREADME();

fs2 = cfg.fs__hz/2;

% highpass filter
[F_hp.b, F_hp.a] = butter(3,cfg.highpass__hz/fs2,'high');
cfg.dfilt.hp = dfilt.df2t(F_hp.b, F_hp.a);

if isfield(cfg,'lineF0__hz')

  cfg.lineBw__hz = log(1:cfg.lineHarmonics);
  % cfg.lineBw__hz(2:2:end) = cfg.lineBw__hz(2:2:end)*0.5;
  cfg.lineBw__hz = (cfg.lineBw__hz+1) * cfg.lineBw0__hz;

  % line filter
  for ii = 1:cfg.lineHarmonics

    fd = fdesign.notch('N,F0,BW',...
      cfg.lineFiltOrder, ii*cfg.lineF0__hz/fs2, cfg.lineBw__hz(ii)/fs2);  
    cfg.dfilt.line{ii} = design(fd,'butter');

  % %   bw = cfg.lineBw0__hz; % max(bw,0.1);
  % %   [F_line.b{ii},  F_line.a{ii}]  = iirnotch(ii*cfg.lineF0__hz/fs2, bw/fs2);
  % %   cfg.dfilt.line{ii}  = dfilt.df2t(F_line.b{ii},  F_line.a{ii});

  end

  % Combine multiple cfg.dfilt together
  cfg.dfilt.all = dfilt.cascade(cfg.dfilt.hp, cfg.dfilt.line{:});
  
else
  cfg.dfilt.all = cfg.dfilt.hp;
end

% Apply hampel filter
if isfield(cfg, 'hampelwin__ms')
  hwin = round(cfg.hampelwin__ms/1000*cfg.fs__hz);
  if hwin > 0
    for ii = 1:size(sigin,1)
      sigin(ii,:) = hampel(sigin(ii,:), hwin, 5);
    end
  end
end

% Apply dynamic range compression
if isfield(cfg,'compressSDthresh') && cfg.compressSDthresh > 0
  cfg.sigmean = mean(sigin, 2);
  cfg.sigsd   = std(sigin, [], 2);
  cfg.sigsd   = max(cfg.sigsd, cfg.compressMinSD__V);
  zsig    = (sigin - cfg.sigmean) ./ cfg.sigsd;
  sigsign = sign(zsig);
  sigout  = abs(zsig);
  zmask   = sigout > cfg.compressSDthresh;
  sigout(zmask) = ...
    cfg.compressRatio * (sigout(zmask) - cfg.compressSDthresh) + cfg.compressSDthresh;
  sigout = cfg.sigmean + (sigout .* sigsign) .* cfg.sigsd;
  clear sigsign zsig zmask;
else  
  sigout = sigin;
end

% Pre-filtered raw signal: simulate filtfilt
% sigout = sigout';
for cc = 1:size(sigout,1)
  sigout(cc,:) = filter(cfg.dfilt.all, fliplr(sigout(cc,:)));
  sigout(cc,:) = filter(cfg.dfilt.all, fliplr(sigout(cc,:)));
end
sigout = single(sigout);
% sigout = single(sigout');

% clear filter states to save memory
cfg.dfilt.hp.States = [];
if isfield(cfg,'lineF0__hz')
  for ii = 1:cfg.lineHarmonics
    cfg.dfilt.line{ii}.States = [];
  end
end

  %% Self-describing cfg structure
  function readme = getREADME()
    readme = struct();
    readme.fs__hz        = 'Sampling rate of the input signal';    
    readme.highpass__hz  = 'Frequency of highpass cutoff (butter())';
    readme.lineF0__hz    = 'Fundamental frequency of the line noise';
    readme.lineBw0__hz   = 'Fundamental frequency line notch filter bandwidth (butter())';
    readme.lineBw__hz    = 'Adjusted Line notch filter bandwidth (butter())';
    readme.lineHarmonics = 'Number of harmonics (include F0) to filter out';
    readme.lineFiltOrder = 'Filter order for line noise';
    readme.dfilt.hp   = 'Highpass butter() filter in dfilt format';
    readme.dfilt.line = 'Cell array of line noise notch filters. Each cell contains a filter for each harmonic in dfilt format.';
    readme.dfilt.all  = 'Combined hp and line dfilt. This is the filter actually applied to obtain output';    
  end



% plot    
% cfg.dfilt.H3.freqz()
% cfg.dfilt.H60.freqz()
% cfg.dfilt.Hcas.freqz()
% 
% fraw1 = filter(cfg.dfilt.Hcas,data.streams.Raw1.data);
% faraw = filter(cfg.dfilt.Hcas,data.streams.aRaw1.data);
% 
% Fraw1 = fft(data.streams.Raw1.data);
% Faraw = fft(data.streams.aRaw1.data);
% Ffraw1 = fft(fraw1);
% Ffaraw = fft(faraw);
% 
% figure;
% ax = [];
% ax(1) = subplot(4,1,1);
% plot(linspace(0,fs,numel(Fraw1)), abs(Fraw1));
% ax(2) = subplot(4,1,2);
% plot(linspace(0,fs,numel(Ffraw1)), abs(Ffraw1));
% ax(3) = subplot(4,1,3);
% plot(linspace(0,fs,numel(Faraw)), abs(Faraw));
% ax(4) = subplot(4,1,4);
% plot(linspace(0,fs,numel(Ffaraw)), abs(Ffaraw));
% 
% linkaxes(ax,'x');
% xlim([59 61]);
% pause
% xlim([119 121]);
% pause
% xlim([179 181]);


% % comb
% fo = 10;
% q = 10;
% bw = (fo/(fs/2))/q;
% [b,a] = iircomb(ceil(fs/fo),bw,'notch'); % Note type flag 'notch'
% fvtool(b,a);

end