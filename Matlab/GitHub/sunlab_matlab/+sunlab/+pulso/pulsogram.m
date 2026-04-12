function pg = pulsogram(eeg, pulseon, sniplen, pperiod)
%% Calculate Pulsogram for eeg
%   pg = pulsogram(eeg, pulseon, sniplen)
% eeg - tdt stream data (with fs and data)
% pulseon - Pulse onset timestamps (sec)
% pperiod - Interpulse period (sec) (default: median of pulseon interpulse)
% sniplen - length in milliseconds relative to each pulse to snip

VERSION = 'v1.4, 2026.2.11';

if ~exist('sniplen','var') ||isempty(sniplen)
  sniplen = 60;
end

%% Fill gap between pulses
ptimes  = pulseon;
ispulse = ones(size(ptimes));
dp      = diff(ptimes);

if ~exist('pperiod','var')
  pperiod = median(dp);
end

if pperiod > 0
  brks = find(dp > 1.5 * pperiod);
  brks = fliplr(brks(:)');
  
  % Fill in the gaps
  for bb = brks
    px = ptimes(bb):pperiod:(ptimes(bb+1)-pperiod/2);
    ptimes  = [ptimes(1:bb-1); px(:); ptimes((bb+1):end)];
    ispulse = [ispulse(1:bb);  zeros(numel(px)-1,1); ispulse((bb+1):end)];
  end
  
  % Filter out extra inserts
  maxPtimes = round((pulseon(end)-pulseon(1)) / pperiod);
  nPtimes   = numel(ptimes);
  [~, sidx] = sortrows([ispulse(1:end-1), diff(ptimes)]);
  if nPtimes > maxPtimes
    ptimes(sidx(1:(nPtimes-maxPtimes))) = [];
  end
  
  % Fill in the front and the end
  eegend = size(eeg.data,2) / eeg.fs;
  p50    = ceil(sniplen/1000 * eeg.fs);
  pend   = ptimes(end):pperiod:(eegend-(p50+1)/eeg.fs);
  pstart = ptimes(1):-pperiod:0;
  ptimes = [flipud(pstart(:)); ptimes(2:end-1); pend(:)];
end

eegend = size(eeg.data,2) / eeg.fs;
p50    = ceil(2*sniplen/1000);
ptimes = ptimes(ptimes < (eegend-p50));


%% Extract pulses
px_start = round(ptimes * eeg.fs) + 1;
p50      = double(ceil(single(sniplen)/1000 * eeg.fs));  % single(sniplen) to fix rounding error
pidx     = 0:p50;
[X,Y] = meshgrid(px_start, pidx);
XY = X + Y;

pg = struct();
pg.psnip = eeg.data(:,XY(:));
nCh      = size(eeg.data,1);
if nCh == 1
  pg.psnip = reshape(pg.psnip, size(XY));
else
  pg.psnip = reshape(pg.psnip, [nCh, size(XY)]);
end
pg.pulseT__ms   = pidx / eeg.fs * 1000;
pg.pulseOn__sec = ptimes;
pg.stim         = ismember(ptimes,pulseon);

pg.pulseOn__real = ismember(pg.pulseOn__sec, pulseon);


% % %% Plot
% % figure;
% % T = tiledlayout(nCh,1,'TileSpacing','tight');
% % pts = pidx / streams.EEG1.fs * 1000;
% % rms = sqrt(mean(psnip(:).^2));
% % for cc = 1:nCh
% %   nexttile
% %   imagesc(ptimes,pts,1e6*squeeze(psnip(cc,:,:)), 1e6*[-7 7]*rms);
% %   axis xy;
% % end
% % colormap(hot);
% % linkaxes(T.Children)
% %   
% % %% PCA
% % [COEFF, SCORE] = pca(reshape(psnip,6,[]));
% % nPC = size(COEFF,2);
% % figure;
% % T = tiledlayout(nPC,1,'TileSpacing','tight');
% % rms = sqrt(mean(COEFF(:).^2));
% % sz = size(psnip);
% % for cc = 1:nPC
% %   nexttile
% %   imagesc(ptimes,pts,1e6*reshape(COEFF(:,cc),sz(2:3)), 1e6*[-7 7]*rms);
% %   axis xy;
% % end
% % colormap(hot);
% % linkaxes(T.Children)

end