function pstep = analyze_powerstepping(data, cfg)
%% Process Power Stepping Population Discharge
%   [pstep, cfg] = analyze_powerstepping(data, cfg)
%
% cfg fields:
%   sniprange__ms = [-10 50];
%   

VERSION = 'v2.4, 2021.5.25';

cfg.fs__hz    = data.streams.(cfg.EEG).fs;
power         = round(data.epocs.Pls_.data*10000) / 10000;

cfg.sniprange = round(cfg.sniprange__ms / 1000 * cfg.fs__hz);
cfg.sniprange = cfg.sniprange(1):cfg.sniprange(end);
onset_idx     = round(data.epocs.Pls_.onset *cfg.fs__hz);

cfg.nchan     = size(data.streams.(cfg.EEG).data,1);

sfields       = fieldnames(data.streams);
cfg.photom    = sfields(startsWith(sfields,{'GCa','RCa','Isb'}));
cfg.powerm    = sfields(startsWith(sfields,{'PM01','ADC4'}));

% Snippet table
pstep = struct();
pstep.pulse__ms = mean(data.epocs.Pls_.offset - data.epocs.Pls_.onset) * 1000;
pstep.ts__ms    = 1000 * cfg.sniprange / cfg.fs__hz;
pstep.sniptable = table(data.epocs.Pls_.onset, power, ...
  'VariableNames', {'onset__s','power__V'});

[XX,YY] = meshgrid(cfg.sniprange, onset_idx);
XY      = XX + YY;
pstep.sniptable.stim__V = data.streams.Wav1.data(XY);

for ii = 1:cfg.nchan
  chanstr = ['Ch',num2str(ii),'_snip__V'];
  snip = data.streams.(cfg.EEG).data(ii,:);
  snip = snip(XY);
  pstep.sniptable.(chanstr) = snip;
end

% Photometry response
if ~isempty(cfg.photom)
  
  cfg.photofs__hz = data.streams.(cfg.photom{1}).fs;
  
  cfg.phsniprange = round(cfg.phsniprange__ms / 1000 * cfg.photofs__hz);
  cfg.phsniprange = cfg.phsniprange(1):cfg.phsniprange(end);
  phonset_idx     = round(data.epocs.Pls_.onset *cfg.photofs__hz);  
  
  pstep.phts__ms  = 1000 * cfg.phsniprange / cfg.photofs__hz;
  
  [XX,YY] = meshgrid(cfg.phsniprange, phonset_idx);
  XY      = XX + YY;
  nanmask = XY < 1;
  XY(nanmask) = 1;
  for ii = 1:numel(cfg.photom)
    chanstr = [cfg.photom{ii}(1:3),'_snip__V'];
    snip    = data.streams.(cfg.photom{ii}).data(XY);
    snip(nanmask) = nan;
    pstep.sniptable.(chanstr) = snip;
  end  
  
end

% Powermeter response
if ~isempty(cfg.powerm)
  
  cfg.powerfs__hz = data.streams.(cfg.powerm{1}).fs;
  
  cfg.powsniprange = round(cfg.powsniprange__ms / 1000 * cfg.powerfs__hz);
  cfg.powsniprange = cfg.powsniprange(1):cfg.powsniprange(end);
  powonset_idx     = round(data.epocs.Pls_.onset * cfg.powerfs__hz);  
  
  pstep.powts__ms  = 1000 * cfg.powsniprange / cfg.powerfs__hz;
  
  [XX,YY] = meshgrid(cfg.powsniprange, powonset_idx);
  XY      = XX + YY;
  for ii = 1:numel(cfg.powerm)
    chanstr = [cfg.powerm{ii},'_snip__V'];
    snip    = data.streams.(cfg.powerm{ii}).data(XY);
    pstep.sniptable.(chanstr) = snip;
  end  
  
end


% Summary table
pstep.summary = groupsummary(pstep.sniptable,'power__V',{'mean','std'});

for ii = 1:cfg.nchan
  
  chanstr   = ['mean_Ch',num2str(ii),'_snip__V'];
  pstep.peak.(chanstr) = findpk(pstep.summary.(chanstr), pstep.ts__ms, 30);
  
  mean_snip = mean(pstep.summary.(chanstr),1);
  maxresp   = mean_snip(pstep.peak.(chanstr).idx);
  idx       = (pstep.peak.(chanstr).halfmax(1)-1):(pstep.peak.(chanstr).halfmax(2)+1);
  idx       = idx(idx >= 1 & idx <= size(pstep.summary.(chanstr),2));
  snip      = pstep.summary.(chanstr)(:,idx);
  pstep.summary.(['Ch',num2str(ii),'_maxabs__V']) = max(sign(maxresp)*snip,[],2);
