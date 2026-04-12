function pstep = analyze_powerstepping(data, cfg)
%% Process Power Stepping Population Discharge
%   [pstep, cfg] = analyze_powerstepping(data, cfg)
%
% cfg fields:
%   eegsnip__ms     = [-10 50]
%   eegsmooth__ms   =
%   photomsnip__ms  = 
%   eegbandpass__hz = [5 300]
%   photomlowpass__hz   = 3
%   

VERSION  = 'v5.4, 2024.8.28';

sfields    = fieldnames(data.streams);
cfg.PHOTOM = sfields(startsWith(sfields,{'GC','RC','Isb','IG','IR'}));
cfg.PHSRC  = sfields(startsWith(sfields,["Fi"+digitsPattern+"r","PM01","ADC4"]));
% cfg.powerm    = sfields(startsWith(sfields,{'PM01','ADC4'}));

% Flatten cfg.expcfg from newer version
if isfield(cfg.expcfg,'OptostimInfo')
  expcfg = struct();
  expcfg = sunlab.utils.copyStruct(expcfg, cfg.expcfg.ExpInfo);
  expcfg = sunlab.utils.copyStruct(expcfg, cfg.expcfg.OptostimInfo);
  if isfield(cfg.expcfg,'ChannelLabel')
    expcfg = sunlab.utils.copyStruct(expcfg, cfg.expcfg.ChannelLabel);
  end
  cfg.expcfg = expcfg;
end

% Snippet table
power = round(data.epocs.Pls_.data*10000) / 10000;
pstep = struct();
pstep.pulse__ms = mean(data.epocs.Pls_.offset - data.epocs.Pls_.onset) * 1000;
pstep.sniptable = table(data.epocs.Pls_.onset, power, ...
  'VariableNames', {'onset__s','power__V'});

% Snip data
CHSRC = {};
get_eeg_snips();
get_photom_snips();
get_phsrc_snips();

% Create channel data table
CHSRC = string(CHSRC);
pstep.chtable = table(CHSRC(:), 'VariableNames', {'src'}, 'RowNames', CHSRC(:));

% Summary table
pstep.summary = groupsummary(pstep.sniptable,'power__V',{'mean','std'});
find_snip_peak();

% Powermap calibration
pstep.powermap = @(V) sunlab.powermap.powermap(cfg.expcfg, pstep.pulse__ms, V);
pstep.sniptable.power__mW = pstep.powermap(pstep.sniptable.power__V);    
pstep.summary  .power__mW = pstep.powermap(pstep.summary.power__V);    
pstep.summary = pstep.summary(:,[1 end 2:end-1]);

% Fit response curves
% Estimate seizure threshold (Klorig)
if cfg.est_threshold && height(pstep.summary) > 4 && ~all(isnan(pstep.summary.power__mW))
  fit_resp()
  est_threshold();
end

% Finalize
pstep.cfg = cfg;
pstep.VERSION = VERSION;


