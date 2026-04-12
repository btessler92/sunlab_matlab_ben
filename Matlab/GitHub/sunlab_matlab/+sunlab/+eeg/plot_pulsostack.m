function [fig, dbtable, datout, cfg] = plot_pulsostack(SZDB, SzIDs, cfg_)
%% Stacked plot of pulsograms of specified seizures
%   fig = plot_pulsostack(SZDB, SzIDs, cfg_)
%
% Input:
%   SzIDs - string array, or cellstr of seizure IDs.
%   SZDB  - database file or object

cfg = struct();
cfg.interpn     = {'linear'};  % makima is smoother but takes a long time, spline and cubic looks bad
cfg.channels    = [];
cfg.rmcommon    = true;
cfg.prestim__ms = 0;
cfg.sniplen__ms = 150;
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

  case "Ep-V2R2PQ-EpEnd-SzEnd"
    cfg.SEG_MARKERS = {'EpochStart__sec', 'Vpoint__sec', 'V2point__sec', 'DivergentPoint__sec', 'D2point__sec', 'ParoxysmalStartx__sec', 'Qpointx__sec', 'EpEnd__sec', 'EndTimex__sec', 120};
    cfg.NEW_SEGTIME = [-300 0 100 200 300 400 500 600 800 1000 1200 2000];
    cfg.SEG_LABELS  = {'','Ep','V','V_2','Rb','R_2','Px','Q','EpEnd','SzEnd','',''};
    
  otherwise
  %case "Ep-VRPQ-EpEnd-SzEnd"
    cfg.SEG_MARKERS = {'EpochStart__sec', 'Vpoint__sec', 'DivergentPoint__sec', 'ParoxysmalStartx__sec', 'Qpointx__sec', 'EpEnd__sec', 'EndTimex__sec', 120};
    cfg.NEW_SEGTIME = [-300 0 100 200 300 400 600 800 1000 2000];
    cfg.SEG_LABELS  = {'','Ep','V','Rb','Px','Q','EpEnd','SzEnd','',''};

end

emptycell    = cell(1,30);
emptycell{1} = strings(0);
channel_map  = table(emptycell{1:14},'VariableNames',{'SeizureID','iCA1','cCA1','iDG','cDG','iEC','cEC','iTH','cTH','iMC','cMC','CB','PFC','ivHIPP'});
emptycell(2:5) = {logical([])};
evts_table   = table(emptycell{[1:8, 8+(1:numel(cfg.SEG_MARKERS))]},'VariableNames',["SeizureID","MissingV","MissingV2","MissingD2","MissingQ","AdjustedP","AdjustedQ","AdjustedEnd",string(cfg.SEG_MARKERS)]);