end

if ~isempty(cfg.photom)

  photomch  = cellfun(@(x) ['mean_',x(1:3),'_snip__V'], cfg.photom, 'UniformOutput', false);
  mean_photo = pstep.summary(:,photomch);
  mean_photo = varfun(@(x) x - mean(x,1), mean_photo);
  mean_photo = table2cell(mean_photo);
  mean_photo = cat(1, mean_photo{:});  
  pstep.phpeak = findpk(mean_photo, pstep.phts__ms, 300);

  for ii = 1:numel(cfg.photom)
    chanstr   = ['mean_',cfg.photom{ii}(1:3),'_snip__V'];
    maxresp = mean(pstep.summary.(chanstr),1);
    maxresp = maxresp(pstep.phpeak.idx);
    snip    = pstep.summary.(chanstr)(:,pstep.phpeak.halfmax(1):pstep.phpeak.halfmax(2));
    pstep.summary.([cfg.photom{ii}(1:3),'_maxabs__V']) = max(sign(maxresp)*snip,[],2);    
  end    
  
end

if ~isempty(cfg.powerm)

  powch = cellfun(@(x) ['mean_',x,'_snip__V'], cfg.powerm, 'UniformOutput', false);
  mean_power = pstep.summary(:,powch);
  mean_power = varfun(@(x) x - mean(x,1), mean_power);
  mean_power = table2cell(mean_power);
  mean_power = cat(1, mean_power{:});

  pstep.powpeak = findpk(mean_power, pstep.powts__ms, 30);
  
  for ii = 1:numel(cfg.powerm)
    chanstr   = ['mean_',cfg.powerm{ii},'_snip__V'];
    maxresp = mean(pstep.summary.(chanstr),1);
    maxresp = maxresp(pstep.powpeak.idx);
    snip    = pstep.summary.(chanstr)(:,pstep.powpeak.halfmax(1):pstep.powpeak.halfmax(2));
    pstep.summary.([cfg.powerm{ii},'_maxabs__V']) = max(sign(maxresp)*snip,[],2);    
  end    
  
end

%% Powermap
mapfile = sprintf('PowerMap_%s-Drv%d-%dmA.mat', ...
  cfg.expcfg.LightSource, cfg.expcfg.DriverPort, cfg.expcfg.MaxPower__mA);
mappath = fullfile(fileparts(mfilename('fullpath')),'powermaps');
if exist(fullfile(mappath,mapfile),'file')
  fprintf('Loading "%s" ...\n', mapfile);
  pmap    = load(fullfile(mappath,mapfile));
  pow100  = cfg.expcfg.MeasuredPower__mW / (cfg.expcfg.MeasuredPower__percent/100); % FIXME: assuming linear map
  [TT,VV] = meshgrid([2 2:round(pstep.pulse__ms)+1], pstep.summary.power__V);
  Lpower  = mean(pmap.fit(TT,VV), 2) * pow100;
  Lpower(Lpower < 0) = 0;
  pstep.summary.power__mW = Lpower;
else
  pstep.summary.power__mW(:) = NaN;
end
pstep.summary = pstep.summary(:,[1 end 2:end-1]);


%% Response curve fitting

% FIXME: reliability weighting?

cfg.ftype = fittype( @(R,x50,n,x) sunlab.eeg.nkrespcurve(x, R, x50, n, 0), 'independent', 'x', 'dependent', 'y' );
cfg.fopts = fitoptions( 'Method', 'NonlinearLeastSquares' );
cfg.fopts.Display = 'Off';
cfg.fopts.Lower   = [  0   0  0];  % R x50 n
cfg.fopts.Upper   = [Inf Inf 10];  % R x50 n
cfg.fopts.TolFun  = 1e-8;
cfg.fopts.Robust  = 'LAR';

cfg.ftype_photom = fittype( @(R,x50,n,base,x) sunlab.eeg.nkrespcurve(x, R, x50, n, base), 'independent', 'x', 'dependent', 'y' );
cfg.fopts_photom = fitoptions( 'Method', 'NonlinearLeastSquares' );
cfg.fopts_photom.Display = 'Off';
cfg.fopts_photom.Lower   = [  0   0  0   0];  % R x50 n base
cfg.fopts_photom.Upper   = [Inf Inf 10 Inf];  % R x50 n
cfg.fopts_photom.Robust  = 'LAR';

