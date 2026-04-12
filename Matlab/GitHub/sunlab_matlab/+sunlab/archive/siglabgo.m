function siglabdat = siglabgo(tdtfile)

% Load raw and filtered signals, and epocs, and compose labeledSignalSet
% object for Signal Labeler App

persistent lastdir;
import sunlab.eeg.powerDb;

VERSION = 'v2.0 2021.1.10';


%% Preparation
if ~exist('lastdir','var')
  lastdir = '.';
end

% Ask for data path
if ~exist('blockpath', 'var')
  [tdtfile, blkpath] = uigetfile('*.mat', 'Pick TDT Mat file', lastdir);
  if tdtfile(1) == 0
    disp('siglabgo: Cancelled by user.');
    return;
  end
  lastdir = blkpath;
end
[~,blockname] = fileparts(tdtfile);


%% Load EEG data
datapath = fullfile(blkpath,['matlab_eeggo_',blockname]);
disp(['Loading data from "',datapath,'" ...']);

data_raw    = load(fullfile(blkpath,tdtfile));
data_rmstim = load(fullfile(datapath,'data_rmstim_filt'));
eegbands    = load(fullfile(datapath,'eegbands_rmstim_filt'));
eegpower    = load(fullfile(datapath,'eegpower_hfo'));
hfo         = load(fullfile(datapath,'hfo'));

data_raw.streams.Raw1.data = data_raw.streams.Raw1.data(data_rmstim.ipsi_CA1_channel,:);

%% Compose labeledSignalSet

siglabdat = labeledSignalSet( ...
  {data_raw.streams.Raw1.data, data_rmstim.streams.Raw1.data, ...
  2*eegbands.data.ripple - 0.0002, 4*eegbands.data.fastrip - 0.0004, ...
  powerDb(eegpower.bands.base)   /2e4 + 0.0015, ...
  powerDb(eegpower.bands.ripple) /2e4 + 0.0015, ...
  powerDb(eegpower.bands.fastrip)/2e4 + 0.0015}, ...
  'SampleRate', data_rmstim.streams.Raw1.fs, ...
  'MemberNames', {'TDTRaw','FiltData','Ripple_band','FastRipple_band', ...
  'Power_base','Power_ripple','Power_fastrip'});

% Label definitions
labdef.sz = signalLabelDefinition('seizure','LabelType','roi', ...
  'LabelDataType','categorical','Categories',["HYP","LVF","Unclear"]);
labdef.ripp = signalLabelDefinition('ripple','LabelType','roi', ...
  'LabelDataType','logical');
labdef.frip = signalLabelDefinition('fast_ripple','LabelType','roi', ...
  'LabelDataType','logical');
addLabelDefinitions(siglabdat, [labdef.sz, labdef.ripp, labdef.frip]);

% Seizure labels
szfile = fullfile(datapath,'sztable');
if exist(fullfile(datapath,'sztable.mat'),'file')
  sztable = load(szfile,'sztable');
  sztable = sztable.sztable;
  limits  = [sztable.StartTime__sec  sztable.StartTime__sec+sztable.Duration__sec];
  setLabelValue(siglabdat, 2, 'seizure', limits, sztable.SeizureType); 
end

% HFO labels
if ~isempty(hfo.ripple.segments)
  setLabelValue(siglabdat, 3, 'ripple', ...
    [hfo.ripple.segments.start__sec, hfo.ripple.segments.end__sec], ...
    hfo.ripple.segments.overlap);
end

if ~isempty(hfo.fastrip.segments)
  setLabelValue(siglabdat, 4, 'fast_ripple', ...
    [hfo.fastrip.segments.start__sec, hfo.fastrip.segments.end__sec], ...
    hfo.fastrip.segments.overlap);
end

end