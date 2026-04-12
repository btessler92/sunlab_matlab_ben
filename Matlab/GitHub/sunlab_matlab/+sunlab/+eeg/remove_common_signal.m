function [cleandata, pcaout] = remove_common_signal(data, cfg)
%%  remove_common_signal.m
%   [data, pcaout] = remove_common_signal(data, cfg)
% Using PCA to remove commond signal in recording data (chan x samples).
%   [COEFF, SCORE] = pca(data')
% COEFF with the same sign across all channels are removed from data.
% 
% Configuration (cfg) fields:
%   cfg.SampleWeights - Weighting factor of each sample (default all equal)
%                       Use this to screen for optostim segments
%   cfg.SampleSteps   - Calculate PCA using every SampleSteps data point
%                       (default: 1)
%   cfg.ExcludeSD     - Exclude excessive data values above +/- ExcludeSD
%                       (default: 0 = not used)
%   cfg.ChanWeights   - Weighting factor for each channel (default all equal)
%   cfg.SignalChans   - Channels to consider for COEFF signs;
%                       COEFF of non-SignalChan are ignored.
%   cfg.PC1Only       - 1 to use PC1 as the only common signal
%
% Output:
%   data             - Cleaned data
%   pcaout.COEFF     - Coefficients from pca()
%   pcaout.SCORE     - Scores from pca()
%   pcaout.LAENT     - Variances from pca()
%   pcaout.CommonPC  - PCs identified as the common signal
%   pcaout.CommonSig - The common signal (mean(COEFFs) * SCORE of SignalChans)

  VERSION = 'v1.7, 2025.6.16';

  % Build PCA options
  if ~exist('cfg','var'), cfg = struct(); end

  if ~isfield(cfg, 'PC1Only')
    cfg.PC1Only     = false;
  end  
  if ~isfield(cfg, 'SampleSteps')
    cfg.SampleSteps = 1;
  end  
  if ~isfield(cfg, 'ExcludeSD')
    cfg.ExcludeSD   = 0;
  end  

  
  % Reduce data for faster PCA
  mask_idx = false(1,size(data,2));
  if cfg.SampleSteps > 1
    mask_idx(1:cfg.SampleSteps:end) = true;
  else
    mask_idx(:) = true;
  end

  % Outlier values
  % mid_ = median(data,2);
  % mad_ = mad(data,1,2);
  mn_ = mean(data,2);
  sd_ = std(data,[],2);
  z_data = (data - mn_) ./ sd_;
  if cfg.ExcludeSD
    z_mask = max(abs(z_data),[],1) < cfg.ExcludeSD;
    mask_idx = z_mask & mask_idx;
  end

  data_pca = z_data(:,mask_idx);
  
  opts = {};
  if isfield(cfg, 'SampleWeights')
    opts = [opts, 'Weights', cfg.SampleWeights(mask_idx)];
  end
  if isfield(cfg, 'ChanWeights')
    opts = [opts, 'VariableWeights', cfg.ChanWeights];
  end  
  if ~isfield(cfg, 'SignalChans')
    cfg.SignalChans = 1:size(data,1);
  end
  
  % Perform PCA
  pcaout = struct('VERSION', VERSION);
  [pcaout.COEFF, S, pcaout.LATENT, ~, ~, mdata] = pca(data_pca', 'Centered', false, opts{:});
  pcaout.SCORE = (z_data' - mdata) * pcaout.COEFF;
  
  % zeros the 1st 10 samples of SCORE to remove transient data: 
  pcaout.SCORE(1:10,:) = 0;  

  if cfg.PC1Only
    pcaout.CommonPC = [true, false(1,size(data,1)-1)];
  
  else
    % Identify the common PCs
    pcsign = sign(pcaout.COEFF);
    pcsign = pcsign(cfg.SignalChans,:);
    pcsign = pcsign == pcsign(1,:);
    
    % evaluate whether to include PC1
    pcsign = all(pcsign,1);
    pcaout.CommonPC = pcsign;
    % pcaout.COEFF
    % pcaout.LATENT / sum(pcaout.LATENT)
    % cfg
  end
%   pcaout

  % Cleaned output
  if any(pcaout.CommonPC) 
    commsig   = pcaout.COEFF(:,pcaout.CommonPC) * pcaout.SCORE(:,pcaout.CommonPC)';
    commsig   = (commsig .* sd_) + mn_;
    cleandata = data - commsig;

    % test for correlation reduction
    if ~cfg.PC1Only && numel(cfg.SignalChans) > 2
      r0 = sum(corr(data(cfg.SignalChans,:)').^2,     'all');
      r1 = sum(corr(cleandata(cfg.SignalChans,:)').^2,'all');
      if r1 > r0
        cleandata = data;
        pcaout.CommonPC(:) = false;
      end
      pcaout.before_after_corrlections = [r0 r1];
    end
  
  else
    cleandata = data;
  end

  pcaout.CommonSig = mean(pcaout.COEFF(cfg.SignalChans,pcaout.CommonPC),1) ...
                   * pcaout.SCORE(:,pcaout.CommonPC)';
  pcaout.CommonSig = (pcaout.CommonSig * mean(sd_)) - mean(mn_);


end
