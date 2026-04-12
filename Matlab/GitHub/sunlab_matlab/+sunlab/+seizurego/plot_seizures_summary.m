function fig = plot_seizures_summary(figtitle, seizures, cfg)
%% plot_epoch_summary.m
%   fig = plot_seizures_summary(figtitle, seizures, cfg

  import sunlab.eeg.powerDb;

  eegtt = cfg.seizureTS__sec;
  binsz = seizures.HistBinsize__sec(1);
  histT = cfg.szhistidx * seizures.HistBinsize__sec(1);
  
  lvfSz = seizures.SeizureType == "LVF";
  hypSz = seizures.SeizureType == "HYP";
  
  num_nszEpochs = seizures(:,{'EXPID','nzEpochs'});
  num_nszEpochs = sum(num_nszEpochs.nzEpochs);
  
  eegmax = 0;
  
  fig = figure;
  tiles = tiledlayout(5,4,'tileSpacing','compact');
  cmap.lines = lines(7);
  cmap.raw   = [0.8 0.8 0.8];
  cmap.eeg   = cmap.lines(1,:);
  cmap.base  = cmap.lines(2,:);
  cmap.ripp  = cmap.lines(3,:);
  cmap.frip  = cmap.lines(6,:);
  cmap.rippo = 0.5 * cmap.ripp; %cmap.lines(7,:);
  cmap.fripo = 0.5 * cmap.frip; %fliplr(cmap.lines(7,:));
  
  ax = arrayfun(@nexttile, 1:20);
  ax = reshape(ax,4,[])';

  % Non-seizure reference epochs
  grptitle = {['Time Matched non-Seizure Epochs (n=',num2str(num_nszEpochs),')'],'EEG'};
  plotGroup(ax(:,1), grptitle, [seizures(:,'Duration__sec'), seizures.nzEEG, seizures.nzHFOhist], true);
    
  % Seizures  
  grptitle = {['All Seizures (n=',num2str(height(seizures)),')'],'EEG'};
  plotGroup(ax(:,2), grptitle, [seizures(:,'Duration__sec'), seizures.EEG, seizures.HFOhist], false);
  
  
  % HYP Seizures
  if any(hypSz)    
    grptitle = {['HYP Seizures (n=',num2str(sum(hypSz)),')'],'EEG'};
    plotGroup(ax(:,3), grptitle, [seizures(hypSz,'Duration__sec'), seizures.EEG(hypSz,:), seizures.HFOhist(hypSz,:)], false);    
  end
  
  % LVF Seizures
  if any(lvfSz)    
    grptitle = {['LVF Seizures (n=',num2str(sum(lvfSz)),')'],'EEG'};
    plotGroup(ax(:,4), grptitle, [seizures(lvfSz,'Duration__sec'), seizures.EEG(lvfSz,:), seizures.HFOhist(lvfSz,:)], false);   
  end
  
  linkaxes(ax(1,:),'y');
  ylim(ax(1,1),1e6*eegmax * [-1 1]);

  linkaxes(ax(2,:),'y');
  linkaxes(ax(3,:),'y');
  linkaxes(ax(4,:),'y');
  linkaxes(ax(:),'x');
%   xlim(cfg.seizurerange__sec);
  xlim(ax(1,1),[-50 150]);
  title(tiles, figtitle);

  pos = get(fig,'Position');
  pos(1) = pos(1) - pos(3);
  pos(3) = 2.5*pos(3);
  pos(2) = pos(2) - pos(4);
  pos(4) = 2*pos(4);
  set(fig,'Position',pos);
  
  function plotGroup(axs, grptitle, grpsz, dolabel)
    
    axes(axs(1));
    eeg = nanmean(grpsz.EEG_filt,1);
    plot(eegtt, 1e6*eeg, 'Color', cmap.raw);
    hold on
    eeg = nanmean(grpsz.EEG_filt_rmstim,1);
    plot(eegtt, 1e6*eeg, 'Color', cmap.eeg);
    title(grptitle);
    if dolabel
      legend('Filtered EEG', 'Stim artefact removed','Location','WestOutside');
      ylabel('uV');
    end
    eegmax = max(eegmax, max(abs(eeg)));
    
    axes(axs(2));
    pw.base = nanmean(grpsz.Power_baseband,1);
    pw.base(pw.base==0) = nan;
    plot(eegtt, powerDb(pw.base), 'Color', cmap.base);
    hold on
    pw.ripp = nanmean(grpsz.Power_rippleband,1);
    pw.ripp(pw.ripp==0) = nan;
    plot(eegtt, powerDb(pw.ripp), 'Color', cmap.ripp);
    pw.frip = nanmean(grpsz.Power_fripband,1);
    pw.frip(pw.frip==0) = nan;
    plot(eegtt, powerDb(pw.frip), 'Color', cmap.frip);
    if dolabel
      legend('Baseband (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)',...
        'Location','WestOutside');
      ylabel('dB')
      title('EEG Power');
    end
    
    axes(axs(3));
    pw.hforipp = nanmean(grpsz.Power_ripple_all,1);
    pw.hforipp = pw.hforipp ./ pw.ripp;
    area(eegtt, 100*pw.hforipp, 'FaceColor', cmap.ripp, 'EdgeColor', cmap.ripp, 'LineWidth', 1.5);
    hold on
    pw.hforipp = mean(grpsz.Power_ripple_nono,1);
    pw.hforipp = pw.hforipp ./ pw.ripp;
    area(eegtt, 100*pw.hforipp, 'FaceColor', cmap.rippo, 'LineStyle', 'none');

    pw.hfofrip = mean(grpsz.Power_frip_all,1);
    pw.hfofrip = pw.hfofrip ./ pw.frip;
    area(eegtt, -100*pw.hfofrip, 'FaceColor', cmap.frip, 'EdgeColor', cmap.frip, 'LineWidth', 1.5);
    pw.hfofrip = mean(grpsz.Power_frip_nono,1);
    pw.hfofrip = pw.hfofrip ./ pw.frip;
    area(eegtt, -100*pw.hfofrip, 'FaceColor', cmap.fripo, 'LineStyle', 'none');
    if dolabel
      legend('Ripples','Fast Ripples', 'Ripples (non-overlap)','Fast Ripples  (non-overlap)','Location','WestOutside');
      ylabel('% band power')
      title('HFO Power');
    end    
    
    axes(axs(4));
    hc = mean(grpsz.ripple_all,1);
    bar(histT, hc/binsz, 2, 'FaceColor', cmap.ripp, 'LineStyle', 'none');
    hold on
    hc = mean(grpsz.ripple_nono,1);
    bar(histT, hc/binsz, 1, 'FaceColor', cmap.rippo, 'LineStyle', 'none');

    hc = mean(grpsz.frip_all,1);
    bar(histT, -hc/binsz, 2, 'FaceColor', cmap.frip, 'LineStyle', 'none');
    hc = mean(grpsz.frip_nono,1);
    bar(histT, -hc/binsz, 1, 'FaceColor', cmap.fripo, 'LineStyle', 'none');
    if dolabel
      legend('Ripples','Fast Ripples', 'Ripples (non-overlap)','Fast Ripples (non-overlap)', 'Location','WestOutside');
      ylabel('evts/s');
      title('HFO Counts');
    end    
    
    axes(axs(5));
    dur = grpsz.Duration__sec;
    dx  = [0, sort(dur)'];
    dy  = 1 - (0:height(grpsz)) / height(grpsz);
    [hy,hx] = hist(dur, 0:5:200);
    area([-200,dx],100*[1,dy],'FaceColor',cmap.raw,'LineStyle','none');
    hold on
    hy = hy/height(grpsz);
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