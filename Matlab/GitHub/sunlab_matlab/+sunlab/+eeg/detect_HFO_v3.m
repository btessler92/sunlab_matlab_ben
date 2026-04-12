function hfo = detect_HFO_v3(sigin, cfg)
%% DETECT_HFO
%   hfo = detect_HFO(sigin, cfg)
% Detect High Frequency Oscillations (HFO) on sigin using settings in cfg.
% The detection alogrithm is based on Lévesque et al (2012). The
% implementation here first uses findpeaks() to identify candidate HFO
% peaks, then further join them together for form valid HFO segments.
%
% Fields of struct 'cfg':
%   fs__hz       - Sampling rate (Hz)
%   reftime__sec - [start end] time segment to use as sd normalization reference (sec)
%   sdthresh     - Peaks detection threshold in SD
%   minDist__ms  - Minimum distance between cycles (ms)
%   maxDist__ms  - Maximum distance between cycles (ms)
%   minCycles    - Number of consecutive cycles to be considered a valid segment
%
% The output hfo struct has the following fields
%   cfg    - Configurations struct
%   sd     - Standard deviation of the signal during the reftime__sec range
%   peaks  - Index to all detected peaks based on sdthresh and minDist__ms
%   starti - Start indices of valid HFO segments in sigz
%   endi   - End indices of valid HFO segments in sigz (matching starti)
%
% Maxime Lévesque, Pariya Salami, Jean Gotman and Massimo Avoli
% Journal of Neuroscience 19 September 2012
% https://doi.org/10.1523/JNEUROSCI.5086-11.2012
%
% To be considered as an HFO candidate, oscillatory events in each frequency
% band had to show at least four consecutive cycles having amplitude of 3 SD
% above the mean of the reference period. The time lag between two consecutive
% cycles had to be between 5 and 12.5 ms for ripples and between 2 and 4 ms
% for fast ripples. Furthermore, special care was taken to avoid the detection
% of false HFOs, since ripples were kept for analysis only if they were visible
% in the 80–200 Hz range, whereas fast ripples were kept only if they were 
% visible in the 250–500 Hz range. Overlapping events, which may be caused by
% the filtering of sharp spikes (Bénar et al., 2010), were thus excluded from
% the analysis.

SEGLEN = 100000;

hfo = struct();
hfo.README = get_HFO_README();

hfo.cfg = cfg;
hfo.cfg.VERSION = 'detect_HFO(), v3.10, 2021.3.28';
hfo.cfg.README = get_CFG_README();


%% Normalize and detect peaks
% Ripple: Min separation = 5 ms
% Fast Ripple: min separation = 2 ms
tt   = (0:numel(sigin)-1)/cfg.fs__hz;
tref = tt > cfg.reftime__sec(1) & tt < cfg.reftime__sec(2);
abssig = abs(sigin);

if ~isfield(cfg,'sd')
  q95    = quantile(abssig,0.95);
  smask  = abssig < q95;
  hfo.sd = std(sigin(tref & smask));
  % hfo.sigz = sigin/hfo.sd;
else
  hfo.sd = cfg.sd;
end

% interpolate when sampling rate is not enough
mindist = floor(cfg.minDist__ms/2 * cfg.fs__hz/1000 - 1);
if mindist < 2
  abssig = interp1(1:numel(sigin),sigin,1:0.5:numel(sigin));
  abssig = abs(abssig);
  mindist = floor(cfg.minDist__ms * cfg.fs__hz/1000 - 1);
end

% Break data up into segments to increase findpeaks
nsamp  = numel(abssig);
segs   = (0:(nsamp/SEGLEN)) * SEGLEN;
segs2  = min(segs + SEGLEN + 10*mindist, nsamp);
sigseg = arrayfun(@(x,y) abssig(x:y), segs+1, segs2, 'UniformOutput', false);
pks = cell(numel(sigseg),1);
for ss = 1:numel(sigseg)
 [~,pks{ss}] = findpeaks(sigseg{ss}, ...
  'MinPeakHeight', cfg.sdthresh*hfo.sd, 'MinPeakDistance', mindist);
 pks{ss} = pks{ss}(pks{ss} <= SEGLEN) + segs(ss);
end
hfo.peaks = cat(2, pks{:});
clear sigseg;

