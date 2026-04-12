function [header, data] = tdtmat2edf3(tdtstruct, edffile)
% TDTMAT2EDF.m
%   tdtmat2edf()
% Prompts for TDT mat file and output file.
%
%   tdt2edf(tdtstruct, edffile)
% Saves to EDF a struct loaded through TDT2Mat

persistent lastdir;

VERSION = 'v3.1 2021.7.12';

%% Preparation

if isempty(lastdir)
  lastdir = '.';
end

if ~exist('tdtstruct', 'var')
  [tdtstruct, pathname] = uigetfile('*.mat',lastdir);
  if tdtstruct(1) == 0
    disp('tdtmat2edf: Cancelled by user.');
    return;
  end
  tdtstruct = fullfile(pathname, tdtstruct);
end  

if ischar(tdtstruct) || isstring(tdtstruct)
  tdtstruct = load(tdtstruct);
end

fn = fieldnames(tdtstruct);
if ~all(ismember({'info','streams'},fn))
  error('Incompatible data struct for EDF conversion.');
end

if ~exist('edffile','var')
  [edffile, pathname] = uiputfile('*.edf',lastdir);
  if edffile(1) == 0
    disp('tdtmat2edf: Cancelled by user.');
    return;
  end
  edffile = fullfile(pathname, edffile);
end

%% Set up header
startdate = datetime(tdtstruct.info.date);
starttime = datetime(tdtstruct.info.utcStartTime);
% dur       = duration(tdtstruct.info.duration);  % duration incorrect if > 24 hours
nchan     = sum(structfun(@(x) size(x.data,1), tdtstruct.streams));

% main header
header = edfheader("EDF+");
header.Patient    = [tdtstruct.info.blockname,' X X X'];
header.Recording  = ['Startdate ',datestr(startdate,'dd-mmm-yyyy'), ' X X X'];
header.StartDate  = datestr(startdate,'dd.mm.yy');
header.StartTime  = datestr(starttime,'HH.MM.SS');
header.NumSignals = nchan;
header.DataRecordDuration = seconds(0.00004096*2^7*300);
header.PhysicalMin        = -32768 * ones(nchan,1);
header.PhysicalMax        =  32767 * ones(nchan,1);
header.DigitalMin         = -32768 * ones(nchan,1);
header.DigitalMax         =  32767 * ones(nchan,1);
header.SignalLabels       = strings(nchan,1);
header.TransducerTypes    = strings(nchan,1);
header.PhysicalDimensions = strings(nchan,1);
header.Prefilter          = strings(nchan,1);


%% Process channels
FF = fieldnames(tdtstruct.streams);
cc = 1;
data = cell(nchan,1);
for ff = 1:numel(FF)
  
  % Scale the data into range
  msd = mean(tdtstruct.streams.(FF{ff}).data(:)) + ...
        std(tdtstruct.streams.(FF{ff}).data(:));
  if msd < 1e-3
    tdtstruct.streams.(FF{ff}).data = 1e6 * tdtstruct.streams.(FF{ff}).data;    
    units = "uV";
  elseif msd < 1
    tdtstruct.streams.(FF{ff}).data = 1e3 * tdtstruct.streams.(FF{ff}).data;
    units = "mV";
  else
    units = "V";
  end
  
  for ii = 1:size(tdtstruct.streams.(FF{ff}).data,1)
    if size(tdtstruct.streams.(FF{ff}).data,1) > 1
      header.SignalLabels(cc) = string(sprintf('%s_%d',FF{ff},ii));
    else
      header.SignalLabels(cc) = string(FF{ff});
    end
    header.PhysicalDimensions(cc) = units;
    data{cc} = tdtstruct.streams.(FF{ff}).data(ii,:);
    
    % guard the data within int16 range
    data{cc} = max(-32768, data{cc});
    data{cc} = min( 32767, data{cc});
    
    header.PhysicalMax(cc) = ceil(max(data{cc}));
    header.PhysicalMin(cc) = ceil(min(data{cc}));
    sf = (header.PhysicalMax(cc) - header.PhysicalMin(cc))./(header.DigitalMax(cc) - header.DigitalMin(cc));
    dc = header.PhysicalMax(cc) - sf.* header.DigitalMax(cc);
    data{cc} = (data{cc} - dc) / sf;

    samplerate = round(seconds(header.DataRecordDuration * tdtstruct.streams.(FF{ff}).fs));
    ndat = numel(data{cc});
    header.NumDataRecords(cc) = ceil(ndat ./ samplerate);
    nsam = header.NumDataRecords(cc) * samplerate;
    data{cc} = padarray(data{cc}, [0 nsam-ndat], 0, 'post');
    data{cc} = data{cc}';
    
    cc = cc + 1;
    
  end
end

header.NumDataRecords = max(header.NumDataRecords);



%% Set up annotation (epocs)

if isfield(tdtstruct, 'epocs') && ~isempty(tdtstruct.epocs)
  FF = fieldnames(tdtstruct.epocs);
  annotation = cell(size(FF));
  for ff = 1:numel(FF)
     annotation{ff} = struct();
     annotation{ff}.Annotations = repmat(string(FF(ff)), numel(tdtstruct.epocs.(FF{ff}).onset), 1);
     annotation{ff}.Onset       = seconds(tdtstruct.epocs.(FF{ff}).onset);
     annotation{ff}.Duration    = seconds(tdtstruct.epocs.(FF{ff}).offset - tdtstruct.epocs.(FF{ff}).onset);
  end
  annotation = cellfun(@struct2table, annotation, 'UniformOutput', false);
  annotation = cat(1, annotation{:});
%   annotation = sortrows(annotation, 'starttime');  
else
  annotation = table(strings(0),seconds([]),seconds([]),'VariableNames',{'Annotations','Onset','Duration'});
end
annotation = table2timetable(annotation,'RowTimes','Onset');
annotation = sortrows(annotation,'Onset');


%% save
disp(['Saving to EDF file "',edffile,'" ...']);
% sunlab.edf.SaveEDF(edffile, data, header);
% edfw = edfwrite(edffile, header, data);
edfw = edfwrite(edffile, header, data, annotation);

disp('Done.');


end
