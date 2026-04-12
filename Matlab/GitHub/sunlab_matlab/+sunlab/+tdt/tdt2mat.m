function [cfg, tdat] = tdt2mat(blkdir, varargin)
%% TDT2MAT.m
%   [cfg, tdat] = sunlab.tdt.tdt2mat(blkdir)
% Process 1 TDT data path

  VERSION = 'v2.4 2021.12.19';

%   % Older Matlab versions may not have readlines()
%   rlfun = which('readlines');
%   if isempty(rlfun)
%     rlfun = @sunlab.utils.readlines;
%   else
%     rlfun = @readlines;
%   end
  
  cfg.blockpath = blkdir;
  [~,cfg.blockname] = fileparts(cfg.blockpath);
  varprop = varargin(1:2:end);
  [has_header, hidx] = ismember('HEADERS',varprop);
  if ~has_header
    disp(['Processing "',cfg.blockpath,'" ...']);
  end

  % Import TDT data
  tdat = TDTbin2mat(cfg.blockpath, varargin{:});
  tdat.DESCRIPTION = 'Data read in from TDTbin2mat()';
  tdat.tdt2mat.VERSION = VERSION;

  % Read experiment and subject info from StoresListing.txt
  storeinfo = [];
  if has_header
    thead = varargin{2*hidx};
    if isfield(thead,'storeinfo')
      storeinfo = thead.storeinfo;
    end
  end
  if isempty(storeinfo)
    storelist = fullfile(cfg.blockpath,'StoresListing.txt');
    storeinfo = sunlab.tdt.readStoresListing(storelist);
  end
  tdat.info.StoreListing = storeinfo.StoreListing;
  tdat.info.Experiment   = storeinfo.Experiment;
  tdat.info.Subject      = storeinfo.Subject;
  
  tdat.info.TEV = dir(fullfile(cfg.blockpath,'*.tev'));
  tdat.info.TEV = tdat.info.TEV(1).name;
  
end