warning off
for ii = 1:height(DATA)

  fprintf('Loading %s ...\n', DATA.SeizureID(ii));

  szdat  = SZDB.loadSeizure(DATA.SeizureID(ii));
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
    rmcfg = struct();
    ts    = szdat.EEG_timestamp;
    stim  = zeros(size(ts));
    if isfieldT(szdat,'Burst')
      for ss = 1:numel(szdat.Burst.onset)
        stim(ts >= szdat.Burst.onset(ss) & ts <= szdat.Burst.offset(ss)) = 1;
      end    
      rmcfg.SampleWeights = stim + eps;
    end      
    
    [cleandat, eegdat.rmstruct] = sunlab.eeg.remove_common_signal(eegdat.data, rmcfg);
    eegdat.data = cleandat;
    eegdat.rmstruct
  end
  
  % Get pulsogram    
  pulseon = szdat.Pulse.onset - szdat.EEG_timestamp(1);
  pulseon_pre = pulseon - cfg.prestim__ms/1000;
  pulsogram = sunlab.pulso.pulsogram(eegdat,pulseon_pre,cfg.sniplen__ms);
  pulsogram.pulseOn__sec = pulsogram.pulseOn__sec + szdat.EEG_timestamp(1) - szdat.Pulse.onset(1);
  pulsogram.pulseT__ms   = pulsogram.pulseT__ms - cfg.prestim__ms;

  % Set up event timing
  evts_table.SeizureID(ii) = szdat.SeizureID;

  if ~isfieldT(szdat,'Vpoint__sec') || szdat.Vpoint__sec == 0
    szdat.Vpoint__sec = (szdat.EpochStart__sec+szdat.DivergentPoint__sec) / 2;
    evts_table.MissingV(ii) = true;
  end

  if ~isfieldT(szdat,'V2point__sec') || szdat.V2point__sec == 0
    szdat.V2point__sec = (szdat.Vpoint__sec+szdat.DivergentPoint__sec) / 2;
    evts_table.MissingV2(ii) = true;
  end

  if ~isfieldT(szdat,'D2point__sec') || szdat.D2point__sec == 0
    szdat.D2point__sec = (szdat.DivergentPoint__sec+szdat.ParoxysmalStart__sec) / 2;
    evts_table.MissingD2(ii) = true;
  end
  
  if ~isfieldT(szdat,'Qpoint__sec') || szdat.Qpoint__sec == 0
    szdat.Qpoint__sec = szdat.ParoxysmalStart__sec+5;
    evts_table.MissingQ(ii) = true;
  end

  % Rescaling pulsogram
  szdat.EpEnd__sec            = szdat.EpochStart__sec+szdat.StimDuration__sec;
  szdat.ParoxysmalStartx__sec = min(szdat.ParoxysmalStart__sec,szdat.EpEnd__sec-2);
  szdat.Qpointx__sec          = min(szdat.Qpoint__sec,(szdat.ParoxysmalStart__sec+szdat.EpEnd__sec)/2);
  szdat.EndTimex__sec         = max(szdat.EpEnd__sec+2,szdat.EndTime__sec);  
  evts_table.AdjustedP(ii)    = szdat.ParoxysmalStartx__sec ~= szdat.ParoxysmalStart__sec;
  evts_table.AdjustedW(ii)    = szdat.Qpointx__sec  ~= szdat.Qpoint__sec;
  evts_table.AdjustedEnd(ii)  = szdat.EndTimex__sec ~= szdat.EndTime__sec;

  fieldsegs   = cellfun(@ischar,cfg.SEG_MARKERS);
  numericsegs = cellfun(@isnumeric,cfg.SEG_MARKERS);
  oldSegTime  = zeros(size(cfg.SEG_MARKERS));
  oldSegTime(fieldsegs)   = cellfun(@(x) szdat.(x), cfg.SEG_MARKERS(fieldsegs));
  oldSegTime(fieldsegs)   = oldSegTime(fieldsegs) - szdat.EpochStart__sec;
  oldSegTime(numericsegs) = cell2mat(cfg.SEG_MARKERS(numericsegs));
  evts_table{ii,8+(1:numel(oldSegTime))} = oldSegTime;
  
  % oldSegTime
  try
    sa_pulsogram              = struct();
    sa_pulsogram.pulseT__ms   = pulsogram.pulseT__ms;  
    sa_pulsogram.pulseOn__sec = -300:1500;
    sa_pulsogram.psnip        = permute(pulsogram.psnip, [3 1 2 4]); 
    sa_pulsogram.psnip        = sunlab.eeg.multipoint_scale_align( ...
      sa_pulsogram.psnip, pulsogram.pulseOn__sec, oldSegTime, cfg.NEW_SEGTIME, sa_pulsogram.pulseOn__sec, cfg);
    sa_pulsogram.psnip        = permute(sa_pulsogram.psnip, [2 3 1 4]);
  catch E
    fprintf('Unable to process "%s" ...\n', DATA.SeizureID(ii));
    E.getReport()
    ii;
    cfg.SEG_MARKERS
    oldSegTime;
    continue;
  end

  % Save info
  DATA.pulsogram{ii}    = pulsogram;
  DATA.sa_pulsogram{ii} = sa_pulsogram;
  DATA.EEGfs__hz(ii)    = szdat.EEGfs__hz;

