function [header, data] = tdtmat2edf(tdtstruct, edffile)
% TDTMAT2EDF.m
%   tdtmat2edf()
% Prompts for TDT mat file and output file.
%
%   tdt2edf(tdtstruct, edffile)
% Saves to EDF a struct loaded through TDT2Mat

persistent lastdir;

VERSION = 'v2.3 2022.11.22';
header  = [];
data    = [];

%% Preparation

if isempty(lastdir)
  lastdir = '.';
end

if ~exist('tdtstruct', 'var')
  tdtstruct = uigetfile('*.mat',lastdir);
  if tdtstruct(1) == 0
    disp('tdtmat2edf: Cancelled by user.');
    return;
  end
end  

if ischar(tdtstruct) || isstring(tdtstruct)
  tdtstruct = load(tdtstruct);
end

fn = fieldnames(tdtstruct);
if ~all(ismember({'info','streams'},fn))
  error('Incompatible data struct for EDF conversion.');
end

if ~exist('edffile','var')
  edffile = sunlab.utils.uiputfile('*.edf',lastdir);
  if edffile(1) == 0
    disp('tdtmat2edf: Cancelled by user.');
    return;
  end
end

%% Conversion
startdate = datetime(tdtstruct.info.date);
starttime = datetime(tdtstruct.info.utcStartTime);
% dur       = duration(tdtstruct.info.duration);  % duration incorrect if > 24 hours
nchan     = sum(structfun(@(x) size(x.data,1), tdtstruct.streams));

% main header
header = struct();
header.ver        = 0;
header.patientID  = [tdtstruct.info.blockname,' X X X'];
header.recordID   = ['Startdate ',datestr(startdate,'dd-mmm-yyyy'), ' X X X'];
header.startdate  = datestr(startdate,'dd.mm.yy');
header.starttime  = datestr(starttime,'HH.MM.SS');
% header.length     = 256 * (nchan+1);
header.duration   = 0.00004096*2^7*300;
% header.records    = ceil(seconds(dur)/header.duration) + 1;  
header.channels   = nchan;
header.labels     = cell(nchan,1);
header.transducer = cell(nchan,1);
header.units      = cell(nchan,1);
% header.physmin    = -32768 * ones(nchan,1,'int16');
% header.physmax    =  32767 * ones(nchan,1,'int16');
% header.digmin     = -32768 * ones(nchan,1,'int16');
% header.digmax     =  32767 * ones(nchan,1,'int16');
header.prefilt    = cell(nchan,1);
header.samplerate = ones(nchan,1,'uint16');
% FIXME: LabChart doesn't deal with multiple sampling rates?

% individual channel header
FF = fieldnames(tdtstruct.streams);
cc = 1;
data = cell(nchan,1);
for ff = 1:numel(FF)
  
  % Scale the data into range
  msd = mean(tdtstruct.streams.(FF{ff}).data(:)) + ...
        std(tdtstruct.streams.(FF{ff}).data(:));
  if msd < 1e-3
    tdtstruct.streams.(FF{ff}).data = 1e6 * tdtstruct.streams.(FF{ff}).data;    
    units = 'uV';
  elseif msd < 1
    tdtstruct.streams.(FF{ff}).data = 1e3 * tdtstruct.streams.(FF{ff}).data;
    units = 'mV';
  else
    units = 'V';
  end
  
  for ii = 1:size(tdtstruct.streams.(FF{ff}).data,1)
    if size(tdtstruct.streams.(FF{ff}).data,1) > 1
      header.labels{cc} = sprintf('%s_%d',FF{ff},ii);
    else
      header.labels{cc} = FF{ff};
    end
    header.units{cc}   = units;
    header.samplerate(cc) = round(header.duration * tdtstruct.streams.(FF{ff}).fs);
    data{cc} = tdtstruct.streams.(FF{ff}).data(ii,:);
    
%     % guard the data within int16 range
%     data{cc} = max(-32768, data{cc});
%     data{cc} = min( 32767, data{cc});
    
    cc = cc + 1;
  end
end

% annotation (epocs)
annotation = {};
if isfield(tdtstruct, 'epocs') && ~isempty(tdtstruct.epocs)
  FF = fieldnames(tdtstruct.epocs);
  for ff = 1:numel(FF)
     annotation{ff} = struct();
     annotation{ff}.event     = repmat(FF(ff), numel(tdtstruct.epocs.(FF{ff}).onset), 1);
     annotation{ff}.starttime = tdtstruct.epocs.(FF{ff}).onset;
     annotation{ff}.duration  = tdtstruct.epocs.(FF{ff}).offset - tdtstruct.epocs.(FF{ff}).onset;
  end
  annotation = cellfun(@struct2table, annotation, 'UniformOutput', false);
  annotation = cat(1, annotation{:});
  annotation = sortrows(annotation, 'starttime');
  header.annotation = table2struct(annotation,'ToScalar',true);
  
else
  header.annotation.event     = {};
  header.annotation.starttime = [];
  header.annotation.duration  = [];
end

%% save
disp(['Saving to EDF file "',char(edffile),'" ...']);
header = sunlab.edf.SaveEDF(edffile, data, header);

disp('Done.');


end