function edfgo(blockpaths)
%% EDFGO.m
%   sunlab.edfgo()
%   sunlab.edfgo(blockpaths)
% Create an EDF of the processed TDT data.

persistent lastdir;

VERSION = 'v1.0 2020.12.8';

%% Preparation

% Ask for data path
if isempty(lastdir)
  lastdir = '.';
end
if ~exist('blockpaths', 'var')
  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir);
  if isempty(blockpaths)
    disp('edfgo: Cancelled by user.');
    return;
  end
elseif ischar(blockpaths)
  blockpaths = {blockpaths};
end

for bb = 1:numel(blockpaths)
  try
    processBlock(blockpaths{bb});
  catch ME
    getReport(ME)
  end
end

disp('All done.');


%% 
  function processBlock(blk)

    datapath = fullfile(blk,'matlab_eeggo');
    disp(['Loading data from "',datapath,'" ...']);

    data_raw = load(fullfile(datapath,'data_tdtraw'));
    data_rmstim = load(fullfile(datapath,'data_rmstim_filt'));
    hfo         = load(fullfile(datapath,'hfo'));
    fs          = data_raw.streams.Raw1.fs;
    data_raw.streams.Raw1.data = data_raw.streams.Raw1.data(data_rmstim.cfg.ipsi_CA1_channel,:);
    
    data = struct();
    data.info = data_raw.info;
    data.streams.FastRipple = data_raw.streams.Raw1;
    data.streams.Ripple     = data_raw.streams.Raw1;
    data.streams.Seizure    = data_raw.streams.Raw1;
    data.streams.Stim       = data_raw.streams.Raw1;
    data.streams.TDTRaw     = data_raw.streams.Raw1;
    data.streams.Filt       = data_rmstim.streams.Raw1;
    
    % Construct stim wave
    data.streams.Stim.data(:) = 0;
    if isfield(data_raw.epocs,'Pls_')
      t0  = round(data_raw.epocs.Pls_.onset  * fs);
      t1 = round(data_raw.epocs.Pls_.offset * fs);
      for ii = 1:numel(data_raw.epocs.Pls_.onset)
        data.streams.Stim.data(t0(ii):t1(ii)) = 1;      
      end
    end
    if isfield(data_raw.epocs,'Brst')
      t0 = round(data_raw.epocs.Brst.onset  * fs);
      t1 = round(data_raw.epocs.Brst.offset * fs);
      for ii = 1:numel(data_raw.epocs.Brst.onset)
        data.streams.Stim.data(t0(ii):t1(ii)) = data.streams.Stim.data(t0(ii):t1(ii)) + 1;      
      end
    end
    
    % Construct seizure marker
    data.streams.Seizure.data(:) = 0;
    szfile = fullfile(datapath,'sztable');
    if exist(fullfile(datapath,'sztable.mat'),'file')
      sztable = load(szfile,'sztable');
      sztable = sztable.sztable;
      t0 = round(sztable.StartTime__sec * fs);
      t1 = round((sztable.StartTime__sec+sztable.Duration__sec) * fs);
      for ii = 1:height(sztable)
        switch sztable.SeizureType(ii)
          case "HYP"
            szval = 1;
          case "LVF"
            szval = 2;
          otherwise
            szval = -1;
        end
        data.streams.Seizure.data(t0(ii):t1(ii)) = szval;      
      end
    end
    
    % Ripple marker
    data.streams.Ripple.data(:) = 0;
    t0 = round(hfo.ripple.segments.start__sec * fs);
    t1 = round(hfo.ripple.segments.end__sec   * fs);
    for ii = 1:height(hfo.ripple.segments)
      if hfo.ripple.segments.overlap(ii)
        data.streams.Ripple.data(t0(ii):t1(ii)) = 1;      
      else
        data.streams.Ripple.data(t0(ii):t1(ii)) = 2;      
      end
    end

    % Fast Ripple marker
    data.streams.FastRipple.data(:) = 0;
    t0 = round(hfo.fastrip.segments.start__sec * fs);
    t1 = round(hfo.fastrip.segments.end__sec   * fs);
    for ii = 1:height(hfo.fastrip.segments)
      if hfo.fastrip.segments.overlap(ii)
        data.streams.FastRipple.data(t0(ii):t1(ii)) = 1;      
      else
        data.streams.FastRipple.data(t0(ii):t1(ii)) = 2;      
      end
    end
    
    %% Save as EDF
    edffile = fullfile(datapath,'edf_rmstim_filt_hfo.edf');
    disp(['Saving to EDG file "',edffile,'" ...']);
    sunlab.tdtmat2edf(data, edffile);
    
  end

end