end

warning on

%% Tidy up

% Drop problem seizures
bad = cellfun(@isempty, DATA.pulsogram);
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
channel_map = channel_map(:,[true, nonemptych]);
channel_map.Properties.RowNames = channel_map.SeizureID;
for ii = 1:height(DATA)
  chorder = channel_map{DATA.SeizureID(ii),2:end};
  emptych = chorder == 0;
  chorder(emptych) = 1;
  DATA.pulsogram{ii}.psnip = DATA.pulsogram{ii}.psnip(chorder,:,:);
  DATA.pulsogram{ii}.psnip(emptych,:,:) = nan;
  DATA.sa_pulsogram{ii}.psnip = DATA.sa_pulsogram{ii}.psnip(chorder,:,:);
  DATA.sa_pulsogram{ii}.psnip(emptych,:,:) = nan;
end
evts_table
dbtable = DATA;

%% Calculate SVD mean and sd

pulso = cellfun(@(x) x.psnip, DATA.sa_pulsogram, 'UniformOutput', false);
pulso = cat(4, pulso{:});
pulso = 1e6*pulso;
  
pcamean = zeros(size(pulso,1),size(pulso,2),size(pulso,3));
pcasd   = zeros(size(pcamean));
for ii = 1:size(pulso,1)
  dat   = pulso(ii,:,:,:);
  nanmask = squeeze(any(isnan(dat),2:3));
  dat   = dat(:,:,:,~nanmask);
  vdat  = var(dat,[],2:3);
  % vdat  = max(vdat, quantile(vdat(:),0.5));
  dat   = dat ./ sqrt(vdat);
  sz    = size(dat);
  dat   = reshape(dat, [], size(dat,4));
  [svdU,svdS,svdV] = svd(dat,"econ");
  resid = dat - svdU(:,1) * svdS(1) * svdV(:,1)';
  resid = resid .* sqrt(vdat(:))';  

  m_ = svdU(:,1) * svdS(1) * mean(svdV(:,1));
  m_ = m_ * mean(sqrt(vdat));
  pcamean(ii,:,:) = reshape(m_, sz(2:3));
  pcasd(ii,:,:)   = reshape(std(resid,[],2), sz(2:3));
end

%% Plots

CH_LABELS  = channel_map.Properties.VariableNames(2:end);
SEG_TIMES  = cfg.NEW_SEGTIME(2:end-2);
SEG_LABELS = cfg.SEG_LABELS(2:end);

yt    = DATA.sa_pulsogram{1}.pulseT__ms;
xt    = DATA.sa_pulsogram{1}.pulseOn__sec;
ymask = yt <= 80;
climx = xt >= 0 & xt <= 600; 


% Plot: Event-aligned Pulsogram

fig = figure;
fig.Position(3) = 1.45*fig.Position(3);

mn  = uimenu(fig,"Text",'Save Output');
mi1 = uimenu(mn, 'Text','Save Averages', 'MenuSelectedFcn', @(~,~) savedata("Averages"));
mi2 = uimenu(mn, 'Text','Save Averages + Event-Aligned Pulsograms from All seizures', 'MenuSelectedFcn', @(~,~) savedata("Stack"));
mi3 = uimenu(mn, 'Text','Save Averages + Event-Aligned + Raw Pulsograms from All seizures', 'MenuSelectedFcn', @(~,~) savedata("Raw"));

T = tiledlayout(numel(CH_LABELS),numel(CH_LABELS)+2,'tileindexing','columnmajor','tilespacing','compact');
title(T,sprintf('Event Aligned Pulsogram Amplitude (n=%d)',height(DATA)));

ax = [];

