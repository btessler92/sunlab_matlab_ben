function [szlist, cfg] = align_spectro(spectro, szlist, cfg)

  VERSION = 'v1.1, 2022.7.15';

% %   fs  = 1000 / median(diff(pulso.pulseT__ms));
% %   smooth_span = 2*round(cfg.smooth_span__ms / 1000 * fs / 2) + 1;
% % 
% %   % Power profile about onset
% %   hbpowdb = hilbert(pulso.psnip);
% %   hbpowdb = abs(hbpowdb).^2;
% %   hbpowdb = 10*log10(hbpowdb);
% %   hbpowdb_unsmoothed = hbpowdb;
% %   hbpowdb = smoothdata(hbpowdb,1,'sgolay',smooth_span);
  
  szspect = struct();
  fmask   = spectro.spectroF <= cfg.maxfreq__hz;
  for ii = 1:height(szlist)
    
    if cfg.mode == "epoch"
      % epoch based segmentation
      tstop    = zeros(1,5);
      tstop(1) = -cfg.pre_epoch__sec;
      tstop(2) = 0;
      tstop(3) = min(30-0.1, szlist.ParoxysmalStart__sec(ii) - szlist.EpochStart__sec(ii));
      tstop(4) = 30;
      tstop(5) = tstop(4) + cfg.post_ictal__sec;
      segnames = {'prestim','preictal','ictal','poststim'};
    else
      % seizure-bsed segmentation
      tstop    = zeros(1,6);
      tstop(1) = -cfg.pre_epoch__sec;
      tstop(2) = 0;
      tstop(3) = szlist.OnsetPatternStart__sec(ii) - szlist.EpochStart__sec(ii);
      tstop(4) = szlist.ParoxysmalStart__sec(ii)   - szlist.EpochStart__sec(ii);
      tstop(5) = szlist.EndTime__sec(ii)           - szlist.EpochStart__sec(ii);
      tstop(6) = tstop(5) + cfg.post_ictal__sec;
      segnames = {'prestim','preonset','onsetphase','ictal','postictal'};
    end    
    
    segmask  = spectro.spectroT >= szlist.EpochStart__sec(ii) + tstop(1) & ...
               spectro.spectroT <  szlist.EpochStart__sec(ii) + tstop(end);
    segspect = spectro.spectroP(fmask,segmask);
    tt       = spectro.spectroT(segmask) - szlist.EpochStart__sec(ii);
    
    % Align timestamp to new relative scale
    tt2 = tt;
    avgspect = cell(1,numel(tstop)-1);
    for jj = 1:numel(tstop)-1
      ttmask = tt >= tstop(jj) & tt < tstop(jj+1);
      tt_ = tt(ttmask);
      tt_ = (tt_-tstop(jj)) / (tstop(jj+1)-tstop(jj));
      tt_ = tt_ * (cfg.segment_tickmark(jj+1) - cfg.segment_tickmark(jj));
      tt_ = tt_ + cfg.segment_tickmark(jj);
      tt2(ttmask) = tt_;
      avgspect{jj} = mean(segspect(:,ttmask),2);
    end
    
    % assign outputs
    szspect.spectable{ii} = timetable(seconds(tt2(:)),segspect','VariableNames',{'Spectrogram'});    
    szspect.avgspect{ii}  = timetable(seconds(spectro.spectroF(fmask)), avgspect{:}, ...
      'VariableNames', segnames);
  end
  
  if ~isempty(szlist)
    szlist.spectable = szspect.spectable(:);
    szlist.avgspect  = szspect.avgspect(:);  
  end
  
  % save config
  cfg.spectroF  = spectro.spectroF(fmask);
  cfg.spectroT  = spectro.spectroT;
  cfg.README    = getREADME();  
  szlist.spcfg = repmat(cfg,height(szlist),1);


%%
function README = getREADME()

  README.DESCRIPTION  = ['Event Aligned Spectrogram: ',VERSION];
  README.spectable    = 'Spectrogram in timetable format for each seizure [time x spectro strip]';
  README.avgspect     = 'Average spectrogram for each seizure phase [spectro strip x seizure phase]';  

  README.cfg.DESCRIPTION      = 'Configuration settings for time-aligned spectrogram';
  README.cfg.maxfreq__hz      = 'Maximum frequency information to keep';
  README.cfg.pre_epoch__sec   = 'Amount of pre-epoch spectrogram to include in analysis (sec)';
  README.cfg.post_ictal__sec  = 'Amount of post-seizure spectrogram to include in anlysis (sec)';
  README.cfg.segment_tickmark = 'Re-scaled x-axis timestamp for each event [spectrogram start, epoch start, onset pattern start, paroxysmal point, seizure end, spectrogram end]';
  README.cfg.spectroF         = 'Spectrogram y-axis frequencies (Hz)';
  README.cfg.spectroT         = 'Spectrogram x-axis timestamp (sec)';

end

end
