function fig = plot_pulse_summary(figtitle, ptable, cfg)
%% plot_pulse_summary.m
%   fig = plot_pulse_summary(figtitle, epochs)

  import sunlab.eeg.powerDb;

  eegtt = cfg.pulseidx(1):cfg.pulseidx(2);
  eegtt = eegtt / ptable.EEGfs__hz(1) * 1000;
  
  histBins = cfg.pulserange__ms(1):cfg.pulserange__ms(2);
  rippmask = ~cellfun(@isempty, ptable.HFOlist.ripple);
  fripmask = ~cellfun(@isempty, ptable.HFOlist.frip);

  szEpochs = ptable.inSeizureEpoch;
  nzEpochs = ~ptable.inSeizureEpoch;
  lvfSz    = ptable.inSeizureEpoch & ptable.SeizureType == "LVF";
  hypSz    = ptable.inSeizureEpoch & ptable.SeizureType == "HYP";
  
  fig = figure;
  tiles = tiledlayout(3,4,'tileSpacing','compact');
  cmap.lines = lines(7);
  cmap.raw   = [0.8 0.8 0.8];
  cmap.eeg   = cmap.lines(1,:);
  cmap.base  = cmap.lines(2,:);
  cmap.ripp  = cmap.lines(3,:);
  cmap.frip  = cmap.lines(6,:);
  cmap.rippo = 0.5 * cmap.ripp; %cmap.lines(7,:);
  cmap.fripo = 0.5 * cmap.frip; %fliplr(cmap.lines(7,:));
  
  ax = arrayfun(@nexttile, 1:12);
  ax = reshape(ax,4,[])';
  
  grptitle = {['In Non-Seizure Epochs (n=',num2str(sum(nzEpochs)),')'],'EEG'};
  plotGroup(ax(:,1), grptitle, nzEpochs, true);
    
  if any(szEpochs)

    grptitle = {['In All Seizure Epochs (n=',num2str(sum(szEpochs)),')'],'EEG'};
    plotGroup(ax(:,2), grptitle, szEpochs, false);    

    % in HYP seizures
    if any(hypSz)
      grptitle = {['In HYP Seizure Epochs (n=',num2str(sum(hypSz)),')'],'EEG'};
      plotGroup(ax(:,3), grptitle, hypSz, false);
    end
    
    % in LVF seizures
    if any(lvfSz)      
      grptitle = {['In LVF Seizure Epochs (n=',num2str(sum(lvfSz)),')'],'EEG'};
      plotGroup(ax(:,4), grptitle, lvfSz, false);      
    end
    
    linkaxes(ax(1,:),'y');
    linkaxes(ax(2,:),'y');
    linkaxes(ax(3,:),'y');
  end
  
  linkaxes(ax,'x');
  title(tiles, figtitle);

  pos = get(fig,'Position');
  pos(2) = pos(2) - pos(4);
  pos(3:4) = 2*pos(3:4);
  set(fig,'Position',pos);
  
  function plotGroup(axs, grptitle, grpmask, dolabel)
    
    axes(axs(1));
    eeg = mean(ptable.EEG.EEG_raw(grpmask,:),1);
    plot(eegtt, 1e6*eeg, 'Color', cmap.raw, 'LineWidth', 2);
    hold on
    eeg = mean(ptable.EEG.EEG_rmstim(grpmask,:),1);
    plot(eegtt, 1e6*eeg, 'Color', cmap.eeg, 'LineWidth', 2);
    title(grptitle);
    if dolabel
      legend('Filtered EEG', 'Stim artefact removed','Location','WestOutside');
      ylabel('uV');
    end
    
    axes(axs(2));
    pw = mean(ptable.EEG.Power_baseband(grpmask,:),1);
    pw(pw==0) = nan;
    plot(eegtt, powerDb(pw), 'Color', cmap.base, 'LineWidth', 2);
    hold on
    pw = mean(ptable.EEG.Power_rippleband(grpmask,:),1);
    pw(pw==0) = nan;
    plot(eegtt, powerDb(pw), 'Color', cmap.ripp, 'LineWidth', 2);
    pw = mean(ptable.EEG.Power_fripband(grpmask,:),1);
    pw(pw==0) = nan;
    plot(eegtt, powerDb(pw), 'Color', cmap.frip);
    if dolabel
      legend('Baseband (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)',...
        'Location','WestOutside');
      ylabel('dB')
      title('EEG Power');
    end
    axes(axs(3));
    hcripp = cat(1,ptable.HFOlist.ripple{rippmask&grpmask});
    hcfrip = cat(1,ptable.HFOlist.frip{fripmask&grpmask});
    
    if ~isempty(hcripp)
      hc = hist(1000*hcripp.start__sec, histBins);
      hc = hc / sum(grpmask);
      bar(histBins, hc*1000, 3, 'FaceColor', cmap.ripp, 'LineStyle', 'none');
      hold on
      hc = hist(1000*hcripp.start__sec(~hcripp.overlap), histBins);
      hc = hc / sum(grpmask);
      bar(histBins, hc*1000, 2, 'FaceColor', cmap.rippo, 'LineStyle', 'none');
    else
      hold on
      bar(0, nan, 3, 'FaceColor', cmap.ripp, 'LineStyle', 'none');
      bar(0, nan, 2, 'FaceColor', cmap.rippo, 'LineStyle', 'none');
    end

    if ~isempty(hcfrip)
      hc = hist(1000*hcfrip.start__sec, histBins);
      hc = hc / sum(grpmask);
      bar(histBins, -hc*1000, 3, 'FaceColor', cmap.frip, 'LineStyle', 'none');    
      hc = hist(1000*hcfrip.start__sec(~hcfrip.overlap), histBins);
      hc = hc / sum(grpmask);
      bar(histBins, -hc*1000, 2, 'FaceColor', cmap.fripo, 'LineStyle', 'none');
    else
      bar(0, nan, 3, 'FaceColor', cmap.frip, 'LineStyle', 'none');    
      bar(0, nan, 2, 'FaceColor', cmap.fripo, 'LineStyle', 'none');      
    end
    if dolabel
      legend('Ripples','Fast Ripples', 'Ripples (non-overlap)', 'Fast Ripples (non-overlap)', 'Location','WestOutside');
      xlabel('pulse time (ms)');
      ylabel('evts/s');
      title('HFO Counts (non-overlapping segments)');
    end
    
  end
  
  
end