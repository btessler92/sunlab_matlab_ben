function [lims, cfg] = estlims(data, cfg_)
%% estlims.m
%   [lims, cfg] = estlims(data)
%   [lims, cfg] = estlims(data, cfg)
% Estimate the plotting limits of the data.
%
% Input cfg struct:
%   mode   - modes to estimating the limits
%            "maxmin"   - based on the maximum and minimum value of the data
%            "quantile" - based on the quantile range of the data [defualt]
%   quant  - [lo hi] quantile range for "quantile" mode [default: [0.001 0.999]
%   symm   - true for symmetrical +/- limits [default: false]
  
cfg = struct('mode', "quantile", 'quant', [0.01 0.99], 'symm', false);
if exist('cfg_','var')
  FF = fieldnames(cfg_);
  for ff = 1:numel(FF)
    cfg.(FF{ff}) = cfg_.(FF{ff});
  end
end

lims = [nan nan];
switch cfg.mode
  case "maxabs"
    lims = [min(data(:)), max(data(:))];    
    
  case "quantile"
    lims = quantile(data(:), cfg.quant);
    
end

if cfg.symm
  lims = max(abs(lims)) * [-1 1];
end

end