%%
  % EEG response
  function get_eeg_snips()
    cfg.fs__hz.eeg      = data.streams.(cfg.EEG).fs;
    cfg.sniprange.eeg   = round(cfg.eegsnip__ms / 1000 * cfg.fs__hz.eeg);
    cfg.sniprange.eeg   = cfg.sniprange.eeg(1):cfg.sniprange.eeg(end);
    cfg.nchan           = size(data.streams.(cfg.EEG).data,1);    
    cfg.smoothspan.eeg  = round(cfg.eegsmooth__ms * cfg.fs__hz.eeg / 1000 / 2);
    cfg.smoothspan.eeg  = 2 * cfg.smoothspan.eeg + 1;
    
    pstep.ts__ms.eeg  = 1000 * cfg.sniprange.eeg / cfg.fs__hz.eeg;
    
    onset_idx = round(data.epocs.Pls_.onset *cfg.fs__hz.eeg);
    [XX,YY] = meshgrid(cfg.sniprange.eeg, onset_idx);
    XY      = XX + YY;
    pstep.sniptable.stim__V = data.streams.Wav1.data(XY);

    pstep.eeg_arorder  = round(cfg.fs__hz.eeg * 0.002);
    pstep.eeg_arcoeffs = struct();
    for ii = 1:cfg.nchan
      CHSRC{end+1} = ['Ch',num2str(ii)]; 
      ch_mean = [CHSRC{end},'_snip__V'];
      eegdat  = data.streams.(cfg.EEG).data(ii,:);
      
      seegdat = smooth(eegdat,cfg.smoothspan.eeg,'sgolay');
      snip    = seegdat(XY);
      pstep.sniptable.(ch_mean) = snip;

      % AR filtered
      arcoeffs = aryule(double(eegdat(1:onset_idx-1)),pstep.eeg_arorder);
      % arcoeffs = aryule(double(eegdat),pstep.eeg_arorder);
      arsnip   = filter(-arcoeffs(2:end),1,eegdat);      
      arsnip   = [eegdat(1:pstep.eeg_arorder), arsnip(pstep.eeg_arorder:end-1)];
      eegdat   = eegdat - arsnip;

      seegdat = smooth(eegdat,cfg.smoothspan.eeg,'sgolay');
      snip    = seegdat(XY);
      pstep.sniptable.(['ar',ch_mean]) = snip;      
      pstep.eeg_arcoeffs.(ch_mean) = arcoeffs;
    end
    
  end

  % Photometry response
  function get_photom_snips()
    if isempty(cfg.PHOTOM), return; end

    cfg.fs__hz.photom    = data.streams.(cfg.PHOTOM{1}).fs;
    cfg.sniprange.photom = round(cfg.photomsnip__ms / 1000 * cfg.fs__hz.photom);
    cfg.sniprange.photom = cfg.sniprange.photom(1):cfg.sniprange.photom(end);
    pstep.ts__ms.photom  = 1000 * cfg.sniprange.photom / cfg.fs__hz.photom;
    
    phonset_idx = round(data.epocs.Pls_.onset *cfg.fs__hz.photom);      
    [XX,YY] = meshgrid(cfg.sniprange.photom, phonset_idx);
    XY      = XX + YY;
    nanmask = XY < 1;
    XY(nanmask) = 1;
    for ii = 1:numel(cfg.PHOTOM)
      CHSRC{end+1} = cfg.PHOTOM{ii}; 
      ch_mean  = [cfg.PHOTOM{ii},'_snip__V'];
      ndata    = numel(data.streams.(cfg.PHOTOM{ii}).data);
      nanmask2 = XY > ndata;
      XY_      = XY;
      XY_(nanmask2) = ndata;
      snip     = data.streams.(cfg.PHOTOM{ii}).data;
