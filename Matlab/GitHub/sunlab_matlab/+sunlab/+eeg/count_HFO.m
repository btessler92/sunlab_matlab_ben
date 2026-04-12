function hfo = count_HFO(hfo, cfg)
%% count_hfo.m
%   [hfo, cfg] = count_hfo(hfo, cfg)
% Computes histogram for HFO.
%
% Fields of struct 'cfg':
%   binsize__sec  - Histogram bin size (sec)
%   binrange__sec - [start end] range of histogram bins
%
% Recommended starting values:
%   cfg.binsize__sec  = 0.5
%   cfg.binrange__sec = [0 6000]

  cfg.VERSION = 'count_HFO(), v2.0, 2010.11.19';
  cfg.README  = get_CFG_README();
  
  hfo.README   = update_HFO_README();
  hfo.hist_cfg = cfg;
  
  hfo.histT__sec = cfg.binrange__sec(1):cfg.binsize__sec:cfg.binrange__sec(2);
  
  hfo.hist = histcounts(hfo.segments.start__sec, hfo.histT__sec);  
  if ismember('overlap',hfo.segments.Properties.VariableNames)
    hfo.isolate_hist = histcounts(hfo.segments.start__sec(~hfo.segments.overlap), hfo.histT__sec);
  end
  hfo.histT__sec = hfo.histT__sec(1:end-1) + cfg.binsize__sec/2;
  
  function readme = get_CFG_README()
    readme = struct();
    readme.binsize__sec  = 'Histogram bin size';
    readme.binrange__sec = 'Range of histogram bins';    
  end

  function readme = update_HFO_README(readme)
    readme.hist_cfg     = 'Configuration for count_HFO();';
    readme.histT__sec   = 'Histogram bin size';
    readme.hist         = 'Histogram of all HFO segments';    
    readme.isolate_hist = 'Histogram of non-overlap HDO segments only';    
  end

end