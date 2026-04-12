function [fig, dbtable, datout, cfg] = plot_spectrostack(SZDB, SzIDs, cfg_)
%% Stacked plot of spectrograms of specified seizures
%   fig = plot_spectrostack(SZIDs, SZDB)
%
% Input:
%   SzIDs - string array, or cellstr of seizure IDs.
%   SZDB  - database file or object

cfg = struct();
cfg.interpn    = {'linear'};  % makima is smoother but takes a long time, spline and cubic looks bad
cfg.channels   = [];
cfg.rmcommon   = true;
cfg.spwin__s   = 2; %4/3;
cfg.spovl__pc  = 5/6*100;
cfg.fnorm      = true;
cfg.saveoutput = 0;

if exist('cfg_','var')
  for ff = string(fieldnames(cfg_)'),  cfg.(ff) = cfg_.(ff);  end
end

if isstring(SZDB) || ischar(SZDB)
  SZDB = sunlab.szdb.SunLabExcelDb4(SZDB);
end
DATA = SZDB.grandsztable;

% Filter seizure based on DB
if iscellstr(SzIDs)
  SzIDs = string(SzIDs);
end
SzIDs = intersect(SzIDs,DATA.SeizureID);
DATA  = DATA(SzIDs,:);
DATA  = sortrows(DATA,{'Mouse','ExperimentDate'});


%%
if ~isfield(cfg,'mode')
  cfg.mode = "Ep-VRPQ-EpEnd-SzEnd";
end
switch cfg.mode
  case "Ep-RP-EpEnd-SzEnd"
    cfg.SEG_MARKERS = {'EpochStart__sec', 'DivergentPoint__sec', 'ParoxysmalStartx__sec', 'EpEnd__sec', 'EndTimex__sec', 120};
    cfg.NEW_SEGTIME = [-300 0 150 350 600 800 1000 2000];
    cfg.SEG_LABELS  = {'','Ep','Rb','Px','EpEnd','SzEnd','',''};

  otherwise
  %case "Ep-VRPQ-EpEnd-SzEnd"
    cfg.SEG_MARKERS = {'EpochStart__sec', 'Vpoint__sec', 'DivergentPoint__sec', 'ParoxysmalStartx__sec', 'Qpoint__sec', 'EpEnd__sec', 'EndTimex__sec', 120};
    cfg.NEW_SEGTIME = [-300 0 100 200 300 400 600 800 1000 2000];
    cfg.SEG_LABELS  = {'','Ep','V','Rb','Px','Q','EpEnd','SzEnd','',''};
end

emptycell    = cell(1,14);
emptycell{1} = strings(0);
channel_map  = table(emptycell{1:14},'VariableNames',{'SeizureID','iCA1','cCA1','iDG','cDG','iEC','cEC','iTH','cTH','iMC','cMC','CB','PFC','ivHIPP'});
emptycell(2:5) = {logical([])};
evts_table   = table(emptycell{[1:5, 5+(1:numel(cfg.SEG_MARKERS))]},'VariableNames',["SeizureID","MissingV","MissingQ","AdjustedP","AdjustedEnd",string(cfg.SEG_MARKERS)]);

warning off
for ii = 1:height(DATA)

  fprintf('Loading %s ...\n', DATA.SeizureID(ii));

  szdat = SZDB.loadSeizure(DATA.SeizureID(ii));
  fnames = fieldnames(szdat);

  % Extract EEG
  EEG_FIELDS = fnames(startsWith(fnames,'EEG'));
  EEG_FIELDS = EEG_FIELDS(~contains(EEG_FIELDS,'_'));

  % Combine EEG fields
  eegdat = struct();
  eegdat.data  = cellfun(@(x) szdat.(x).EEG_filt, EEG_FIELDS, 'UniformOutput', false);
  eegdat.data  = cat(1, eegdat.data{:});
  eegdat.fs    = szdat.EEGfs__hz;
  DATA.nEEGChannels(ii) = size(eegdat.data,1);
  
  % Channel map
  chnums    = intersect(cfg.channels,1:numel(EEG_FIELDS));
  CH_FIELDS = "Ch" + chnums;
  chnames   = SZDB.grandsztable{DATA.SeizureID(ii),CH_FIELDS};
  usechnum = chnames == "";
  chnames(usechnum) = CH_FIELDS(usechnum);
  extrach = setdiff(chnames, channel_map.Properties.VariableNames);
  if ~isempty(extrach)
    channel_map{:,extrach} = 0;
  end
  
  [isM,chidx] = ismember(channel_map.Properties.VariableNames(2:end), chnames);
  channel_map.SeizureID(ii) = szdat.SeizureID;
  channel_map{ii,channel_map.Properties.VariableNames(2:end)} = chidx;  

  % Remove common sig
  if cfg.rmcommon
    [cleandat, eegdat.rmstruct] = sunlab.eeg.remove_common_signal(eegdat.data);
    eegdat.data = cleandat;
    eegdat.rmstruct
  end

  % Get spectrogram
  spectro_ = cell(numel(EEG_FIELDS),1);
  for cc = 1:numel(EEG_FIELDS)
    spectro_{cc} = sunlab.eeg.getEEGSpectro(1e6*eegdat.data(cc,:), szdat.EEGfs__hz, cfg);
    spectro_{cc}.spectroP = wiener2(spectro_{cc}.spectroP, [7,3]);
  end
  fmask = spectro_{1}.spectroF < 500;
  spectro.spectroF = spectro_{1}.spectroF(fmask);
  spectro.spectroT = spectro_{1}.spectroT + szdat.EEG_timestamp(1) - szdat.Pulse.onset(1);
  spectro.spectroP = cellfun(@(x) x.spectroP(fmask,:), spectro_, 'UniformOutput',false);
  spectro.spectroP = cat(3, spectro.spectroP{:});
  DATA.nEEGChannels(ii) = numel(EEG_FIELDS);

  % Normalize spectrogram
  if cfg.fnorm
    basemask = spectro.spectroT < -10;
    baseP    = spectro.spectroP(:,basemask,:);
    baseP(baseP < -100) = nan;
    baseS    = median(baseP,2,'omitnan');
    spectro.spectroP = spectro.spectroP - baseS;
  end

  % Set up event timing
  evts_table.SeizureID(ii)    = szdat.SeizureID;

  if ~isfieldT(szdat,'Vpoint__sec') || szdat.Vpoint__sec == 0
    szdat.Vpoint__sec = (szdat.EpochStart__sec+szdat.DivergentPoint__sec) / 2;
    evts_table.MissingV(ii) = true;
  end

  if ~isfieldT(szdat,'Qpoint__sec') || szdat.Qpoint__sec == 0
    szdat.Qpoint__sec = szdat.ParoxysmalStart__sec+5;
    evts_table.MissingQ(ii) = true;
  end

  % Rescaling pulsogram
  szdat.EpEnd__sec            = szdat.EpochStart__sec+szdat.StimDuration__sec+1;
  szdat.ParoxysmalStartx__sec = min(szdat.ParoxysmalStart__sec,szdat.EpEnd__sec-2);
  szdat.EndTimex__sec         = max(szdat.EpEnd__sec+1,szdat.EndTime__sec);  
  evts_table.AdjustedP(ii)    = szdat.ParoxysmalStartx__sec ~= szdat.ParoxysmalStart__sec;
  evts_table.AdjustedEnd(ii)  = szdat.EndTimex__sec ~= szdat.EndTime__sec;

  fieldsegs   = cellfun(@ischar,cfg.SEG_MARKERS);
  numericsegs = cellfun(@isnumeric,cfg.SEG_MARKERS);
  oldSegTime  = zeros(size(cfg.SEG_MARKERS));
  oldSegTime(fieldsegs)   = cellfun(@(x) szdat.(x), cfg.SEG_MARKERS(fieldsegs));
  oldSegTime(fieldsegs)   = oldSegTime(fieldsegs) - szdat.EpochStart__sec;
  oldSegTime(numericsegs) = cell2mat(cfg.SEG_MARKERS(numericsegs));
  evts_table{ii,5+(1:numel(oldSegTime))} = oldSegTime;
  
  % oldSegTime
  try
    sa_spectro          = struct();
    sa_spectro.spectroF = spectro.spectroF;  
    sa_spectro.spectroT = -300:1500;
    sa_spectro.spectroP = permute(spectro.spectroP, [2 1 3 4]); 
    sa_spectro.spectroP = sunlab.eeg.multipoint_scale_align( ...
      sa_spectro.spectroP, spectro.spectroT, oldSegTime, cfg.NEW_SEGTIME, sa_spectro.spectroT, cfg);
    sa_spectro.spectroP = permute(sa_spectro.spectroP, [2 1 3 4]);

  catch E
    fprintf('Unable to process "%s" ...\n', DATA.SeizureID(ii));
    E.getReport()
    [ii oldSegTime]
    continue;
  end

  % Save info
  DATA.spectro{ii}    = spectro;
  DATA.sa_spectro{ii} = sa_spectro;
  DATA.EEGfs__hz(ii)  = szdat.EEGfs__hz;

end
warning on
clear szdat spectro sa_spectro
  
%% Tidy up

% Drop problem seizures
bad = cellfun(@isempty, DATA.spectro);
DATA(bad,:) = [];

% Use common channels
nChan = min(DATA.nEEGChannels(DATA.nEEGChannels~=0));
if isempty(cfg.channels)
  cfg.channels = 1:nChan;
else
  cfg.channels(cfg.channels < 1 | cfg.channels > nChan) = [];
end

% Complete channel mapping
nonemptych = any(channel_map{:,2:end} ~= 0,1);
channel_map = channel_map(:,[true, nonemptych])
for ii = 1:height(DATA)
  chorder = channel_map{ii,2:end};
  emptych = chorder == 0;
  chorder(emptych) = 1;
  DATA.spectro{ii}.spectroP = DATA.spectro{ii}.spectroP(:,:,chorder);
  DATA.spectro{ii}.spectroP(:,:,emptych) = nan;
  DATA.sa_spectro{ii}.spectroP = DATA.sa_spectro{ii}.spectroP(:,:,chorder);
  DATA.sa_spectro{ii}.spectroP(:,:,emptych) = nan;
end
evts_table
dbtable = DATA;


%% Calculate SVD mean and sd

spectro = cellfun(@(x) x.spectroP, DATA.sa_spectro, 'UniformOutput', false);
spectro = cat(4, spectro{:});

pcamean = zeros(size(spectro,1),size(spectro,2),size(spectro,3));
pcasd   = zeros(size(pcamean));
for ii = 1:size(spectro,3)
  dat   = spectro(:,:,ii,:);
  vdat  = var(dat,[],1:2);
  dat   = dat ./ sqrt(vdat);
  sz    = size(dat);
  dat   = reshape(dat, [], size(dat,4));
  [svdU,svdS,svdV] = svd(dat,"econ");
  resid = dat - svdU(:,1) * svdS(1) * svdV(:,1)';
  resid = resid .* sqrt(vdat(:))';
  resid(resid < -100) = nan;

  m_ = svdU(:,1) * svdS(1) * mean(svdV(:,1));
  m_ = m_ * mean(sqrt(vdat));
  pcamean(:,:,ii) = reshape(m_, sz(1:2));
  pcasd(:,:,ii)   = reshape(std(resid,[],2,'omitnan'), sz(1:2));
end
clear svdU m_ resid



%% Plots

CH_LABELS  = channel_map.Properties.VariableNames(2:end);
SEG_TIMES  = cfg.NEW_SEGTIME(2:end-2);
SEG_LABELS = cfg.SEG_LABELS(2:end);

% Plot: Event-aligned Pulsogram

fig = figure;
fig.Position(3) = 1.45*fig.Position(3);

mn  = uimenu(fig,"Text",'Save Output');
mi1 = uimenu(mn, 'Text','Save Averages', 'MenuSelectedFcn', @(~,~) savedata("Averages"));
mi2 = uimenu(mn, 'Text','Save Averages and Spectrograms from All seizures', 'MenuSelectedFcn', @(~,~) savedata("All"));

T = tiledlayout(numel(cfg.channels),numel(cfg.channels)+2,'tileindexing','columnmajor','tilespacing','compact');
title(T,sprintf('Event Aligned Spectrograms (n=%d)',height(DATA)));

yt    = DATA.sa_spectro{1}.spectroF(:)';
xt    = DATA.sa_spectro{1}.spectroT(:)';
ymask = yt <= 180;
xbase = xt <  0;

ax = [];

spectro(spectro < -100) = nan;

% Average spectro for each Channel
dat  = pcamean(ymask,:,:);
base = median(dat(:,xbase,:), [1 2 3],'omitnan');
cl   = quantile(abs(dat(:)-base),0.99) * [-0.65 1] + base;
for ii = 1:numel(CH_LABELS)
  ax(end+1) = nexttile;
  im = dat(:,:,ii);
  % im = wiener2(dat(:,:,ii));
  imagesc(xt, yt(ymask), im, cl);
  xline(SEG_TIMES,'-','Color','k');
  set(gca,'XTick',SEG_TIMES,'XTickLabel',[]);
  axis xy
  if ii == 1
    title('Average Spectro'); %;
  end
  if ii == numel(CH_LABELS)
    ylabel({CH_LABELS{ii},'Pulse time (ms)'});
  else
    ylabel({CH_LABELS{ii},' '});
  end

  xlim([-150 750]);
  colormap(gca,jet)
end
set(gca,'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS);
xlabel('Epoch time -->');

% Pulso SD for each Channel
% dat = std(spectro(ymask,:,:,:),[],4,'omitnan');
dat = pcasd(ymask,:,:);
cl  = quantile(abs(dat(:)),0.997) * [-0.7 1] + eps*[-1 1];
for ii = 1:numel(CH_LABELS)
  ax(end+1) = nexttile;
  im = dat(:,:,ii);
  % im = wiener2(dat(:,:,ii));
  imagesc(xt, yt(ymask), im, cl);
  xline(SEG_TIMES,'-','Color','k');
  set(gca,'XTick',SEG_TIMES,'XTickLabel',[],'YTickLabel',[]);
  axis xy
  if ii == 1
    title('SD'); %sprintf('%s SD',CH_LABELS{ii}));
  end
  xlim([-150 750]);
  colormap(gca,jet)
end
set(gca,'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS);

linkaxes(ax);

% For each Channel
for ii = 1:numel(CH_LABELS)
  nexttile([numel(CH_LABELS) 1])
  dat = spectro(ymask,:,ii,:);
  dat = permute(dat, [1 4 2 3]);
  dat = reshape(dat, [], size(dat,3));
  yy  = yt(ymask)';
  yy  = yy / yy(end) * (1:size(spectro,4)) + 0.5;
  % cl  = quantile(dat(:),[0.1 0.997]);
  % dat = wiener2(dat);
  base = median(dat(:,xbase), [1 2],'omitnan');
  cl   = quantile(abs(dat(:)-base),0.99) * [-0.65 1] + base;   
  imagesc(xt, yy(:), dat, cl);
  xline(SEG_TIMES,':','Color','k');
  yline((1:height(DATA))+0.5,'k')
  set(gca,'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS,'YTick',1:height(DATA));
  axis xy
  title(sprintf('%s All Seizures',CH_LABELS{ii}));
  xlim([-150 750]);
  colormap(gca,jet)  
end
hold on
S = plot((1:height(DATA)),nan(height(DATA)),'k.');

szlist = arrayfun(@(x,y) sprintf('%d: %s',x,y), (1:height(DATA))', DATA.SeizureID, 'UniformOutput', false);
legend(S,flipud(szlist),'Location','NorthEastOutside','interpreter','none');


%% Save output

  function savedata(savemode)

    datout  = struct();
    datout.cfg = cfg;
    datout.channel_map = channel_map;
    datout.evts_table  = evts_table;
    datout.pcamean     = pcamean;
    datout.pcasd       = pcasd;
    datout.yy          = DATA.sa_spectro{1}.spectroF;
    datout.xx          = DATA.sa_spectro{1}.spectroT;
    
    [filename, pathname] = uiputfile('*.mat', 'Select file to save Spectro stack');
    if filename(1) ~= 0
      matfile = fullfile(pathname,filename);
      switch savemode
        case "Averages"
          save(matfile,'-v7.3','-struct','datout')
        case "All"
          datout_full = datout;
          datout_full.pulsostack = pulso;
          save(matfile,'-v7.3','-struct','datout_full')
      end
    end

  end
end
