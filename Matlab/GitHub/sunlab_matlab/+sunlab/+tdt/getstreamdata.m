function tdtmat = getstreamdata(tdtmat, storenames)
%% getstreamdata.m
% Retrieves TDT stream data by calling TDTbin2mat
%   tdtmat = getstreamdata(tdtmat, storenames)
% Examines tdtmat.stream at the specified storenames for deferred loading
% of data. Calls TDTbin2mat as necessary to retrieve data. Returns new
% tdtmat with data retrieved.

if any(~isfield(tdtmat, {'streams','tdtheader','time_ranges'})), return; end

if ~exist('storenames','var') || isempty(storenames)
  storenames = fieldnames(tdtmat.streams);
elseif ischar(storenames)
  storenames = {storenames};
end

% Filter out unnecessary stores
smask = ismember(storenames,fieldnames(tdtmat.streams));
storenames = storenames(smask);
dmask = cellfun(@(x) isfield(tdtmat.streams.(x),'getstreamdata'), storenames);
storenames = storenames(dmask);

% Retrieve data
if ~isempty(storenames)
  data = sunlab.tdt.TDTbin2mat_Spencer(tdtmat.info.blockdir, ...
      'HEADERS', tdtmat.tdtheader, 'STORE', storenames, ...
      'T1', tdtmat.time_ranges(1), 'T2', tdtmat.time_ranges(2));
  for ss = 1:numel(storenames)
    tdtmat.streams.(storenames{ss}) = data.streams.(storenames{ss});
  end
end