FF = pstep.summary.Properties.VariableNames;
FF = FF(contains(FF,'_maxabs_'));
for ff = 1:numel(FF)
  dat     = double(pstep.summary.(FF{ff}));
  datmax  = max(dat);
  dat_    = movmean(dat,3);
  [~,x50] = min(abs(dat_-datmax/2));
  x50     = max(x50,2); % at least index 2
  if contains(FF{ff},{'GCa','RCa','Isb'})
    fopts  = cfg.fopts_photom;
    datmin = min(dat);
    fopts.Upper(1) = 4*datmax;
    fopts.Upper(2) = pstep.summary.power__V(end);
    fopts.StartPoint = [1.2*datmax pstep.summary.power__V(x50)  est_n(dat,pstep.summary.power__V,x50,datmax)  datmin];
    pstep.respfitV.(FF{ff}) = fit(pstep.summary.power__V,  dat, cfg.ftype_photom, fopts);
    if cfg.expcfg.MeasuredPower__mW
      fopts.Upper(2) = pstep.summary.power__mW(end);
      fopts.StartPoint = [1.2*datmax pstep.summary.power__mW(x50) est_n(dat,pstep.summary.power__mW,x50,datmax) datmin];
      pstep.respfitW.(FF{ff}) = fit(pstep.summary.power__mW, dat, cfg.ftype_photom, fopts);
    end
  else
    fopts = cfg.fopts;
    fopts.Upper(1) = 4*datmax;
    fopts.Upper(2) = pstep.summary.power__V(end);
    fopts.StartPoint = [1.2*datmax pstep.summary.power__V(x50)  est_n(dat,pstep.summary.power__V,x50,datmax)];
    pstep.respfitV.(FF{ff}) = fit(pstep.summary.power__V,  dat, cfg.ftype, fopts);
    if cfg.expcfg.MeasuredPower__mW
      fopts.Upper(2) = pstep.summary.power__mW(end);
      fopts.StartPoint = [1.2*datmax pstep.summary.power__mW(x50) est_n(dat,pstep.summary.power__mW,x50,datmax)];
      pstep.respfitW.(FF{ff}) = fit(pstep.summary.power__mW, dat, cfg.ftype, fopts);
    end
  end
end

%% Finalize

pstep.cfg = cfg;
pstep.VERSION = VERSION;

end

function pk = findpk(dat, ts, maxT)

  pk = struct();
  sd_snip = movmean(dat,3,2);
  sd_snip = std(sd_snip,[],1);
  [maxsd, pk.idx] = max(sd_snip(ts > 0 & ts < maxT));
  pk.idx  = pk.idx + find(ts > 0, 1, 'first') - 1;
  
  base_sd = mean(sd_snip(ts < 0));
  base_sd = min(base_sd, maxsd);
  halfmax = (maxsd-base_sd)/2 + base_sd;
  dhalf   = sd_snip >= halfmax;
  dhalf   = diff(dhalf);  
  uphalf  = find([1 dhalf]==1);
  pk.halfmax(1)  = uphalf(find(uphalf < pk.idx, 1, 'last'));
  
  endhalf = find([dhalf -1]==-1);
  pk.halfmax(2)  = endhalf(find(endhalf >= pk.idx, 1, 'first'));
  pk.t__ms       = ts(pk.idx);
  pk.halfmax__ms = ts(pk.halfmax);

end

function n = est_n(dat, ps, idx50, datmax)
  if idx50 == 1
    dp1 = ps(idx50+1)  - ps(idx50);
    dp2 = ps(idx50+1)  - ps(idx50);
    dy1 = dat(idx50+1) - dat(idx50);
    dy2 = dat(idx50+1) - dat(idx50);
  elseif idx50 == numel(dat)
    dp1 = ps(idx50)    - ps(idx50-1);
    dp2 = ps(idx50)    - ps(idx50-1);
    dy1 = dat(idx50)   - dat(idx50-1);
    dy2 = dat(idx50)   - dat(idx50-1);
  else
    dp1 = ps(idx50)    - ps(idx50-1);
    dp2 = ps(idx50+1)  - ps(idx50);
    dy1 = dat(idx50)   - dat(idx50-1);
    dy2 = dat(idx50+1) - dat(idx50);
  end
  dydp = (dy1/dp1 + dy2/dp2) / 2;
  n    = 4 * ps(idx50) * dydp / datmax;
end
