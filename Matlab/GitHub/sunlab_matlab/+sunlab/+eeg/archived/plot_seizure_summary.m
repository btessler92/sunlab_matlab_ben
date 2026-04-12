function fig = plot_seizures_summary(figtitle, epochs)
%% plot_epoch_summary.m
%   fig = plot_epoch_summary(figtitle, epochs)

  import sunlab.eeg.powerDb;

  eegtt = epochs.cfg.seizureidx(1):epochs.cfg.seizureidx(2);
  eegtt = eegtt / epochs.sztable.EEGfs__hz(1);
  
  histT = epochs.cfg.szhistidx(1):epochs.cfg.szhistidx(2);
  histT = histT * epochs.sztable.HistBinsize__sec(1);
  
  fig = figure;
  tiles = tiledlayout(6,2,'tileSpacing','compact');
  
  ax = [];
  
  ax(1,1) = nexttile(1);
  eeg = mean(epochs.sztable.nzEEG_filt,1);
  plot(eegtt, 1e6*eeg);
  hold on
  eeg = mean(epochs.sztable.nzEEG_filt_rmstim,1);
  plot(eegtt, 1e6*eeg);
  legend('Filtered EEG', 'Stim artefact removed','Location','WestOutside');
  ylabel('uV');
  title({['Non-Seizure Epochs (n=',num2str(numel(epochs.cfg.nonSeizureEpochs)),')'],'EEG'});
  
  ax(2,1) = nexttile(3);
  pw = mean(epochs.sztable.nzPower_baseband,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
  hold on
  pw = mean(epochs.sztable.nzPower_rippleband,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
  pw = mean(epochs.sztable.nzPower_fripband,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
  legend('Baseband (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)',...
    'Location','WestOutside');
  ylabel('dB')
  title('EEG Power');
  
  ax(3,1) = nexttile(5);
  pw = mean(epochs.sztable.nzPower_ripple_all,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'Color', [0.6 0.6 1], 'LineWidth', 2);
  hold on
  pw = mean(epochs.sztable.nzPower_frip_all,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'Color', [1 0.6 0.6], 'LineWidth', 2);
  legend('Ripples ','Fast Ripples', 'Location','WestOutside');
  ylabel('dB')
  title('HFO Power (all segments)');
  
  ax(4,1) = nexttile(7);
  pw = mean(epochs.sztable.nzPower_ripple_nono,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'b');
  hold on
  pw = mean(epochs.sztable.nzPower_frip_nono,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw),'r');
  legend('Ripples ','Fast Ripples', 'Location','WestOutside');
  ylabel('dB')
  title('HFO Power (non-overlapping segments)');
  
  ax(5,1) = nexttile(9);
  hc = mean(epochs.sztable.nzHFOhist_ripple_all,1);
  plot(histT, hc, 'Color', [0.6 0.6 1], 'LineWidth', 2);
  hold on
  hc = mean(epochs.sztable.nzHFOhist_frip_all,1);
  plot(histT, hc, 'Color', [1 0.6 0.6], 'LineWidth', 2);
  legend('Ripples ','Fast Ripples', 'Location','WestOutside');
  ylabel('evts/bin');
  title('HFO Counts (all segments)');
  
  ax(6,1) = nexttile(11);
  hc = mean(epochs.sztable.nzHFOhist_ripple_nono,1);
  plot(histT, hc, 'b');
  hold on
  hc = mean(epochs.sztable.nzHFOhist_frip_nono,1);
  plot(histT, hc,'r');
  legend('Ripples ','Fast Ripples', 'Location','WestOutside');
  xlabel('epoch time (s)');
  ylabel('evts/bin');
  title('HFO Counts (non-overlapping segments)');
  
  ax(1,2) = nexttile(2);
  eeg = mean(epochs.sztable.EEG_filt,1);
  plot(eegtt, 1e6*eeg);
  hold on
  eeg = mean(epochs.sztable.EEG_filt_rmstim,1);
  plot(eegtt, 1e6*eeg);
%   legend('Filtered EEG', 'Stim artefact removed','Location','WestOutside');
%   ylabel('uV');
  title({['Seizure Epochs (n=',num2str(height(epochs.sztable)),')'],'EEG'});
  
  ax(2,2) = nexttile(4);
  pw = mean(epochs.sztable.Power_baseband,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
  hold on
  pw = mean(epochs.sztable.Power_rippleband,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
  pw = mean(epochs.sztable.Power_fripband,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
%   legend('Baseband (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)',...
%     'Location','WestOutside');
%   ylabel('dB')
%   title('EEG Power');
  
  ax(3,2) = nexttile(6);
  pw = mean(epochs.sztable.Power_ripple_all,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'Color', [0.6 0.6 1], 'LineWidth', 2);
  hold on
  pw = mean(epochs.sztable.Power_frip_all,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'Color', [1 0.6 0.6], 'LineWidth', 2);
%   legend('Ripples ','Fast Ripples', 'Location','WestOutside');
%   ylabel('dB')
%   title('HFO Power (all segments)');
  
  ax(4,2) = nexttile(8);
  pw = mean(epochs.sztable.Power_ripple_nono,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'b');
  hold on
  pw = mean(epochs.sztable.Power_frip_nono,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw),'r');
%   legend('Ripples ','Fast Ripples', 'Location','WestOutside');
%   ylabel('dB')
%   title('HFO Power (non-overlapping segments)');
  
  ax(5,2) = nexttile(10);
  hc = mean(epochs.sztable.HFOhist_ripple_all,1);
  plot(histT, hc, 'Color', [0.6 0.6 1], 'LineWidth', 2);
  hold on
  hc = mean(epochs.sztable.HFOhist_frip_all,1);
  plot(histT, hc, 'Color', [1 0.6 0.6], 'LineWidth', 2);
%   legend('Ripples ','Fast Ripples', 'Location','WestOutside');
%   ylabel('evts/bin');
%   title('HFO Counts (all segments)');
  
  ax(6,2) = nexttile(12);
  hc = mean(epochs.sztable.HFOhist_ripple_nono,1);
  plot(histT, hc, 'b');
  hold on
  hc = mean(epochs.sztable.HFOhist_frip_nono,1);
  plot(histT, hc,'r');
%   legend('Ripples ','Fast Ripples', 'Location','WestOutside');
%   xlabel('epoch time (s)');
%   ylabel('evts/bin');
%   title('HFO Counts (non-overlapping segments)');
  
  linkaxes(ax(1,:),'y');
  linkaxes(ax(2,:),'y');
  linkaxes(ax(3,:),'y');
  linkaxes(ax(4,:),'y');
  linkaxes(ax(5,:),'y');
  linkaxes(ax(6,:),'y');
  linkaxes(ax(:),'x');
  xlim(epochs.cfg.seizurerange__sec);
  title(tiles, figtitle);

  pos = get(fig,'Position');
  pos(2) = pos(2) - pos(4);
  pos(3:4) = 2*pos(3:4);
  set(fig,'Position',pos);
  
end