%       if isfield(cfg,'photomsmooth__ms')
%         snip = smooth(snip,round(cfg.photomsmooth__ms*data.streams.(cfg.PHOTOM{ii}).fs/1000),'sgolay');
%       end
      snip     = snip(XY_);
      snip(nanmask)  = nan;
      snip(nanmask2) = nan;
      pstep.sniptable.(ch_mean) = snip;
    end  
  end

  % Photo sensor responses
  function get_phsrc_snips()
    if isempty(cfg.PHSRC), return; end

    for ii = 1:numel(cfg.PHSRC)
      cfg.fs__hz.(cfg.PHSRC{ii})    = data.streams.(cfg.PHSRC{ii}).fs;
      cfg.sniprange.(cfg.PHSRC{ii}) = round(cfg.photomsnip__ms / 1000 * cfg.fs__hz.(cfg.PHSRC{ii}));
      cfg.sniprange.(cfg.PHSRC{ii}) = cfg.sniprange.(cfg.PHSRC{ii})(1):cfg.sniprange.(cfg.PHSRC{ii})(end);
      pstep.ts__ms.(cfg.PHSRC{ii})  = 1000 * cfg.sniprange.(cfg.PHSRC{ii}) / cfg.fs__hz.(cfg.PHSRC{ii});

      phonset_idx = round(data.epocs.Pls_.onset *cfg.fs__hz.(cfg.PHSRC{ii}));  
      [XX,YY] = meshgrid(cfg.sniprange.(cfg.PHSRC{ii}), phonset_idx);
      XY      = XX + YY;
      ndat    = size(data.streams.(cfg.PHSRC{ii}).data,2);
      nanmask = XY < 1 | XY > ndat;
      XY(nanmask) = 1;
      for cc = 1:size(data.streams.(cfg.PHSRC{ii}).data,1)
        if size(data.streams.(cfg.PHSRC{ii}).data,1) > 1
          CHSRC{end+1} = [cfg.PHSRC{ii}(1:3),char(cc-1+'a')]; 
        else
          CHSRC{end+1} = cfg.PHSRC{ii};
        end
        ch_mean = [CHSRC{end},'_snip__V'];
        snip = data.streams.(cfg.PHSRC{ii}).data(cc,XY);
        snip(nanmask) = nan;
        pstep.sniptable.(ch_mean) = reshape(snip,size(XY));
      end
    end  
  end

  function find_snip_peak()
    
    ch_mean = pstep.summary.Properties.VariableNames;
    ch_mean = ch_mean(startsWith(ch_mean,'mean_') & contains(ch_mean,'snip'));
    
    ppeak = struct();
    for ii = 1:numel(ch_mean)
      ch = split(ch_mean{ii},'_');
      ch = ch{2};

      % FIXME
      if startsWith(ch,{'Ch','arCh'})
        ts = pstep.ts__ms.eeg;
        scanT = 30;
      elseif ismember(ch, cfg.PHOTOM)
        ts = pstep.ts__ms.photom;
        scanT = 300;
      elseif startsWith(ch,'Fi')
        ts = pstep.ts__ms.([ch(1:3),'r']);
        scanT = 300;
      else
        ts = pstep.ts__ms.(ch);
        scanT = 300;
      end
      ppeak.(ch) = findpk(pstep.summary.(ch_mean{ii}), ts, scanT);      

      maxresp = mean(pstep.summary.(ch_mean{ii}),1);
      maxresp = maxresp(ppeak.(ch).idx);
      snip    = pstep.summary.(ch_mean{ii})(:,ppeak.(ch).halfmax(1):ppeak.(ch).halfmax(2));
      pstep.summary.([ch,'_maxabs__V']) = max(sign(maxresp)*snip,[],2);    
    end    

    % tidy up
    chlist  = fieldnames(ppeak);
    chcells = struct2cell(ppeak);
    chtable = cellfun(@(x) struct2table(x), chcells, 'UniformOutput', false);
    chtable = cat(1, chtable{:});
    chtable.Properties.VariableNames = ...
      cellfun(@(x) ['peak_',x], chtable.Properties.VariableNames, 'UniformOutput', false);    
    chtable.src = string(chlist);
    pstep.chtable = outerjoin(pstep.chtable, chtable, 'Keys', 'src', ...
      'MergeKeys', true, 'Type', 'left');
    pstep.chtable.Properties.RowNames = pstep.chtable.src;
        
  end

  % Response curve fitting
  function fit_resp()
    % FIXME: reliability weighting?

    cfg.fits.maxabs_eeg.ftype = fittype( @(R,x50,n,x) sunlab.eeg.nkrespcurve(x, R, x50, n, 0), 'independent', 'x', 'dependent', 'y' );
    cfg.fits.maxabs_eeg.fopts = fitoptions( 'Method', 'NonlinearLeastSquares' );
    cfg.fits.maxabs_eeg.fopts.Display = 'Off';
    cfg.fits.maxabs_eeg.fopts.Lower   = [  0   0  0];  % R x50 n
    cfg.fits.maxabs_eeg.fopts.Upper   = [Inf Inf 10];  % R x50 n
    cfg.fits.maxabs_eeg.fopts.TolFun  = 1e-8;
    cfg.fits.maxabs_eeg.fopts.Robust  = 'LAR';

    cfg.fits.maxabs_photom.ftype = fittype( @(R,x50,n,base,x) sunlab.eeg.nkrespcurve(x, R, x50, n, base), 'independent', 'x', 'dependent', 'y' );
    cfg.fits.maxabs_photom.fopts = fitoptions( 'Method', 'NonlinearLeastSquares' );
    cfg.fits.maxabs_photom.fopts.Display = 'Off';
    cfg.fits.maxabs_photom.fopts.Lower   = [  0   0  0   0];  % R x50 n base
    cfg.fits.maxabs_photom.fopts.Upper   = [Inf Inf 10 Inf];  % R x50 n
    cfg.fits.maxabs_photom.fopts.Robust  = 'LAR';

    FF = pstep.summary.Properties.VariableNames;
    FF = FF(contains(FF,'_maxabs_'));
    for ff = 1:numel(FF)
      chsrc   = strtok(FF{ff},'_');
      dat     = double(pstep.summary.(FF{ff}));
      datmax  = max(dat);
      dat_    = movmean(dat,3);
      [~,x50] = min(abs(dat_-datmax/2));
      x50     = max(x50,2); % at least index 2
      if startsWith(FF{ff},'Ch')
        fopts = cfg.fits.maxabs_eeg.fopts;
        fopts.Upper(1) = 4*datmax;
        fopts.Upper(2) = pstep.summary.power__V(end);
        fopts.StartPoint = [1.2*datmax pstep.summary.power__V(x50)  est_n(dat,pstep.summary.power__V,x50,datmax)];
        pstep.chtable.fit_maxabsV{chsrc} = fit(pstep.summary.power__V,  dat, cfg.fits.maxabs_eeg.ftype, fopts);
        if cfg.expcfg.MeasuredPower__mW
          fopts.Upper(2) = pstep.summary.power__mW(end);
          fopts.StartPoint = [1.2*datmax pstep.summary.power__mW(x50) est_n(dat,pstep.summary.power__mW,x50,datmax)];
          nanmask = ~isnan(pstep.summary.power__mW);
          pstep.chtable.fit_maxabsW{chsrc} = fit(pstep.summary.power__mW(nanmask), dat(nanmask), cfg.fits.maxabs_eeg.ftype, fopts);
        end
      else
        fopts  = cfg.fits.maxabs_photom.fopts;
        datmin = min(dat);
        fopts.Upper(1) = 4*datmax;
        fopts.Upper(2) = pstep.summary.power__V(end);
        fopts.StartPoint = [1.2*datmax pstep.summary.power__V(x50)  est_n(dat,pstep.summary.power__V,x50,datmax)  datmin];
        pstep.chtable.fit_maxabsV{chsrc} = fit(pstep.summary.power__V,  dat, cfg.fits.maxabs_photom.ftype, fopts);
        if cfg.expcfg.MeasuredPower__mW
          fopts.Upper(2) = pstep.summary.power__mW(end);
          fopts.StartPoint = [1.2*datmax pstep.summary.power__mW(x50) est_n(dat,pstep.summary.power__mW,x50,datmax) datmin];
          nanmask = ~isnan(pstep.summary.power__mW);
          pstep.chtable.fit_maxabsW{chsrc} = fit(pstep.summary.power__mW(nanmask), dat(nanmask), cfg.fits.maxabs_photom.ftype, fopts);
        end
      end
    end
  end

  % Threshold estimate
  function est_threshold()
    
    ts = pstep.ts__ms.eeg;
    cfg.d2rms.span = ts >= cfg.d2rms.win__ms(1) & ts <= cfg.d2rms.win__ms(2);
    [~,cfg.d2rms.sgolayd2] = sgolay(2, cfg.smoothspan.eeg);
    cfg.d2rms.sgolayd2 = cfg.d2rms.sgolayd2(:,3)';

    cfg.fits.d2maxrms.ftype = fittype( 'exp( (A-c) / (1 + exp((a-x)/b)) + c)', 'independent', 'x', 'dependent', 'y' );
    cfg.fits.d2maxrms.fopts = fitoptions( 'Method', 'NonlinearLeastSquares' );
    cfg.fits.d2maxrms.fopts.Display    = 'Off';
    cfg.fits.d2maxrms.fopts.StartPoint = [   2 0.5 0.2    1];  % A a b c
    cfg.fits.d2maxrms.fopts.Lower      = [-Inf   0   0 -Inf];  % A a b c
    cfg.fits.d2maxrms.fopts.Upper      = [ Inf 5.0 Inf  Inf];  % A a b c
    cfg.fits.d2maxrms.fopts.Robust     = 'LAR';

    cfg.fits.PoPD.ftype = fittype( '1 / (1 + exp((a-x)/b))', 'independent', 'x', 'dependent', 'y' );
    cfg.fits.PoPD.fopts = fitoptions( 'Method', 'NonlinearLeastSquares' );
    cfg.fits.PoPD.fopts.Display    = 'Off';
    cfg.fits.PoPD.fopts.StartPoint = [0.5 0.2];
    cfg.fits.PoPD.fopts.Lower      = [  0   0];  % a b 
    cfg.fits.PoPD.fopts.Upper      = [Inf Inf];  % a b
    cfg.fits.PoPD.fopts.Robust     = 'LAR';

    pp = pstep.sniptable.power__V;
    [pgrps, pV] = findgroups(pp);
    pW = pstep.powermap(pV);
    for ii = 1:cfg.nchan
      chstr   = ['Ch',num2str(ii)];
      snipstr = [chstr,'_snip__V'];

      % Use sgolay estimate for 2nd derivative (less noisy)
      snip = pstep.sniptable.(snipstr);
      for jj = 1:height(pstep.sniptable)
        snip(jj,:) = conv(snip(jj,:), cfg.d2rms.sgolayd2, 'same');
      end

      % Calculate rms of 2nd derivative
      d2rms = double(1e6*snip).^2;
      d2rms = movmean(d2rms',cfg.smoothspan.eeg)';
      d2rms = sqrt(d2rms);

      % Max rms of specified window
      maxrms = max(d2rms(:,cfg.d2rms.span),[],2);
      
      % Fit rms curve
      rmsq75    = grouptransform(maxrms, pgrps, @(x) x <= quantile(x,cfg.d2rms.fitquantile));      
      maxrms75  = maxrms(rmsq75);
      pp75      = pp(rmsq75);
      [gg75, mp75] = findgroups(pp75);
      mrms75    = splitapply(@mean,maxrms75,gg75);
      mid       = median(mrms75);
      [~,midx]  = min(abs(mrms75-mid));
      midpp     = mp75(midx);
      pp0       = pp75 == 0;
      w0        = sum(~pp0) / sum(pp0);   % give 1/2 of the total weights to 0

      fopts = cfg.fits.d2maxrms.fopts;
      fopts.StartPoint   = [log(max(maxrms75)) midpp(1) 0.2 1];      
      fopts.Lower(1)     = log(min(maxrms75)); 
      fopts.Upper(1)     = fopts.StartPoint(1) + log(2);
      fopts.Upper(4)     = log(mean(maxrms75));
      fopts.Weights      = ones(size(maxrms75));
      fopts.Weights(pp0) = w0;
      maxrmsfit = fit(pp(rmsq75), maxrms75, cfg.fits.d2maxrms.ftype, fopts);
      thresh  = (maxrmsfit(Inf) - maxrmsfit(0)) * cfg.d2rms.threshfraction;
      thresh  = thresh + maxrmsfit(0);      

      % Fit oPD probability curve
      prms   = splitapply(@(x) mean(x > thresh), maxrms, pgrps);
      prms0  = prms - min(prms);
      prms0  = prms0 / max([prms0; eps]);
      opdfitV = fit(pV, prms0, cfg.fits.PoPD.ftype, cfg.fits.PoPD.fopts);
      nanmask = ~isnan(pW);
      opdfitW = fit(pW(nanmask), prms0(nanmask), cfg.fits.PoPD.ftype, cfg.fits.PoPD.fopts);
      
      % Update output struct
      pstep.sniptable.([chstr,'_d2'])       = snip;
      pstep.sniptable.([chstr,'_d2rms'])    = d2rms;
      pstep.sniptable.([chstr,'_d2maxrms']) = maxrms;      
      pstep.chtable.fit_d2maxrms{chstr}     = maxrmsfit;
      pstep.chtable.fit_popdV{chstr}        = opdfitV;
      pstep.chtable.fit_popdW{chstr}        = opdfitW;
      pstep.chtable.d2maxrms_thresh(chstr)  = thresh;
      pstep.chtable.prob_opd_thresh__V(chstr)  = opdfitV.a;
      pstep.chtable.prob_opd_thresh__mW(chstr) = opdfitW.a;
      stable = table(pV, prms, prms0, 'VariableNames', {'power__V',[chstr,'_prob_opd'],[chstr,'_prob_opd_adj']});
      pstep.summary = outerjoin(pstep.summary, stable, 'Keys', 'power__V', ...
        'MergeKeys', true, 'Type', 'left');
      pstep.hasThresholdAnalysis = true;

     end
  end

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
