function [header, data] = szmat2edf(szmat, edffile)
%%
%   [header, data] = szmat2edf(szmat, edffile)
%

persistent lastdir;

VERSION = 'v1.0 2022.11.22';
header  = [];
data    = [];

%% Preparation

if isempty(lastdir)
  lastdir = '.';
end

if ~exist('szmat', 'var')
  szmat = uigetfile('*.mat',lastdir);
  if szmat(1) == 0
    disp('szmat2edf: Cancelled by user.');
    return;
  end
end  

if ischar(szmat) || isstring(szmat)
  szmat = load(szmat);
end

% % fn = fieldnames(szmat);
% % if ~all(ismember({'info','streams'},fn))
% %   error('Incompatible data struct for EDF conversion.');
% % end

if ~exist('edffile','var')
  edffile = sunlab.utils.uiputfile('*.edf',lastdir);
  if edffile(1) == 0
    disp('szmat2edf: Cancelled by user.');
    return;
  end
end

%% Conversion
starttime = datetime(szmat.SzOnsetDateTime);
% dur       = duration(tdtstruct.info.duration);  % duration incorrect if > 24 hours

DATA_FIELD = {'EEG','EEG1','EEG2','EEG3','EEG4','EEG5','EEG6','EEG7','EEG8','EEG9','EEG10','EEG11','EEG12',...
              'PHOTOM_GCa','PHOTOM_RCa','PHOTOM_IGa','PHOTOM_IRa','PHOTOM_GCa2','PHOTOM_RCa2','PHOTOM_IGa2','PHOTOM_IRa2'};
FF         = intersect(fieldnames(szmat),DATA_FIELD);
nchan      = numel(FF); % + photometry

% main header
header = struct();
header.ver        = 0;
header.patientID  = [char(szmat.SeizureID),' X X X'];
header.recordID   = ['Startdate ',datestr(starttime,'dd-mmm-yyyy'), ' X X X'];
header.startdate  = datestr(starttime,'dd.mm.yy');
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
data = cell(nchan,1);
for ff = 1:numel(FF)
  
  if startsWith(FF{ff}, 'EEG')
    dat = szmat.(FF{ff}).EEG_filt;
    chlabel = strrep(FF{ff},'EEG','Ch');
    if strcmp(chlabel,'Ch'), chlabel = 'Ch1'; end
    if isfield(szmat, chlabel) && szmat.(chlabel) ~= ""
      header.labels{ff} = char(szmat.(chlabel));
    else
      header.labels{ff} = char(chlabel);
    end
    header.samplerate(ff) = round(header.duration * szmat.EEGfs__hz);
    
  elseif startsWith(FF{ff}, 'PHOTOM')
    dat = 100*(szmat.(FF{ff}).PHOTOM_dF - 1);
    chlabel = extractAfter(FF{ff},'_');
    if isfield(szmat, chlabel) && szmat.(chlabel) ~= ""
      header.labels{ff} = char(szmat.(chlabel));
    else
      header.labels{ff} = char(chlabel);
    end
    header.samplerate(ff) = round(header.duration * szmat.PHOTOMfs__hz);    
    
  else
    continue;
  end
  
  % Scale the data into range
  msd = mean(dat(:)) + std(dat(:));
  if msd < 1e-3
    dat = 1e6 * dat;    
    units = 'uV';
  elseif msd < 1
    dat = 1e3 * dat;
    units = 'mV';
  else
    units = 'V';
  end
  
  header.units{ff} = units;
  data{ff} = dat;

%     % guard the data within int16 range
%     data{cc} = max(-32768, data{cc});
%     data{cc} = min( 32767, data{cc});

end

% annotation (epocs)
% % annotation = {};
% % if isfield(tdtstruct, 'epocs') && ~isempty(tdtstruct.epocs)
% %   FF = fieldnames(tdtstruct.epocs);
% %   for ff = 1:numel(FF)
% %      annotation{ff} = struct();
% %      annotation{ff}.event     = repmat(FF(ff), numel(szmat.epocs.(FF{ff}).onset), 1);
% %      annotation{ff}.starttime = szmat.epocs.(FF{ff}).onset;
% %      annotation{ff}.duration  = szmat.epocs.(FF{ff}).offset - szmat.epocs.(FF{ff}).onset;
% %   end
% %   annotation = cellfun(@struct2table, annotation, 'UniformOutput', false);
% %   annotation = cat(1, annotation{:});
% %   annotation = sortrows(annotation, 'starttime');
% %   header.annotation = table2struct(annotation,'ToScalar',true);
% %   
% % else
  header.annotation.event     = {};
  header.annotation.starttime = [];
  header.annotation.duration  = [];
% % end

%% save
disp(['Saving to EDF file "',char(edffile),'" ...']);
header = sunlab.edf.SaveEDF(edffile, data, header);

disp('Done.');
