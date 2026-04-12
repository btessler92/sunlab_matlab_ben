function [cfg, tdat] = tdt2mat(blkdir, varargin)
%% TDT2MAT.m
%   [cfg, tdat] = sunlab.tdt.tdt2mat(blkdir)
% Process 1 TDT data path

  VERSION = 'v3.0 2021.4.12';
  MAXDUR__SEC  = 10 * 3600;  
  OVERLAP__SEC = 300;

  % Older Matlab versions may not have readlines()
  rlfun = which('readlines');
  if isempty(rlfun)
    rlfun = @sunlab.utils.readlines;
  else
    rlfun = @readlines;
  end
  
  cfg.blockpath = blkdir;
  [~,cfg.blockname] = fileparts(cfg.blockpath);
  disp(['Processing "',cfg.blockpath,'" ...']);

  % Query length of recording and split into 5-10 hour chunks with 5 min overlaps
  thead = TDTbin2mat(cfg.blockpath, 'HEADERS', 1);
  dur   = thead.stopTime - thead.startTime;
  if dur > MAXDUR__SEC
    %split file
    nsplit = ceil(dur / (MAXDUR__SEC*0.8));
    tseg   = zeros(nsplit,2);    
    tseg(:,2) = (1:nsplit)' * dur / nsplit;
    tseg(2:end,1) = tseg(1:end-1,2) - OVERLAP__SEC; 
  else
    tseg = [0 0];
  end
  
  storelist = fullfile(cfg.blockpath,'StoresListing.txt');
  if exist(storelist,'file') && numel(storelist) >= 2
    StoreListing = rlfun(storelist);
  else
    StoreListing = [];
  end    
  
  tdat = cell(size(tseg,1),1);
  for tt = 1:size(tseg,1)
    tdat{tt} = read1seg(tseg(tt,:));
    tdat{tt}.info.blockname = [tdat{tt}.info.blockname,char('a'+(tt-1))];
    
% % %     % update time info
% % %     starttime = datetime( ...
% % %       [tdat{tt}.info.date, ' ', tdat{tt}.info.utcStartTime], ...
% % %       'InputFormat', 'yyyy-MMM-dd HH:mm:ss');    
% % %     starttime = starttime + seconds(tseg(tt,1));
% % %     endtime   = starttime + seconds(tseg(tt,2));
% % %     tdat{tt}.info.date         = datestr(starttime,'yyyy-MMM-dd');
% % %     tdat{tt}.info.utcStartTime = datestr(starttime,'HH:mm:ss');
% % %     tdat{tt}.info.utcStopTime  = datestr(endtime,  'HH:mm:ss');
% % %     tdat{tt}.info.duration     = datestr(endtime-starttime, 'dd:HH:mm:ss');    
  end
  
%   % Import TDT data
%   tdat = TDTbin2mat(cfg.blockpath, varargin{:});
%   tdat.DESCRIPTION = 'Data read in from TDTbin2mat()';
%   tdat.tdt2mat.VERSION = VERSION;
% 
%   % Read experiment and subject info from StoresListing.txt
%   storelist = fullfile(cfg.blockpath,'StoresListing.txt');
%   if exist(storelist,'file') && numel(storelist) >= 2
%     tdat.info.StoreListing = rlfun(storelist);
%     if numel(tdat.info.StoreListing) >= 2
%       tdat.info.Experiment = sscanf(tdat.info.StoreListing{1},'Experiment: %s');
%       tdat.info.Subject    = sscanf(tdat.info.StoreListing{2},'Subject: %s');
%     end
%   else
%     tdat.info.StoreListing = {};
%     tdat.info.Experiment   = [];
%     tdat.info.Subject      = [];
%   end
% 
%   tdat.info.TEV = dir(fullfile(cfg.blockpath,'*.tev'));
%   tdat.info.TEV = tdat.info.TEV(1).name;
  
  function tdat_ = read1seg(tseg_)

    % Import TDT data
    tdat_ = TDTbin2mat(cfg.blockpath, 'HEADERS', thead, 'T1', tseg_(1), 'T2', tseg_(2), varargin{:});
    tdat_.DESCRIPTION = 'Data read in from TDTbin2mat()';
    tdat_.tdt2mat.VERSION = VERSION;

    % Read experiment and subject info from StoresListing.txt
    if ~isempty(StoreListing)
      tdat_.info.StoreListing = StoreListing;
      if numel(tdat_.info.StoreListing) >= 2
        tdat_.info.Experiment = sscanf(tdat_.info.StoreListing{1},'Experiment: %s');
        tdat_.info.Subject    = sscanf(tdat_.info.StoreListing{2},'Subject: %s');
      end
    else
      tdat_.info.StoreListing = {};
      tdat_.info.Experiment   = [];
      tdat_.info.Subject      = [];
    end

    tdat_.info.TEV = dir(fullfile(cfg.blockpath,'*.tev'));
    tdat_.info.TEV = tdat_.info.TEV(1).name;
  end
  
end