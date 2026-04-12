function [fig, dbtable, datout, cfg] = plot_coastlinestack(SZDB, SzIDs, cfg_)
%% Stacked plot of pulsograms of specified seizures
%   fig = plot_coastlinestack(SZDB, SzIDs, cfg_)
%
% Input:
%   SzIDs - string array, or cellstr of seizure IDs.
%   SZDB  - database file or object

cfg = struct();
cfg.interpn     = {'linear'};  % makima is smoother but takes a long time, spline and cubic looks bad
cfg.channels    = [];
cfg.rmcommon    = true;
cfg.divtime__ms = 22;
cfg.saveoutput  = 0;
cfg.method      = "coastline";  % "coastline", "power", "peak-to-peak", "auc"
cfg.choffset    = 1;
if exist('cfg_','var')
  for ff = string(fieldnames(cfg_)'),  cfg.(ff) = cfg_.(ff);  end
end
if isscalar(cfg.divtime__ms)
  cfg.divtime__ms = [0 cfg.divtime__ms 80];
end
cfg.method = string(cfg.method);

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
    [cleandat, eegdat.rmstruct] = sunlab.eeg.remove_common_signal(eegdat.data);
    eegdat.data = cleandat;
    eegdat.rmstruct
  end
  
  % Get pulsogram    
  pulseon = szdat.Pulse.onset - szdat.EEG_timestamp(1);
  pulsogram = sunlab.pulso.pulsogram(eegdat,pulseon,150);
  pulsogram.pulseOn__sec = pulsogram.pulseOn__sec + szdat.EEG_timestamp(1) - szdat.Pulse.onset(1);

  % smooth with 2ms window
  pulsogram.psnip = smoothdata(1e6*pulsogram.psnip,2,'movmean',round(eegdat.fs/500));
  
  switch cfg.method
    case "power"
      ps = permute(pulsogram.psnip,[2 1 3]);
      ps = abs(hilbert(1e6*ps)).^2;
      pulsogram.psnip = permute(ps,[2 1 3]);
      pulsogram.psnip(pulsogram.psnip==0) = eps('single');
      pulsogram.psnip = 10*log10(pulsogram.psnip);

    case "auc"
      ps = permute(pulsogram.psnip,[2 1 3]);
      ps = abs(1e6*ps);
      pulsogram.psnip = permute(ps,[2 1 3]);
      pulsogram.psnip(pulsogram.psnip==0) = eps('single');
      pulsogram.psnip = 20*log10(pulsogram.psnip);
      
    case "coastline"
      pulsogram.psnip = abs(diff(1e6*pulsogram.psnip,1,2));
      pulsogram.psnip(pulsogram.psnip==0) = eps('single');
      pulsogram.psnip = 20*log10(pulsogram.psnip);
      pulsogram.pulseT__ms = (pulsogram.pulseT__ms(1:end-1) +  pulsogram.pulseT__ms(2:end)) / 2;
  end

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
    [ii oldSegTime]
    continue;
  end

  % Save info
  DATA.cpulsogram{ii}    = pulsogram;
  DATA.sa_cpulsogram{ii} = sa_pulsogram;
  DATA.EEGfs__hz(ii)     = szdat.EEGfs__hz;

end

warning on

%% Tidy up

% Drop problem seizures
bad = cellfun(@isempty, DATA.cpulsogram);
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
  DATA.cpulsogram{ii}.psnip = DATA.cpulsogram{ii}.psnip(chorder,:,:);
  DATA.cpulsogram{ii}.psnip(emptych,:,:) = nan;
  DATA.sa_cpulsogram{ii}.psnip = DATA.sa_cpulsogram{ii}.psnip(chorder,:,:);
  DATA.sa_cpulsogram{ii}.psnip(emptych,:,:) = nan;
end
evts_table
dbtable = DATA;


%% Calculate SVD mean and sd

TDIV = cfg.divtime__ms;
ytc  = DATA.sa_cpulsogram{1}.pulseT__ms;
xtc  = DATA.sa_cpulsogram{1}.pulseOn__sec;

% Extract pulsogram from sa_cpulso
cpulso = cellfun(@(x) x.psnip, DATA.sa_cpulsogram, 'UniformOutput', false);
cpulso = cat(4, cpulso{:});

basemask = xtc > 0 & xtc < 10;
tdiv_cpulso = cell(numel(TDIV)-1,1);
tdiv_mean   = cell(numel(TDIV)-1,1);
tdiv_sd     = cell(numel(TDIV)-1,1);
for ii = 1:numel(TDIV)-1

  % Average across time division or individual seizures
  ymask = ytc >= TDIV(ii) & ytc < TDIV(ii+1);

  switch cfg.method
    case "peak-to-peak"
      [cp_min, cp_max] = bounds(cpulso(:,ymask,:,:),2);
      tdiv_cpulso{ii}  = squeeze(cp_max-cp_min);
      tdiv_cpulso{ii}  = 20*log10(tdiv_cpulso{ii});
      
    otherwise % coastline
      tdiv_cpulso{ii} = squeeze(mean(cpulso(:,ymask,:,:),2));
  end  
  tdiv_cpulso{ii} = tdiv_cpulso{ii} - mean(tdiv_cpulso{ii}(:,basemask,:),2);

  if size(tdiv_cpulso{ii},3) == 1
    tdiv_cpulso{ii} = cat(3, tdiv_cpulso{ii}, tdiv_cpulso{ii});
  end
  
  % Average across seizures (using SVD)
  for ch = 1:size(cpulso,1)
    dat = squeeze(tdiv_cpulso{ii}(ch,:,:));
    sz  = size(dat);
    sd  = std(dat,[],1);
    dat = dat ./ sd;
    [svdU,svdS,svdV] = svd(dat,"econ");
    tdiv_mean{ii}(ch,:) = svdU(:,1) * svdS(1) * mean(svdV(:,1)) * mean(sd);

    resid = dat - svdU(:,1) * svdS(1) * svdV(:,1)';
    resid = resid .* sd;  
    tdiv_sd{ii}(ch,:) = std(resid,[],2);
  end

end


%% Plot pulso coastline

CH_LABELS  = channel_map.Properties.VariableNames(2:end);
SEG_TIMES  = cfg.NEW_SEGTIME(2:end-2);
SEG_LABELS = cfg.SEG_LABELS(2:end);
ch_cmap    = tab20(20);

switch cfg.method
  case "power"
    offset  = 1.0;    
    nanmark = -4;

  case "peak-to-peak"
    offset  = 10;
    nanmark = -100;
  
  %case "coastline"
  otherwise
    offset  = 0.5;
    nanmark = -2;   
end  

xpre      = xtc < 0;
sm_cpulso = tdiv_cpulso;
sm_mean   = tdiv_mean;
for ii = 1:numel(tdiv_cpulso)
  sm_cpulso{ii}(:,xpre,:)  = smoothdata(tdiv_cpulso{ii}(:,xpre,:),  2, 'movmean',15);
  sm_mean{ii}  (:,xpre)    = smoothdata(tdiv_mean{ii}  (:,xpre),    2, 'movmean',15);
  sm_cpulso{ii}(:,~xpre,:) = smoothdata(tdiv_cpulso{ii}(:,~xpre,:), 2, 'movmean',15);
  sm_mean{ii}  (:,~xpre)   = smoothdata(tdiv_mean{ii}  (:,~xpre),   2, 'movmean',15);
  sm_cpulso{ii} (sm_cpulso{ii} < nanmark) = nan;  % this is too stringent
end

fig = figure;
fig.Position(3) = 1.45*fig.Position(3);

mn  = uimenu(fig,"Text",'Save Output');
mi1 = uimenu(mn, 'Text','Save Averages', 'MenuSelectedFcn', @(~,~) savedata("Averages"));
mi2 = uimenu(mn, 'Text','Save Averages and Time Series from All seizures', 'MenuSelectedFcn', @(~,~) savedata("All"));

T = tiledlayout(numel(sm_cpulso),2+numel(CH_LABELS),'tileindexing','rowmajor','tilespacing','compact');
title(T,sprintf('%s Summary (n=%d)', upper(cfg.method), height(DATA)));

xpre  = xtc <= 0;
xpost = xtc > 0;
nChan  = numel(CH_LABELS);

ch_offset = offset*(0:nChan-1)' * cfg.choffset;
sz_offset = offset*(0:size(cpulso,4)-1);

for ii = 1: numel(sm_cpulso)

  % Average coastline
  ax = nexttile([1 2]);
  hold on  
  plot(xtc(xpre),  sm_mean{ii}(:,xpre)  + ch_offset);
  plot(xtc(xpost), sm_mean{ii}(:,xpost) + ch_offset,'LineWidth',2);
  ax.Children = flipud(ax.Children);
  xline(SEG_TIMES,':','Color',[0.5 0.5 0.5]);
  yline(ch_offset,':','Color',[0.5 0.5 0.5]);
  set(gca,'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS,'YTick',ch_offset,'YTickLabel',CH_LABELS);
  colororder(gca,[ch_cmap(1:nChan,:);ch_cmap(1:nChan,:)]);
  title(sprintf('Average (%.fms <= y < %.fms)', TDIV(ii), TDIV(ii+1)));
  ylabel('dB');
  % legend(fliplr(CH_LABELS),'Location','NorthWestOutside');
  xlim([-150 750]);
  
  % Individual channels
  ax = [];
  for ch = 1:nChan
    ax(ch) = nexttile;
    cdat_ = squeeze(sm_cpulso{ii}(ch,:,:)) + sz_offset;
    pl = plot(xtc, cdat_);
    set(gca,'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS,'YTick',sz_offset,'YTickLabel',[],'XGrid','on');
    colororder(gca,copper(size(cdat_,2)));
    title(CH_LABELS{ch});  
    xlim([-150 750])
  end
  linkaxes(ax);

  % Legend of all seizures
  if ii == 1
    legend(flipud(pl),flipud(DATA.SeizureID),'Location','NorthEastOutside','interpreter','none');
  end
  
end


%% Save output

  function savedata(savemode)

    datout  = struct();
    datout.cfg = cfg;
    datout.channel_map = channel_map;
    datout.evts_table  = evts_table;
    datout.tdiv_cpulso = tdiv_cpulso;
    datout.tdiv_mean   = tdiv_mean;
    datout.tdiv_sd     = tdiv_sd;
    datout.yy          = DATA.sa_cpulsogram{1}.pulseT__ms;
    datout.xx          = DATA.sa_cpulsogram{1}.pulseOn__sec;
    
    [filename, pathname] = uiputfile('*.mat', 'Select file to save Time Series stack');
    if filename(1) ~= 0
      matfile = fullfile(pathname,filename);
      switch savemode
        case "Averages"
          save(matfile,'-v7.3','-struct','datout')
        case "All"
          datout_full = datout;
          datout_full.cpulsostack = cpulso;
          save(matfile,'-v7.3','-struct','datout_full')
      end
    end

  end

end
