function fnames = splitmat(tdtfile)
%% splitmat
%   fnames = splitmat()
%   fnames = splitmat(tdtmatfile)
% Interactivevly split a TDT mat file into 2 halves.

persistent lastdir;

VERSION = 'v1.0 2021.1.10';


%% Preparation
if ~exist('lastdir','var')
  lastdir = '.';
end

% Ask for data path
if ~exist('tdtfile', 'var')
  [tdtfile, blkpath] = uigetfile('*.mat', 'Pick TDT Mat file', lastdir);
  if tdtfile(1) == 0
    disp('siglabgo: Cancelled by user.');
    return;
  end
  lastdir = blkpath;
  tdtfile = fullfile(blkpath, tdtfile);
else
  blkpath = fileparts(tdtfile);
end


%% Interactively find an appropriate split point

disp(['Loading data from "',tdtfile,'" ...']);
tdtdat = load(tdtfile);

FF     = fieldnames(tdtdat.streams);
eegidx = find(cellfun(@(x) startsWith(x,'EEG'), FF),1);
rawidx = find(cellfun(@(x) startsWith(x,'Raw'), FF),1);
if isempty(FF) || (isempty(eegidx) && isempty(rawidx))
  disp('splitmat: Current implementation requires an EEGx or Rawx stream Store');
  return;
end

% Pick EEG over Raw
if ~isempty(eegidx)
  idx = eegidx;
else
  idx = rawidx;
end

% Plot eeg data
n  = numel(tdtdat.streams.(FF{idx}).data(1,:));
tt = (0:n-1) / tdtdat.streams.(FF{idx}).fs;
tt = tt / 60;
splitT = tt(round(n/2));
step   = ceil(n / 2^20);
tmask  = 1:step:n;

f = figure;
subplot(2,1,1);
ax1 = plot(tt(tmask),1e6*tdtdat.streams.(FF{idx}).data(1,tmask));
grid on
title([tdtdat.info.blockname,': Full time line'])
ax2 = subplot(2,1,2);
plot(tt(tmask),1e6*tdtdat.streams.(FF{idx}).data(1,tmask));
grid on
xlim(splitT+[-30 30]);
xlabel('Time (min)');
title('Right click to set split point')

% right-click menu to select split point
cm = uicontextmenu(f);
uimenu(cm,'Text','Split here','MenuSelectedFcn',@setSplitPoint);
set(ax1, 'ContextMenu', cm);
set(ax2, 'ContextMenu', cm);
while ishandle(f)   % wait for user input
  pause(0.1);
end


%% Process split
splitT = splitT * 60;
blkheader = tdtdat.info.blockname(1:end-13);
blkTS     = tdtdat.info.blockname(end-12:end);

% 1st half
splitA  = splitTDT(tdtdat, -Inf, splitT); 
blkname = [blkheader, 'A-', blkTS];
splitA.info.blockname = blkname;
splitA.time_ranges(2) = splitT;

if isfield(splitA.info,'split')
  splitA.info.split = [splitA.info.split,'-A'];
else
  splitA.info.split = 'A';
end

% 2nd half
splitB  = splitTDT(tdtdat, splitT, Inf); 
blkname = [blkheader, 'B-', blkTS];
splitB.info.blockname = blkname;
splitB.time_ranges(1) = splitT;

if isfield(splitB.info,'split')
  splitB.info.split = [splitB.info.split,'-B'];
else
  splitB.info.split = 'B';
end
  
% Save data
fprintf('Saving file "%s.mat", ...\n', splitA.info.blockname);
w = whos('splitA');
if w.bytes / 2^30 >= 2
  save(fullfile(blkpath, splitA.info.blockname), '-v7.3', '-struct', 'splitA');
else
  save(fullfile(blkpath, splitA.info.blockname), '-struct', 'splitA');
end

fprintf('Saving file "%s.mat", ...\n', splitB.info.blockname);
w = whos('splitB');
if w.bytes / 2^30 >= 2
  save(fullfile(blkpath, splitB.info.blockname), '-v7.3', '-struct', 'splitB');
else
  save(fullfile(blkpath, splitB.info.blockname), '-struct', 'splitB');
end

warning('Please delete the original file manually.');


  %% response callback
  function setSplitPoint(~,~)
    pt = get(gca,'CurrentPoint');
    splitT = pt(1);
    close(f);
  end

  function tmat = splitTDT(tmat, t0, t1)
    % epocs
    if ~isempty(tmat.epocs)
      FF = fieldnames(tmat.epocs);
      for ff = 1:numel(FF)
        mask = tmat.epocs.(FF{ff}).onset > t0 & tmat.epocs.(FF{ff}).onset <= t1;
        tmat.epocs.(FF{ff}).onset  = tmat.epocs.(FF{ff}).onset(mask);
        tmat.epocs.(FF{ff}).offset = tmat.epocs.(FF{ff}).offset(mask);
        tmat.epocs.(FF{ff}).data   = tmat.epocs.(FF{ff}).data(mask);
      end
    end
    
    % snips
    if ~isempty(tmat.snips)
      FF = fieldnames(tmat.snips);
      for ff = 1:numel(FF)
        mask = tmat.snips.(FF{ff}).ts > t0 & tmat.snips.(FF{ff}).ts <= t1;
        tmat.snips.(FF{ff}).ts   = tmat.snips.(FF{ff}).ts(mask);
        tmat.snips.(FF{ff}).data = tmat.snips.(FF{ff}).data(:,mask);
      end
    end
    
    % streams
    if ~isempty(tmat.streams)
      FF = fieldnames(tmat.streams);
      for ff = 1:numel(FF)
        ts   = 0:size(tmat.streams.(FF{ff}).data,2)-1;
        ts   = ts / tmat.streams.(FF{ff}).fs;
        mask = ts > t0 & ts <= t1;
        tmat.streams.(FF{ff}).data = tmat.streams.(FF{ff}).data(:,mask);
      end
    end
    
    % scalars
    if ~isempty(tmat.scalars)
      FF = fieldnames(tmat.scalars);
      for ff = 1:numel(FF)
        mask = tmat.scalars.(FF{ff}).ts > t0 & tmat.scalars.(FF{ff}).ts <= t1;
        tmat.scalars.(FF{ff}).ts   = tmat.scalars.(FF{ff}).ts(mask);
        tmat.scalars.(FF{ff}).data = tmat.scalars.(FF{ff}).data(mask);
      end
    end
    
  end


end

