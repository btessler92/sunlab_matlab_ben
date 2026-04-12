function hfo = detect_HFO(sigin, cfg)
%% DETECTHFO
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

hfo = struct();
hfo.README = get_HFO_README();

hfo.cfg = cfg;
hfo.cfg.VERSION = 'detect_HFO(), v2.1, 2020.12.31';
hfo.cfg.README = get_CFG_README();


%% Normalize and detect peaks
% Ripple: Min separation = 5 ms
% Fast Ripple: min separation = 2 ms
tt   = (0:numel(sigin)-1)/cfg.fs__hz;
tref = tt > cfg.reftime__sec(1) & tt < cfg.reftime__sec(2);
hfo.sd   = std(sigin(tref));
% hfo.sigz = sigin/hfo.sd;

[pv,hfo.peaks] = findpeaks(sigin, ...
  'MinPeakHeight', cfg.sdthresh*hfo.sd, 'MinPeakDistance', cfg.minDist__ms * cfg.fs__hz/1000);


%% Find peaks separated by more than max separation.
% These are candidates for HFO segments. 
% Ripple: max separation = 12.5 ms
% Fast Ripple: max separation = 4 ms

dpks    = [-cfg.maxDist__ms * cfg.fs__hz, hfo.peaks];
dpks    = diff(dpks);
segidx1 = find(dpks >= cfg.maxDist__ms * cfg.fs__hz/1000);


%% Find segments with more than specified cycles 
dseg = diff(segidx1);
segidx2 = find(dseg >= (cfg.minCycles+1));
segidxS = segidx1(segidx2);
segidxE = segidx1(segidx2+1) - 1;
hfo.segments  = table();
hfo.segments.starti = hfo.peaks(segidxS)';
hfo.segments.endi   = hfo.peaks(segidxE)';
hfo.segments.start__sec = hfo.segments.starti / cfg.fs__hz;
hfo.segments.end__sec   = hfo.segments.endi   / cfg.fs__hz;
for ii = 1:height(hfo.segments)
  hfo.segments.maxsigabs__sd(ii) = max(abs(pv(segidxS(ii):segidxE(ii))));
end
hfo.segments.maxsigabs__sd = hfo.segments.maxsigabs__sd / hfo.sd;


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
