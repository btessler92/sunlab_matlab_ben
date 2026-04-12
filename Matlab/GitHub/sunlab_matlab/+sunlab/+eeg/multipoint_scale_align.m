function [sadat, saTS] = multipoint_scale_align(data, orgTS, orgSegTime, newSegTime, newTS, cfg)
%% multipoint_scale_align
%
%   [sadat, saTS] = multipoint_scale_align(data, orgTS, orgSegTime, newSegTime)
%   [sadat, saTS] = multipoint_scale_align(data, orgTS, orgSegTime, newSegTime, newTS)
%   [sadat, saTS] = multipoint_scale_align(data, orgTS, orgSegTime, newSegTime, newTS, cfg)
%
% Align and rescales the input data on the time axes in a multi-segment way.
% interpn() is used to rescale input 'data' along its 1st dimension according
% to the segmentation specified in 'orgSegTime'. The segmentation points will be
% aligned to the new timestamps specified in 'newSegTime'. Output 'sdat' will
% be interpolated at the new timestamp values in 'newTS'.
%
% In additional to specifying the new segmentation timestamps, the first
% and last entries of 'newSegTime' specifies the new start and end times for the
% data. Therefore, the number of values in 'newSegTime' should always be 2 more
% than 'orgSegTime'.
%
% If 'newTS' is left out, new time vector will be calcualted, but original
% data is returned without interpolation.
%
% Input:
%   data       - data matrix, with time of interest in the 1st dimension
%   orgTS      - original timestamp vector with values corresponding to each sample
%                in the 1st dimension of data
%   newTS      - interpolated timestamp vector after multi-point segmentation
%   orgSegTime - vector of segmentation timestamps corresponding to values in 'ts'             
%   newSegTime - vector of new segmentation timestamp values;
%                need to be in ascending order,
%                Variation 1: vector size = size of oldTime,
%                  timestamp for each corresponding element in oldSegTime
%                Variation 2: vector size = 2 + size of oldTime:
%                  newTime(1)       = new starting time for data
%                  newTime(end)     = new ending time for data
%                  newTime(2:end-1) = new timestamp for each corresponding element in oldSegTime
%   cfg        - struct containing additional parameters for smoothing and interpoltation
%     .smoothdata = cell array of input argumments for smoothdata() before interpolation
%                   (step omitted if field is not specified)
%     .interpn    = additional arguments for interpn() (METHOD,EXTRAPVAL).
%     

% Data checks
assert(size(data,1) == numel(orgTS), ...
       '1st dimension of the data needs to map to the original timestamp vector');

if ~exist('cfg','var'), cfg = struct(); end
     
     
%% Reassigned timestamps
orgTS = orgTS(:);
saTS  = sunlab.eeg.multipoint_timewarp(orgTS, orgSegTime, newSegTime);

%% Smooth data
sdat = data;
if isfield(cfg,'smoothdata')
  sdat = smoothdata(sdat, cfg.smoothdata{:}, 'SamplePoints', saTS);
end

% NaNs in saTS for original time points outside the specified output time
nanmask = isnan(saTS);
sdat    = sdat(~nanmask,:,:,:);
saTS    = saTS(~nanmask);


%% Interpolate data
if ~exist('newTS','var')
  sadat = sdat;
  return;
end

if ~isfield(cfg, 'interpn')
  cfg.interpn = {};
end

if isvector(sdat)
  sadat  = interp1(saTS(:), sdat, newTS(:), cfg.interpn{:});
else
  gridin = arrayfun(@(x) 1:x, size(sdat), 'UniformOutput', false);
  sadat  = interpn(saTS(:), gridin{2:end}, sdat, newTS(:), gridin{2:end}, cfg.interpn{:});
end