if numel(abssig) ~= numel(sigin)
  % fix up indices from interpolated signal
  hfo.peaks = round((hfo.peaks - 1) / 2) + 1;
  hfo.peaks = unique(hfo.peaks);
end
pv = sigin(hfo.peaks);


%% Find peaks separated by more than max separation.
% These are candidates for HFO segments. 
% Ripple: max separation = 12.5 ms
% Fast Ripple: max separation = 4 ms
% + any consecutives peaks of the same sign

dpks    = [-ceil(cfg.maxDist__ms * cfg.fs__hz/1000), hfo.peaks];
dpks    = diff(dpks);
pvp     = [1 pv(1:end-1) .* pv(2:end)];

fullcyc = ceil(cfg.maxDist__ms   * cfg.fs__hz/1000 + 1);
halfcyc = ceil(cfg.maxDist__ms/2 * cfg.fs__hz/1000 + 1);

breaks1 = pvp > 0 & (dpks >= fullcyc);
breaks2 = pvp < 0 & (dpks >= halfcyc);
segidx1 = find(breaks1 | breaks2);

% segidx1 = find(dpks >= ceil(cfg.maxDist__ms/2 * cfg.fs__hz/1000 + 1) | pvp >= 0);

% segidx1: contains indices to consecutive occuring peaks between min/max
% specified distance, i.e. segments

%% Find segments with more than specified cycles 
dseg = diff(segidx1);
segidx2 = find(dseg >= cfg.minCycles);  % allow halves here
segidxS = segidx1(segidx2);
segidxE = segidx1(segidx2+1) - 1;
hfo.segments  = table();
hfo.segments.starti = hfo.peaks(segidxS)';
hfo.segments.endi   = hfo.peaks(segidxE)';
hfo.segments.cycles = cumsum(dseg(segidx2))';

% Join segments
%   if neighbouring segments are within 1 cycles of each other
onecyc  = ceil(cfg.maxDist__ms * cfg.fs__hz/1000 + 1);
joinseg = find((hfo.segments.starti(2:end) - hfo.segments.endi(1:end-1)) <= onecyc);
joinseg = [joinseg, joinseg+1];
joinstart = setdiff(joinseg(:,1),joinseg(:,2));
joinend   = setdiff(joinseg(:,2),joinseg(:,1));
hfo.segments.endi(joinstart)   = hfo.segments.endi(joinend);
hfo.segments.cycles(joinstart) = hfo.segments.cycles(joinend);
hfo.segments(joinseg(:,2),:) = [];
% for ii = numel(joinseg):-1:1
%   hfo.segments.endi(joinseg(ii)) = hfo.segments.endi(joinseg(ii)+1);
% end
% hfo.segments(joinseg+1,:) = [];

% Require full cycles
hfo.segments.cycles(2:end) = diff(hfo.segments.cycles);
hfo.segments.cycles = hfo.segments.cycles / 2;
hfo.segments = hfo.segments(hfo.segments.cycles >= cfg.minCycles, :);

% finalize
hfo.segments.start__sec = hfo.segments.starti / cfg.fs__hz;
hfo.segments.end__sec   = hfo.segments.endi   / cfg.fs__hz;




  %% Self-describing structure
  
  function readme = get_CFG_README()
    readme = struct();
    readme.fs__hz       = 'Sampling rate (Hz)';
    readme.sdthresh     = 'Peaks detection threshold in SD';
    readme.minDist__ms  = 'Minimum distance between cycles (ms)';
    readme.maxDist__ms  = 'Maximum distance between cycles (ms)';
    readme.reftime__sec = '[start end] time segment to use as sd normalization reference (sec)';
    readme.minCycles    = 'Number of consecutive cycles to be considered a valid segment';
  end

  function readme = get_HFO_README()
    readme = struct();
    readme.cfg      = 'Configurations struct for detect_HFO()';
    readme.sd       = 'Standard deviation of the signal during the reftime__sec range';
    readme.peaks    = 'Index to all detected peaks based on sdthresh and minDist__ms';
    readme.segments.starti        = 'Start indices of valid HFO segments in sigz';
    readme.segments.endi          = 'End indices of valid HFO segments in sigz';
    readme.segments.start__sec    = 'Start time of valid HFO segments in milliseconds';
    readme.segments.end__sec      = 'End time of valid HFO segments in milliseconds';
    readme.segments.maxsigabs__sd = 'Max absolute signal label normalized to SD';
  end

end
