function fig = plot_seizures_basesub_summary(figtitle, seizures, cfg)
%% plot_epoch_summary.m
%   fig = plot_seizures_summary(figtitle, seizures, cfg

  eegtt = cfg.seizureTS__sec;
  binsz = seizures.HistBinsize__sec(1);
  histT = cfg.szhistidx * seizures.HistBinsize__sec(1);
  
  matchedSz = ~isnan(seizures.nzEEG.Power_baseband(:,1));
  lvfSz = seizures.SeizureType == "LVF" & matchedSz;
  hypSz = seizures.SeizureType == "HYP" & matchedSz;
  
  eegmax = 0;
  mnz.base = mean(seizures.nzEEG.Power_baseband(:));
  mnz.ripp = mean(seizures.nzEEG.Power_rippleband(:));
  mnz.frip = mean(seizures.nzEEG.Power_fripband(:));
  
  fig = figure;
  tiles = tiledlayout(5,3,'tileSpacing','compact');
  cmap.lines = lines(7);
  cmap.raw   = [0.8 0.8 0.8];
  cmap.eeg   = cmap.lines(1,:);
  cmap.base  = cmap.lines(2,:);
  cmap.ripp  = cmap.lines(3,:);
  cmap.frip  = cmap.lines(6,:);
  cmap.rippo = 0.5 * cmap.ripp; %cmap.lines(7,:);
  cmap.fripo = 0.5 * cmap.frip; %fliplr(cmap.lines(7,:));
  
  ax = arrayfun(@nexttile, 1:15);
  ax = reshape(ax,3,[])';
  
  
  %% All Seizures
  grptitle = {['Time-Matched Non-Seizure Subtracted (n=',num2str(sum(matchedSz)),')'],'EEG'};
  plotGroup(ax(:,1), grptitle, matchedSz, true);
  
  
  %% HYP Seizures
  if any(hypSz)    
    grptitle = {['HYP Seizures (n=',num2str(sum(hypSz)),')'],'EEG'};
    plotGroup(ax(:,2), grptitle, hypSz, false);    
  end
  
  %% LVF Seizures
  if any(lvfSz)    
    grptitle = {['LVF Seizures (n=',num2str(sum(lvfSz)),')'],'EEG'};
    plotGroup(ax(:,3), grptitle, lvfSz, false);
  end
  
  linkaxes(ax(1,:),'y');
  ylim(ax(1,1), 1e6*eegmax* [-1 1]);
  linkaxes(ax(2,:),'y');
  linkaxes(ax(3,:),'y');
  ylim(ax(3,1), [-100 100]);
  linkaxes(ax(4,:),'y');
  linkaxes(ax(:),'x');
  xlim(ax(1,1),[-50 150]);
  title(tiles, figtitle);

  pos = get(fig,'Position');
  pos(1) = pos(1) - pos(3);
  pos(3) = 2.5*pos(3);
  pos(2) = pos(2) - pos(4);
  pos(4) = 2*pos(4);
  set(fig,'Position',pos);
  
  function pdb = powerDb(p)
    pdb = p;
    pdb(pdb < 0.5) = nan;
    pdb = sunlab.eeg.powerDb(pdb);
  end
  
  function plotGroup(axs, grptitle, gmask, dolabel)
        
    axes(axs(1));
    eeg = mean(seizures.EEG.EEG_filt(gmask,:),1);
    plot(eegtt, 1e6*eeg, 'Color', cmap.raw);
    hold on
    eeg = mean(seizures.EEG.EEG_filt_rmstim(gmask,:),1);
    plot(eegtt, 1e6*eeg, 'Color', cmap.eeg);
    title(grptitle);
    if dolabel
      legend('Filtered EEG', 'Stim artefact removed','Location','WestOutside');
      ylabel('uV');
    end
    eegmax = max(eegmax, max(abs(eeg)));

    axes(axs(2));
    pw.base = mean(seizures.EEG.Power_baseband(gmask,:),1);
    pw.base = pw.base - mean(seizures.nzEEG.Power_baseband(gmask,:),1);
    pw.base = pw.base + mnz.base;
    plot(eegtt, powerDb(pw.base), 'Color', cmap.base);
    hold on
    pw.ripp = mean(seizures.EEG.Power_rippleband(gmask,:),1);
    pw.ripp = pw.ripp - mean(seizures.nzEEG.Power_rippleband(gmask,:),1);
    pw.ripp = pw.ripp + mnz.ripp;
    plot(eegtt, powerDb(pw.ripp), 'Color', cmap.ripp);
    pw.frip = mean(seizures.EEG.Power_fripband(gmask,:),1);
    pw.frip = pw.frip - mean(seizures.nzEEG.Power_fripband(gmask,:),1);
    pw.frip = pw.frip + mnz.frip;
    plot(eegtt, powerDb(pw.frip), 'Color', cmap.frip);
    if dolabel
      legend('Baseband (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)',...
        'Location','WestOutside');
      ylabel('\Delta (dB)')
      title('EEG Power');
    end

    axes(axs(3));
    pw.hforipp = mean(seizures.EEG.Power_ripple_all(gmask,:),1);
    pw.hforipp = pw.hforipp - mean(seizures.nzEEG.Power_ripple_all(gmask,:),1);
    pw.hforipp(pw.hforipp < 0) = 0;
    pw.hforipp = pw.hforipp ./ pw.ripp;
    area(eegtt, 100*pw.hforipp, 'FaceColor', cmap.ripp, 'EdgeColor', cmap.ripp, 'LineWidth', 2);
    hold on
    pw.hforipp = mean(seizures.EEG.Power_ripple_nono(gmask,:),1);
    pw.hforipp = pw.hforipp - mean(seizures.nzEEG.Power_ripple_nono(gmask,:),1);
    pw.hforipp(pw.hforipp < 0) = 0;
    pw.hforipp = pw.hforipp ./ pw.ripp;
    area(eegtt, 100*pw.hforipp, 'FaceColor', cmap.rippo, 'LineStyle', 'none');

    pw.hfofrip = mean(seizures.EEG.Power_frip_all(gmask,:),1);
    pw.hfofrip = pw.hfofrip - mean(seizures.nzEEG.Power_frip_all(gmask,:),1);
    pw.hfofrip(pw.hfofrip < 0) = 0;
    pw.hfofrip = pw.hfofrip ./ pw.frip;
    area(eegtt, -100*pw.hfofrip, 'FaceColor', cmap.frip, 'EdgeColor', cmap.frip, 'LineWidth', 2);
    pw.hfofrip = mean(seizures.EEG.Power_frip_nono(gmask,:),1);
    pw.hfofrip = pw.hfofrip - mean(seizures.nzEEG.Power_frip_nono(gmask,:),1);
    pw.hfofrip(pw.hfofrip < 0) = 0;
    pw.hfofrip = pw.hfofrip ./ pw.frip;
    area(eegtt, -100*pw.hfofrip, 'FaceColor', cmap.fripo, 'LineStyle', 'none');

    if dolabel
      legend('Ripples','Fast Ripples', 'Ripples (non-overlap)','Fast Ripples  (non-overlap)','Location','WestOutside');
      ylabel('% band power')
      title('HFO Power');
    end
    
    axes(axs(4));
    hc = mean(seizures.HFOhist.ripple_all(gmask,:),1);
    hc = hc - mean(seizures.nzHFOhist.ripple_all(gmask,:),1);
    hc(hc <0) = 0;
    bar(histT, hc/binsz, 2, 'FaceColor', cmap.ripp, 'EdgeColor', cmap.ripp);
    hold on
    hc = mean(seizures.HFOhist.ripple_nono(gmask,:),1);
    hc = hc - mean(seizures.nzHFOhist.ripple_nono(gmask,:),1);
    hc(hc <0) = 0;
    bar(histT, hc/binsz, 2, 'FaceColor', cmap.rippo, 'LineStyle', 'none');

    hc = mean(seizures.HFOhist.frip_all(gmask,:),1);
    hc = hc - mean(seizures.nzHFOhist.frip_all(gmask,:),1);
    hc(hc <0) = 0;
    bar(histT, -hc/binsz, 1, 'FaceColor', cmap.frip, 'EdgeColor', cmap.frip);
    hc = mean(seizures.HFOhist.frip_nono(gmask,:),1);
    hc = hc - mean(seizures.nzHFOhist.frip_nono(gmask,:),1);
    hc(hc <0) = 0;
    bar(histT, -hc/binsz, 1, 'FaceColor', cmap.fripo, 'LineStyle', 'none');
    if dolabel
      legend('Ripples','Fast Ripples', 'Ripples (non-overlap)','Fast Ripples  (non-overlap)','Location','WestOutside');
      ylabel('\Deltaevts/s');
      title('HFO Counts');
    end
    
    axes(axs(5));
    dur = seizures.Duration__sec(gmask);
    dx  = [0, sort(dur)'];
    dy  = 1 - (0:sum(gmask)) / sum(gmask);
    [hy,hx] = hist(dur, 0:5:200);
    area([-200,dx],100*[1,dy],'FaceColor',cmap.raw,'LineStyle','none');
    hold on
    hy = hy/sum(gmask);
    k = 0.7 / max(hy);
    bar(hx, k*100*hy, 'EdgeColor', cmap.eeg, 'FaceColor','none');
    if dolabel
      legend('Active seizures','Sezure distribution','Location','WestOutside');
      ylabel('% seizures');
      xlabel('seizure time (s)');
      title('Seizure duration');
    end    
  end
  
  
end