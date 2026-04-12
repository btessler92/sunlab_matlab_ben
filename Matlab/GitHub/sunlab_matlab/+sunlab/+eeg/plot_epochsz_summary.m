function fig = plot_epochsz_summary(figtitle, epochs, cfg)
%% plot_epochsz_summary.m
%   fig = plot_epochsz_summary(figtitle, epochs, cfg)

  import sunlab.eeg.powerDb;

  eegtt = cfg.epochidx(1):cfg.epochidx(2);
  eegtt = eegtt / epochs.EEGfs__hz(1);
  
  histT = cfg.ehistidx(1):cfg.ehistidx(2);
  histT = histT * epochs.HistBinsize__sec(1);
  binsz = epochs.HistBinsize__sec(1);
  
  szEpochs = epochs.hasSeizures;
  nzEpochs = ~epochs.hasSeizures;
  lvfSz    = epochs.hasSeizures & epochs.SeizureType == "LVF";
  hypSz    = epochs.hasSeizures & epochs.SeizureType == "HYP";
  
  eegmax   = 0;
  
  fig = figure;
  tiles = tiledlayout(5,4,'tileSpacing','compact');
  cmap.lines = lines(7);
  cmap.raw   = [0.8 0.8 0.8];
  cmap.eeg   = cmap.lines(1,:);
  cmap.base  = cmap.lines(2,:);
  cmap.ripp  = cmap.lines(3,:);
  cmap.frip  = cmap.lines(6,:);
  cmap.rippo = 0.5 * cmap.ripp;
  cmap.fripo = 0.5 * cmap.frip;
  
  ax = arrayfun(@nexttile, 1:20);
  ax = reshape(ax,4,[])';
  
  % Plot non-seizure epochs
  if height(epochs) <= 15
    grptitle = {['Non-Seizure Epochs ',mat2str(epochs.EpochNumber(nzEpochs)')],'EEG'};
  else
    grptitle = {['Non-Seizure Epochs (n=',num2str(sum(nzEpochs)),')'],'EEG'};
  end
  plotGroup(ax(:,1), grptitle, nzEpochs, true);
    
  % Plot seizure epochs
  if any(szEpochs)  
  
    if height(epochs) <= 15
      grptitle = {['All Seizure Epochs ',mat2str(epochs.EpochNumber(szEpochs)')],'EEG'};
    else
      grptitle = {['All Seizure Epochs (n=',num2str(sum(szEpochs)),')'],'EEG'};
    end    
    plotGroup(ax(:,2), grptitle, szEpochs, false);
    
    % Plot HYP seizures
    if any(hypSz)      
      if height(epochs) <= 15
        grptitle = {['HYP Seizure Epochs ',mat2str(epochs.EpochNumber(hypSz)')],'EEG'};
      else
        grptitle = {['HYP Seizure Epochs (n=',num2str(sum(hypSz)),')'],'EEG'};
      end
      plotGroup(ax(:,3), grptitle, hypSz, false);      
    end
    
    %% LVF seizures
    if any(lvfSz)      
      if height(epochs) <= 15
        grptitle = {['LVF Seizure Epochs ',mat2str(epochs.EpochNumber(lvfSz)')],'EEG'};
      else
        grptitle = {['LVF Seizure Epochs (n=',num2str(sum(lvfSz)),')'],'EEG'};
      end
      plotGroup(ax(:,4), grptitle, lvfSz, false);         
    end    
    
    linkaxes(ax(1,:),'y');
    linkaxes(ax(2,:),'y');
    linkaxes(ax(3,:),'y');
    linkaxes(ax(4,:),'y');
    linkaxes(ax(5,:),'y');
    
    ylim(ax(1,1), 1e6*eegmax * [-1 1]);
   
  end
    
  linkaxes(ax(:),'x');
  xlim(ax(1,1), eegtt([1 end]));
  title(tiles, figtitle);

  pos = get(fig,'Position');
  pos(1) = pos(1) - pos(3);
  pos(3) = 2.5*pos(3);
  pos(2) = pos(2) - pos(4);
  pos(4) = 2*pos(4);
  set(fig,'Position',pos);
  
  
  function plotGroup(axs, grptitle, idx, dolabel)

    axes(axs(1));
    eeg = mean(epochs.EEG.EEG_raw(idx,:),1);
    plot(eegtt, 1e6*eeg, 'Color', cmap.raw, 'LineWidth', 2);
    hold on
    eeg = mean(epochs.EEG.EEG_rmstim(idx,:),1);
    plot(eegtt, 1e6*eeg, 'Color', cmap.eeg);
    title(grptitle)
    if dolabel
      legend('Raw EEG', 'Stim artefact removed','Location','WestOutside');
      ylabel('uV');
    end
    eegmax = max(eegmax,max(abs(eeg)));
    
    axes(axs(2));
    pw.base = mean(epochs.EEG.Power_baseband(idx,:),1);
    pw.base(pw.base==0) = nan;
    plot(eegtt, powerDb(pw.base),'Color',cmap.base,'LineWidth',2);
    hold on
    pw.ripp = mean(epochs.EEG.Power_rippleband(idx,:),1);
    pw.ripp(pw.ripp==0) = nan;
    plot(eegtt, powerDb(pw.ripp),'Color',cmap.ripp,'LineWidth',2);
    pw.frip = mean(epochs.EEG.Power_fripband(idx,:),1);
    pw.frip(pw.frip==0) = nan;
    plot(eegtt, powerDb(pw.frip),'Color',cmap.frip,'LineWidth',2);
    if dolabel
      legend('Baseband (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)',...
        'Location','WestOutside');
      ylabel('dB')
      title('EEG Power');
    end
    
    axes(axs(3));
    pw.hforipp = mean(epochs.EEG.Power_ripple_all(idx,:),1);
    pw.hforipp = pw.hforipp ./ pw.ripp;
    area(eegtt, 100*pw.hforipp, 'FaceColor', cmap.ripp, 'EdgeColor', cmap.ripp, 'LineWidth', 1.5);
    hold on
    pw.hforipp = mean(epochs.EEG.Power_ripple_nono(idx,:),1);
    pw.hforipp = pw.hforipp ./ pw.ripp;
    area(eegtt, 100*pw.hforipp, 'FaceColor', cmap.rippo, 'LineStyle', 'none');

    pw.hfofrip = mean(epochs.EEG.Power_frip_all(idx,:),1);
    pw.hfofrip = pw.hfofrip ./ pw.frip;
    area(eegtt, -100*pw.hfofrip, 'FaceColor', cmap.frip, 'EdgeColor', cmap.frip, 'LineWidth', 1.5);
    pw.hfofrip = mean(epochs.EEG.Power_frip_nono(idx,:),1);
    pw.hfofrip = pw.hfofrip ./ pw.frip;
    area(eegtt, -100*pw.hfofrip, 'FaceColor', cmap.fripo, 'LineStyle', 'none');
    if dolabel
      legend('Ripples','Fast Ripples', 'Ripples (non-overlap)','Fast Ripples  (non-overlap)','Location','WestOutside');
      ylabel('% band power')
      title('HFO Power');
    end
    
    axes(axs(4));
    hc = mean(epochs.HFOhist.ripple_all(idx,:),1);
    bar(histT, hc/binsz, 1.5, 'FaceColor', cmap.ripp, 'LineStyle', 'none');
    hold on
    hc = mean(epochs.HFOhist.ripple_nono(idx,:),1);
    bar(histT, hc/binsz, 'FaceColor', cmap.rippo, 'LineStyle', 'none');

    hc = mean(epochs.HFOhist.frip_all(idx,:),1);
    bar(histT, -hc/binsz, 1.5, 'FaceColor', cmap.frip, 'LineStyle', 'none');
    hc = mean(epochs.HFOhist.frip_nono(idx,:),1);
    bar(histT, -hc/binsz, 'FaceColor', cmap.fripo, 'LineStyle', 'none');
    if dolabel
      legend('Ripples','Fast Ripples', 'Ripples (non-overlap)','Fast Ripples (non-overlap)', 'Location','WestOutside');
      ylabel('evts/s');
      title('HFO Counts');
    end
    
    axes(axs(5));
    son = epochs.SeizureOnset__sec(idx);
    if any(~isnan(son))
      dx  = [0, sort(son)'];
      dy  = (0:sum(idx)) / sum(idx);
      [hy,hx] = hist(son, 0:100);
      area([dx,100],100*[dy,1],'FaceColor',cmap.raw,'LineStyle','none');
      hold on
      hy = hy/sum(idx);
      k  = 0.7 / max(hy);
      bar(hx, k*100*hy, 'EdgeColor', cmap.eeg, 'FaceColor','none');
    else
      hold on
      area(0, nan,'FaceColor',cmap.raw,'LineStyle','none');
      bar(0, nan, 'EdgeColor', cmap.eeg, 'FaceColor','none');      
    end
    if dolabel
      legend('Active seizures','Onset distribution','Location','WestOutside');
      ylabel('% seizures');
      xlabel('epoch time (s)');
      title('Seizure onset');
    end      
  end
  
end