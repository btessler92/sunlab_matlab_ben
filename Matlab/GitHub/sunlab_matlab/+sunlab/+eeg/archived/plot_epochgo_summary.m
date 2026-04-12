function fig = plot_epoch_summary(figtitle, epochs)

  eegtt = epochs.cfg.epochidx(1):epochs.cfg.epochidx(2);
  eegtt = eegtt / epochs.table.EEGfs__hz(1);
  
  histT = epochs.cfg.histidx(1):epochs.cfg.histidx(2);
  histT = histT * epochs.table.HistBinsize__sec(1);
  
  fig = figure;
  tiles = tiledlayout(4,1);
  
  ax = [];
  ax(1) = nexttile;
  eeg = [epochs.table.EEG_filt{:}];
  eeg = cat(1, eeg{:});
  plot(eegtt, 1e6*mean(eeg,1));
  hold on
  eeg = [epochs.table.EEG_filt_rmstim{:}];
  eeg = cat(1, eeg{:});
  plot(eegtt, 1e6*mean(eeg,1));
  legend('Filtered EEG', 'Stim artefact removed','Location','EastOutside');
  ylabel('uV');
  title('EEG');
  
  ax(2) = nexttile;
  pw = [epochs.table.Power_baseband{:}];
  pw = cat(1, pw{:});
  plot(eegtt, mean(pw,1));
  hold on
  pw = [epochs.table.Power_rippleband{:}];
  pw = cat(1, pw{:});
  plot(eegtt, mean(pw,1));
  pw = [epochs.table.Power_fripband{:}];
  pw = cat(1, pw{:});
  plot(eegtt, mean(pw,1));
  legend('Baseband (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)',...
    'Location','EastOutside');
  title('EEG Power');
  
  ax(3) = nexttile;
  pw = [epochs.table.Power_ripple_all{:}];
  pw = cat(1, pw{:});
  plot(eegtt, mean(pw,1), 'Color', [0.6 0.6 1], 'LineWidth', 2);
  hold on
  pw = [epochs.table.Power_frip_all{:}];
  pw = cat(1, pw{:});
  plot(eegtt, mean(pw,1), 'Color', [1 0.6 0.6], 'LineWidth', 2);
  pw = [epochs.table.Power_ripple_nono{:}];
  pw = cat(1, pw{:});
  plot(eegtt, mean(pw,1), 'b');
  pw = [epochs.table.Power_frip_nono{:}];
  pw = cat(1, pw{:});
  plot(eegtt, mean(pw,1),'r');
  legend('Ripples (all segments)','Fast Ripples (all segments)',...
    'Ripples (non-overlap)','Fast Ripples (non-overlap)', ...
    'Location','EastOutside');
  title('HFO Power');
  
  ax(4) = nexttile;
  pw = [epochs.table.HFOhist_ripple_all{:}];
  pw = cat(1, pw{:});
  plot(histT, mean(pw,1), 'Color', [0.6 0.6 1], 'LineWidth', 2);
  hold on
  pw = [epochs.table.HFOhist_frip_all{:}];
  pw = cat(1, pw{:});
  plot(histT, mean(pw,1), 'Color', [1 0.6 0.6], 'LineWidth', 2);
  pw = [epochs.table.HFOhist_ripple_nono{:}];
  pw = cat(1, pw{:});
  plot(histT, mean(pw,1), 'b');
  pw = [epochs.table.HFOhist_frip_nono{:}];
  pw = cat(1, pw{:});
  plot(histT, mean(pw,1),'r');
  legend('Ripples (all segments)','Fast Ripples (all segments)', ...
    'Ripples (non-overlap)','Fast Ripples (non-overlap)', ...
    'Location','EastOutside');
  xlabel('epoch time (s)');
  title('HFO Counts');
  
  linkaxes(ax,'x');
  title(tiles, figtitle);

end