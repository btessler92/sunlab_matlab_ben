function newTS = multipoint_timewarp(ts, orgTime, newTime)
%% multipoint_timewarp
%
%   newTS = multipoint_timewarp(ts, orgTime, newTime)
%
% Segment and reassign timestamp vector 'ts' to new timestamp values.
% Segmentation specified in 'orgTime'. The segmentation points will be
% aligned to the new timestamps specified in 'newTime'. Timestamp values in
% between segmentation point will be linearly remapped. The output 'newTS' has
% the same size as the input 'ts' vector with reassigned timestamp values.
%
% In additional to specifying the new segmentation timestamps, the first
% and last entries of 'newTime' specifies the new start and end times for the
% data. Therefore, the number of values in newTime should always be 2 more
% than 'orgTime'.
%
% Input:
%   ts      - input timestamp vector
%   orgTime - vector of segmentation timestamps corresponding to values in 'ts'             
%             need to be in ascending order.
%   newTime - vector of new segmentation timestamp values;
%             need to be in ascending order,
%             Variation 1: vector size = size of oldTime,
%               timestamp for each corresponding element in oldSegTime
%             Variation 2: vector size = 2 + size of oldTime:
%               newTime(1)       = new starting time for data
%               newTime(end)     = new ending time for data
%               newTime(2:end-1) = new timestamp for each corresponding element in orgTime

%% Check input
assert(ismember(numel(newTime)-numel(orgTime), [0 2]), ...
       'Invalid old and new time values. New time values needs to 2 + number of old time values, specifying new start and end times for the time vector');

assert(issorted(orgTime), ...
       'Old time values needs to be in ascending order.');
     
assert(issorted(newTime), ...
       'New time values needs to be in ascending order.');
  
%% Processing

% Special cases
if isempty(ts)
  return;
elseif numel(ts) == 1
  newTS = newTime(1);
  return;
end

% FIXME: orgTime(1) less than ts(1) or orgTime(end) greater than ts(end)

% Align timestamp to new relative scale
if numel(orgTime) == numel(newTime)-2
  orgTime = [ts(1) orgTime(:)' ts(end)];
end

newTS  = ts;
newTS(ts < orgTime(1))   = nan;
newTS(ts > orgTime(end)) = nan;
for jj = 1:numel(orgTime)-1
  ttmask = ts >= orgTime(jj) & ts <= orgTime(jj+1);
  ts_ = ts(ttmask);
  ts_ = (ts_-orgTime(jj)) / (orgTime(jj+1)-orgTime(jj));
  ts_ = ts_ * (newTime(jj+1) - newTime(jj));
  ts_ = ts_ + newTime(jj);
  newTS(ttmask) = ts_;
end



