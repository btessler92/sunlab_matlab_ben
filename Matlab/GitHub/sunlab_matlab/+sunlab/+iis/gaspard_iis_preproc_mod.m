function [procdat, interdat, cfg] = gaspard_iis_preproc_mod(eegdat, usercfg)
%%
%   [procdat, interdat, cfg] = gaspard_iis_preproc_mod(eegdat, cfg)
%
% Pre-process EEG data for interictal spike detection base on Gaspard et al.
%
% Input:
%
%   eegdat - struct with following fields:
%     data : nCh x nSamples EEG data
%     fs   : sampling frequency in Hz
%
%   cfg - configuration struct for preprocessing with fields
%     working_fs__hz      : downsample data to approx this rate  (default=256)
%     butter_order        : butterworth bandpass filter order    (default=8)
%     bandpass__hz        : butterworth bandpass filter band     (default=[10 70])
%     adaptive_sdwin__ms  : moving window for adapative SD normalization
%                                                                (default=3000)
%     adaptive_sd_weight  : adaptive SD attenunation weight      (default=4)
%     dt_smoothwin__ms    : window to smooth the EEG derivative  (default=16)
%     teager_win__ms      : window for teager energy calculation (default=8)
%     up_offset__ms       : EEG upslope look-back time point     (default=8)
%     down_offset__ms     : EEG downlope look-ahead time point   (default=16)
%     base_pre__ms        : preceding baseline time point        (default=24)
%     base_post__ms       : trailing baseline time point         (default=28)
%
% Output:
%
%   procdat - processed data with fields
%     fdata  : nCh x nSamples of downsampled and filtered EEG data
%     ffs    : downsampled sampling frequency in Hz
%     teager : nCh x nSamples teager energy values
%     mahal  : nCh x nSamples Mahalanobis distance of feature vector
%     mahal2 : nCh x nSamples Mahalanobis distance of baseline vector
%       
%   interdat - struct with intermediate working data, containing fields
%     varfdata    : nCh x nSamples of adaptive variance values
%     zfdata      : nCh x nSamples of normalized filter data with adpative SD
%     fdata_dt    : nCh x nSamples of EEG derivative values
%     feature_vec : vector of nCh x nSamples x features
%        (:,:,1)  : teager energy
%        (:,:,2)  : EEG upslope
%        (:,:,3)  : EEG downslope
%        (:,:,4)  : preceding baseline
%        (:,:,5)  : trailing baseline
%
%   cfg - input cfg struct with addition field:
%     n.downsample : downsampling rate adopted
%     n.asd        : sample size of adaptive SD window
%     n.teager     : sample size for teager energy window
%     n.smooth     : sample size for dEEG/dt smoothing window
%     n.eeg_up     : look-back samples for EEG upslope
%     n.eeg_down   : look-back samples for EEG upslope
%     n.teg_pre    : samples to preceding teager baseline
%     n.teg_post   : samples to trailing teager baseline
%
% Pre-process data
%   * Downsample
%   * Butterworth bandpass
%   * Adaptive SD normalization (k*ASD + SD)
%   * Calculate Teager energy
%   * Calculate EEG Upslope, Downslope
%   * Formulate feature vector
%   * Calculate Mahalanobis distance
%
% Based on Gaspard et al 2016 Clin Neurophysiol
% + Spencer's mods to reduce false-positive rate:
%   - Adaptive SD normalization to reduce signal amplitude during times of
%     heighted EEG activity (such as due to noise, motion, seizures)
%   - Calcualte a 2nd Mahalanobis dist on for baseline Teager energy values
%     pre and post-spike. Large dist valeus used to reject spikes
%

%% Default values

cfg = struct();

cfg.working_fs__hz      = 256;
cfg.butter_order        = 8;
cfg.bandpass__hz        = [10 70];
cfg.adaptive_sdwin__ms  = 3000;
cfg.adaptive_sd_weight  = 4;
cfg.teager_win__ms      = 8;
cfg.dt_smoothwin__ms    = 16;

cfg.up_offset__ms       = 8;
cfg.down_offset__ms     = 12;
cfg.base_pre__ms        = 24;
cfg.base_post__ms       = 28;

% Overwrite with user settings
if exist('usercfg','var')
  FF = fieldnames(usercfg);
  for ff = 1:numel(FF)
    cfg.(FF{ff}) = usercfg.(FF{ff});
  end
end

procdat  = struct();
interdat = struct();
if isempty(eegdat), return; end


%% Process data

