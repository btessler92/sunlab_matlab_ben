function [szlist, cfg, hbpowdb, hbpowdb_unsmoothed] = calculate_pulso_power(pulso, szlist, cfg)

  VERSION = 'v1.1, 2022.7.15';

  fs  = 1000 / median(diff(pulso.pulseT__ms));
  smooth_span = 2*round(cfg.smooth_span__ms / 1000 * fs / 2) + 1;

  % Power profile about onset
  hbpowdb = hilbert(pulso.psnip);
  hbpowdb = abs(hbpowdb).^2;
  hbpowdb = 10*log10(hbpowdb);
  hbpowdb_unsmoothed = hbpowdb;
  hbpowdb = smoothdata(hbpowdb,1,'sgolay',smooth_span);
  
  szpow = struct();
  for ii = 1:height(szlist)
    segmask = pulso.pulseOn__sec >= szlist.EpochStart__sec(ii) - cfg.pre_epoch__sec & ...
              pulso.pulseOn__sec <  szlist.EndTime__sec(ii)    + cfg.post_ictal__sec;    
    segpow  = hbpowdb(:,segmask);
    tt      = pulso.pulseOn__sec(segmask) - szlist.EpochStart__sec(ii);
    
    tstop    = zeros(1,5);
    tstop(1) = -cfg.pre_epoch__sec;
    tstop(2) = 0;
    tstop(3) = szlist.OnsetPatternStart__sec(ii) - szlist.EpochStart__sec(ii);
    tstop(4) = szlist.ParoxysmalStart__sec(ii)   - szlist.EpochStart__sec(ii);
    tstop(5) = szlist.EndTime__sec(ii)           - szlist.EpochStart__sec(ii);
    tstop(6) = tstop(5) + cfg.post_ictal__sec;
    
    % Align timestamp to new relative scale
    tt2 = tt;
    avgpow = cell(1,numel(tstop)-1);
    for jj = 1:numel(tstop)-1
      ttmask = tt >= tstop(jj) & tt < tstop(jj+1);
      tt_ = tt(ttmask);
      tt_ = (tt_-tstop(jj)) / (tstop(jj+1)-tstop(jj));
      tt_ = tt_ * (cfg.segment_tickmark(jj+1) - cfg.segment_tickmark(jj));
      tt_ = tt_ + cfg.segment_tickmark(jj);
      tt2(ttmask) = tt_;
      avgpow{jj} = mean(segpow(:,ttmask),2);
    end
    
    % assign outputs
%     segpow = segpow - avgpow{2};  % subtract power from epoch start to onset pattern start
    szpow.powtable{ii} = timetable(seconds(tt2(:)),segpow','VariableNames',{'Power'});    
    szpow.avgpow{ii}   = timetable(milliseconds(pulso.pulseT__ms'), avgpow{:}, ...
      'VariableNames', {'prestim','preonset','onsetphase','ictal','postictal'});
  end
  
  if ~isempty(szlist)
    szlist.powtable = szpow.powtable(:);
    szlist.avgpower = szpow.avgpow(:);  
  end
  
  % save config
  cfg.pulseT__ms   = pulso.pulseT__ms;
  cfg.pulseOn__sec = pulso.pulseOn__sec;
  cfg.README       = getREADME();  
  szlist.cfg = repmat(cfg,height(szlist),1);


%%
function README = getREADME()

  README.DESCRIPTION  = ['Pulsogram Power Analysis: ',VERSION];
  README.powtable     = 'Pulogram power in timetable format for each seizure [time x pulse power]';
  README.avgpower     = 'Average power for each seizure phase [pulse time x seizure phase]';  

  README.cfg.DESCRIPTION      = 'Configuration settings for seizure pulsogram power analysis';
  README.cfg.smooth_span__ms  = 'Smoothing span along the y-axis for the power pulsogram';
  README.cfg.pre_epoch__sec   = 'Amount of pre-epoch pulsogram to include in analysis (sec)';
  README.cfg.post_ictal__sec  = 'Amount of post-seizure pulsogram to include in anlysis (sec)';
  README.cfg.segment_tickmark = 'Re-scaled x-axis timestamp for each event [pulsogram start, epoch start, onset pattern start, paroxysmal point, seizure end, pulsogram end]';
  README.cfg.pulseT__ms       = 'Pulsogram y-axis timestamp (ms)';
  README.cfg.pulseOn__sec     = 'Pulsogram x-axis timestamp (sec)';

end

end
