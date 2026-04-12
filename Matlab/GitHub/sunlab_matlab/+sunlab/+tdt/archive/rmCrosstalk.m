function [denoised cfg] = rmCrosstalk(file, cfg_)
% Remove crosstalk from recording
%
%   cfg = rmCrosstalk(file, cfg)
%
% Inputs:
%   file - struct giving the source directory, tank, and recording in
%          strings
%       Ex. 
%       file = struct('source', 'RUData', 
%                     'tank', 'CA1_Opto_RU', 
%                     'recording', 'OP421-220401-105806'); 
%
% Output:
%   cfg    - configuration struct with intermediate outputs
%
% cfg configuration struct fields:
%   plot           - Plot output (0: off, 1: plot result)

% These values are manually calibrated from OP421-220401-105806 GCa2 and RCa2
DMOD_SHIFT = 0; %110; % samples
DMOD_SCALE = 1413;


    %% Configuration
    cfg = struct();
    cfg.plot = 0;
    
    if exist('cfg_','var')
      FF = fieldnames(cfg_);
      for ff = 1:numel(FF)
        cfg.(FF{ff}) = cfg_.(FF{ff});
      end
    end

    cd ..
    path(tjd_sharedcode_pathdef,path);
    cd photometry
    
    path_to_data = 'S:\';

    tanksdir = [path_to_data '/' file.source '/'];
    if ~exist(tanksdir, 'dir')
        error('Data folder not found at: %s', [path_to_data tanksdir])
    end
    
    if isnan(file.recording)
        error("rmCrosstalk must be given an experiment name.")
    end
    if isnan(file.tank)
        error("rmCrosstalk must be given a tank name.")
    end

    recordingname = file.recording;
    blockname = recordingname;
    tankname = file.tank;
    
    %check if recording with these params exist
    
    %% Load in raw FP signals (detector output, carrier frequencies)
    if ~exist('cache', 'var'), cache = mkcache(); end;

    fprintf('Loading store: ''Fi2r''\n');
    S = TDT_Import(tanksdir, tankname, blockname, 'Fi2r', 2); %2 is hardcoded to select second channel, may vary which has data
    S.orgdata = S.data;

    Pls_on  = TDT_Import(tanksdir, tankname, blockname, 'Pls_');
    Pls_off = TDT_Import(tanksdir, tankname, blockname, 'Pls\');
    record_params = TDT_Import(tanksdir, tankname, blockname, 'Fi2i');


    %%
    POSTSTIM_GRACE = 0.004;   % response delay (~1ms) + saturation rebound (~2ms)
    tseg = [Pls_on.timestamps, Pls_off.timestamps + POSTSTIM_GRACE];
    fs   = S.sampling_rate;
    frqs = [record_params.data(1,2) record_params.data(1,6) record_params.data(1,10)];
    % tseg(:,2) = tseg(:,2) + diff(tseg,2);

    interpcfg = struct();
    interpcfg.plot = 0;
    
    [S.interpdata(:,1), interpcfg] = sinePiecewiseInterp(S.orgdata(:,1), fs, frqs, tseg, interpcfg);

    %% Demod
    [denoised, demodcfg] = sunlab.tdt.quickdemod(S.interpdata(:,1),fs,frqs, cfg);
    
    denoised = DMOD_SCALE*[denoised(ones(DMOD_SHIFT,1),:); denoised];
    
    %S.demodfs = demodcfg.demodfs__Hz;
end