function [procdat, cfg] = gaspard_iis_detect_mod(procdat, usercfg)
%%
%   [procdat, cfg] = gaspard_iis_detect_mod(procdat, cfg)
%
% Interictal spike detection base on Gaspard et al.
%
% Input:
%
%   procdat - preprocessed data from gaspard_iis_prepoc_mod() with fields
%     mahal
%     mahal2
%     fdata
%
%   cfg - struct of configuration settings with fields
%     mahal_lowerbound  : threshold for Mahalanobis dist        (default=3)
%     mahal_upperbound  : cut-off for wild Mahalanobis dist     (default=30)
%     mahal2_upperbound : cut-off for baseline Mahalanobis dist (default=1)
%     separation__ms    : minimum separation between spikes     (default=100)

%% Configuration settings

cfg = struct();

cfg.mahal_lowerbound    = 4;
cfg.mahal_upperbound    = 50;
cfg.mahal2_upperbound   = 1;
cfg.separation__ms      = 100;

% Overwrite with user settings
if exist('usercfg','var')
  FF = fieldnames(usercfg);
  for ff = 1:numel(FF)
    cfg.(FF{ff}) = usercfg.(FF{ff});
  end
end

if isempty(procdat), return; end

%% 
cfg.n.separation = ceil(cfg.separation__ms  /1000 * procdat.ffs);

procdat.idx_spikes  = {};
procdat.sign_spikes = {};
for cc = 1:size(procdat.mahal,1)
  [pks, procdat.idx_spikes{cc}] = findpeaks(procdat.mahal(cc,:), ...
    'MinPeakHeight',   cfg.mahal_lowerbound, ...
    'MinPeakDistance', cfg.n.separation );

  % Remove large Mahal spikes
  procdat.idx_spikes{cc}(pks > cfg.mahal_upperbound) = [];

  % Remove spikes not starting or returning to baseline
  m2 = procdat.mahal2(cc,procdat.idx_spikes{cc});
  procdat.idx_spikes{cc}(m2 > cfg.mahal2_upperbound) = [];
  
  % Remove spike too close to the boundaries
  procdat.idx_spikes{cc}(procdat.idx_spikes{cc}-cfg.n.separation < 1) = [];
  procdat.idx_spikes{cc}(procdat.idx_spikes{cc}+cfg.n.separation > size(procdat.mahal,2)) = [];
  
  % identify between positive going or negative going spike
  procdat.sign_spikes{cc} = sign(procdat.fdata(cc,procdat.idx_spikes{cc}));
  
end


end
