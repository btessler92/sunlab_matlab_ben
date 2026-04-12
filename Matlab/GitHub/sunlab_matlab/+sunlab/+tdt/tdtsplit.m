function [thead, tseg] = tdtsplit(blkdir, maxdur, overlap)
%% TDT2MAT.m
%   tseg = tdtsplit(blkdir, maxdur, overlap)
% Identify split points for tdt block data

  MAXDUR__SEC  = 5 * 3600;  
  OVERLAP__SEC = 600;

  if ~exist('maxdur','var')
    maxdur = MAXDUR__SEC;
  end
  
  if ~exist('overlap','var')
    overlap = OVERLAP__SEC;
  end
  
  cfg.blockpath = blkdir;
  [~,cfg.blockname] = fileparts(cfg.blockpath);
  disp(['Processing "',cfg.blockpath,'" ...']);

  % Query length of recording and split into 5-10 hour chunks with 5 min overlaps
  thead = TDTbin2mat(cfg.blockpath, 'HEADERS', 1);
  if isnan(thead.stopTime) || thead.stopTime < thead.startTime
    FF = fieldnames(thead.stores);
    maxts = 0;
    for ff = 1:numel(FF)
      if isfield(thead.stores.(FF{ff}),'ts')
        if thead.stores.(FF{ff}).ts(end) > maxts 
          maxts = thead.stores.(FF{ff}).ts(end);
        end
      end
    end
    thead.stopTime = thead.startTime + maxts;
  end
  
  dur = thead.stopTime - thead.startTime;
  if dur > maxdur
    %split file
    nsplit = ceil(dur / (maxdur*0.8));
    tseg   = zeros(nsplit,2);    
    tseg(:,2) = round((1:nsplit)' * dur / nsplit / 60) * 60;
    tseg(2:end,1) = tseg(1:end-1,2) - overlap; 
  else
    tseg = [0 0];
  end  
  
end