% Average pulso for each Channel
% dat  = mean(pulso(:,ymask,:,:),4);
dat  = pcamean(:,ymask,:);
cdat = dat(:,:,climx);
cl   = quantile(abs(cdat(:)),0.95) * [-2 2];
for ii = 1:numel(CH_LABELS)
  ax(end+1) = nexttile;
  imagesc(xt, yt(ymask), squeeze(dat(ii,:,:)), cl);
  xline(SEG_TIMES,'-','Color','k');
  set(gca,'XTick',SEG_TIMES,'XTickLabel',[]);
  axis xy
  if ii == 1
    title('Average Pulso'); %;
  end
  if ii == numel(CH_LABELS)
    ylabel({CH_LABELS{ii},'Pulse time (ms)'});
  else
    ylabel({CH_LABELS{ii},' '});
  end

  xlim([-150 750]);
  colormap(gca,inferno)
end
set(gca,'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS);
xlabel('Epoch time -->');

% Pulso SD for each Channel
% dat  = std(pulso(:,ymask,:,:),[],4);
dat  = pcasd(:,ymask,:);
cdat = dat(:,:,climx);
cl   = quantile(abs(cdat(:)),0.997) * [-1 1];
for ii = 1:numel(CH_LABELS)
  ax(end+1) = nexttile;
  imagesc(xt, yt(ymask), squeeze(dat(ii,:,:)), cl);
  xline(SEG_TIMES,'-','Color','k');
  set(gca,'XTick',SEG_TIMES,'XTickLabel',[],'YTickLabel',[]);
  axis xy
  if ii == 1
    title('SD'); 
  end
  xlim([-150 750]);
  colormap(gca,inferno)
end
set(gca,'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS);

linkaxes(ax);

% For each Channel
for ii = 1:numel(CH_LABELS)
  nexttile([numel(CH_LABELS) 1])
  % dat = abs(pulso(ii,ymask,:,:));
  dat = pulso(ii,ymask,:,:);
  dat = permute(dat, [2 4 3 1]);
  dat = reshape(dat, [], size(dat,3));
  yy  = yt(ymask)';
  yy  = yy / yy(end) * (1:size(pulso,4)) + 0.5;
  % cl  = quantile(dat(:),[0.1 0.997]);
  cdat = dat(:,climx);
  cl   = quantile(abs(cdat(:)),0.95) * [-2 2];    
  imagesc(xt, yy(:), dat, cl);
  xline(SEG_TIMES,':','Color','k');
  yline((1:height(DATA))+0.5,'k')
  set(gca,'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS,'YTick',1:height(DATA));
  axis xy
  title(sprintf('%s All Seizures',CH_LABELS{ii}));
  xlim([-150 750]);
  colormap(gca,inferno)  
end
hold on
S = plot((1:height(DATA)),nan(height(DATA)),'k.');

szlist = arrayfun(@(x,y) sprintf('%d: %s',x,y), (1:height(DATA))', DATA.SeizureID, 'UniformOutput', false);
legend(S,flipud(szlist),'Location','NorthEastOutside','interpreter','none');




%% Save data

  function savedata(savemode)

    datout  = struct();
    datout.cfg = cfg;
    datout.channel_map = channel_map;
    datout.evts_table  = evts_table;
    datout.pcamean     = pcamean;
    datout.pcasd       = pcasd;
    datout.yy          = DATA.sa_pulsogram{1}.pulseT__ms;
    datout.xx          = DATA.sa_pulsogram{1}.pulseOn__sec;
    
    [filename, pathname] = uiputfile('*.mat', 'Select file to save Pulso stack');
    if filename(1) ~= 0
      matfile = fullfile(pathname,filename);
      switch savemode
        case "Averages"
          save(matfile,'-v7.3','-struct','datout')
        case "Stack"
          datout_full = datout;
          datout_full.pulsostack = pulso;
          save(matfile,'-v7.3','-struct','datout_full')
        case "Raw"
          datout_full = datout;
          datout_full.pulsostack = pulso;
          datout_full.pulsos     = DATA.pulsogram;
          save(matfile,'-v7.3','-struct','datout_full')
      end
    end

     msgbox(sprintf('File saved: "%s"', matfile),'Save')
    
  end

end