% Downsample
cfg.n.downsample = floor(eegdat.fs / cfg.working_fs__hz);
procdat.fdata = [];
for ii = 1:size(eegdat.data,1)
  procdat.fdata(ii,:) = decimate(double(1e3*eegdat.data(ii,:)), cfg.n.downsample);
end
procdat.ffs = eegdat.fs / cfg.n.downsample;

% Butterworth filter
[filtb,filta] = butter(cfg.butter_order/2, 2*cfg.bandpass__hz./procdat.ffs);
procdat.fdata = filtfilt(filtb,filta,procdat.fdata')';

% Adpative SD normalization
cfg.n.asd         = ceil(cfg.adaptive_sdwin__ms  /1000 * procdat.ffs);
interdat.varfdata = smoothdata(procdat.fdata'.^2,'movmean',cfg.n.asd)';
interdat.zfdata   = procdat.fdata ./ sqrt(cfg.adaptive_sd_weight*interdat.varfdata + mean(procdat.fdata.^2,2));

% Teager energy: x(t)^2 - x(t-4)*x(t+4)
cfg.n.teager   = ceil((cfg.teager_win__ms/2000) * procdat.ffs);
procdat.teager = nan(size(interdat.zfdata));
procdat.teager(:,(1+cfg.n.teager):end-cfg.n.teager) = ...
  interdat.zfdata(:,(1+cfg.n.teager):end-cfg.n.teager).^2 - ...
  interdat.zfdata(:,1:end-2*cfg.n.teager).*interdat.zfdata(:,(1+2*cfg.n.teager):end);
procdat.teager = smoothdata(procdat.teager','movmean',2*cfg.n.teager)';

% Smoothed Derivatives
cfg.n.smooth    = 2*round(cfg.dt_smoothwin__ms/2  /1000 * procdat.ffs) + 1;
interdat.fdata_dt = smoothdata(diff(interdat.zfdata, [],2)','movmean',cfg.n.smooth)';
interdat.fdata_dt = [zeros(size(interdat.fdata_dt,1),1), interdat.fdata_dt];


%% Construct feature vec

% Upslope and downslope
cfg.n.eeg_up   = ceil(cfg.up_offset__ms   /1000 * procdat.ffs);
cfg.n.eeg_down = ceil(cfg.down_offset__ms /1000 * procdat.ffs);
cfg.n.teg_pre  = ceil(cfg.base_pre__ms    /1000 * procdat.ffs);
cfg.n.teg_post = ceil(cfg.base_post__ms   /1000 * procdat.ffs);

interdat.feature_vec        = nan([size(procdat.fdata),8]);
interdat.feature_vec(:,:,1) = procdat.teager;
interdat.feature_vec(:,1+cfg.n.eeg_up-1:end,  2) =  interdat.fdata_dt(:,1:end-cfg.n.eeg_up+1);
interdat.feature_vec(:,1:end-cfg.n.eeg_down+2,3) = -interdat.fdata_dt(:,(cfg.n.eeg_down-1):end);
interdat.feature_vec(:,1+cfg.n.teg_pre-1:end, 4) =  procdat.teager(:,1:end-cfg.n.teg_pre+1);
interdat.feature_vec(:,1:end-cfg.n.teg_post+2,5) =  procdat.teager(:,(cfg.n.teg_post-1):end);

% Flip signs so that eeg derivatives always consistent with the sign of spike peak
sign_fdata = sign(procdat.fdata);
interdat.feature_vec(:,:,2:3) = interdat.feature_vec(:,:,2:3) .* sign_fdata;


%% Calculate Mahalanobis distance

% Based on Teager energy and EEG slope (from Gaspard)
dat = interdat.feature_vec(:,:,[1 2 3]);
dat = reshape(dat, [], size(dat,3));
nanmask  = all(~isnan(dat),2);
procdat.mahal = mahal(dat, dat(nanmask,:))';
procdat.mahal = reshape(procdat.mahal,size(procdat.fdata,1),[]);

mdat = mean(dat,1,'omitnan');
mdat = max(mdat, 0);
signmask = all(dat > mdat,2);
procdat.mahal(~signmask) = 0;
procdat.mahal = sqrt(procdat.mahal);

% Second M-dist for baseline, we would this to be small instead of large
dat2 = interdat.feature_vec(:,:,[4 5]);
dat2 = reshape(dat2, [], size(dat2,3));
nanmask  = all(~isnan(dat2),2);
procdat.mahal2 = mahal(dat2, dat2(nanmask,:))';
procdat.mahal2 = reshape(procdat.mahal2,size(procdat.fdata,1),[]);
procdat.mahal2 = sqrt(procdat.mahal2);

end