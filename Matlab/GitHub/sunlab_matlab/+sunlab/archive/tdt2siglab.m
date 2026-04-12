function siglabdat = tdt2siglab(blockpath)
%% TDT2SIGLAB
%   siglabdat = sunlab.tdt2siglab()
%   siglabdat = sunlab.tdt2siglab(bloackpath)
% Load TDT data into labeledSignalSet format for Signal Labeler to load up.

persistent lastdir;

VERSION = 'v1.0 2020.12.9';


%% Preparation

if isempty(lastdir)
  lastdir = '.';
end

if ~exist('blockpath', 'var') || isempty(blockpath)
  blockpath = uigetdir(lastdir);
  if blockpath(1) == 0
    disp('tdt2siglab: Cancelled by user.');
    return;
  end
end


%% Compose labeledSignalSet
[~, data_raw] = sunlab.tdt.tdt2mat(blockpath);

siglabdat = labeledSignalSet( ...
  data_raw.streams.EEG1.data, ...
  'SampleRate', data_raw.streams.Raw1.fs, ...
  'MemberNames', arrayfun(@(x) sprintf('EEG1_Ch%d',x), 1:size(data_raw.streams.EEG1.data,1), 'UniformOutput', false));

% Label definitions
labdef.sz = signalLabelDefinition('seizure','LabelType','roi', ...
  'LabelDataType','categorical','Categories',["HYP","LVF","Unclear"]);
addLabelDefinitions(siglabdat, labdef.sz);

% FIXME: add TDT annotations

end