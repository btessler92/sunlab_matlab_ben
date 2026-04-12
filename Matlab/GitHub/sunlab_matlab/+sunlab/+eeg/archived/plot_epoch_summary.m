function fig = plot_epoch_summary(figtitle, epochs)
%% plot_epoch_summary.m
%   fig = plot_epoch_summary(figtitle, epochs)

  import sunlab.eeg.powerDb;

  eegtt = epochs.cfg.epochidx(1):epochs.cfg.epochidx(2);
  eegtt = eegtt / epochs.etable.EEGfs__hz(1);
  
  histT = epochs.cfg.ehistidx(1):epochs.cfg.ehistidx(2);
  histT = histT * epochs.etable.HistBinsize__sec(1);
  
  fig = figure;
  tiles = tiledlayout(6,1);
  
  ax = [];
  ax(1) = nexttile;
  eeg = cat(1,epochs.etable.EEG_filt{:});
  plot(eegtt, 1e6*mean(eeg,1));
  hold on
  eeg = cat(1, epochs.etable.EEG_filt_rmstim{:});
  plot(eegtt, 1e6*mean(eeg,1));
  legend('Filtered EEG', 'Stim artefact removed','Location','EastOutside');
  ylabel('uV');
  title('EEG');
  
  ax(2) = nexttile;
  pw = cat(1, epochs.etable.Power_baseband{:});
  pw = mean(pw,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
  hold on
  pw = cat(1, epochs.etable.Power_rippleband{:});
  pw = mean(pw,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
  pw = cat(1, epochs.etable.Power_fripband{:});
  pw = mean(pw,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw));
  legend('Baseband (3-80Hz)','Ripple band (80-200Hz)','Fast Ripple band (250-500Hz)',...
    'Location','EastOutside');
  ylabel('dB')
  title('EEG Power');
  
  ax(3) = nexttile;
  pw = cat(1, epochs.etable.Power_ripple_all{:});
  pw = mean(pw,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'Color', [0.6 0.6 1], 'LineWidth', 2);
  hold on
  pw = cat(1, epochs.etable.Power_frip_all{:});
  pw = mean(pw,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'Color', [1 0.6 0.6], 'LineWidth', 2);
  legend('Ripples ','Fast Ripples', 'Location','EastOutside');
  ylabel('dB')
  title('HFO Power (all segments)');
  
  ax(4) = nexttile;
  pw = cat(1, epochs.etable.Power_ripple_nono{:});
  pw = mean(pw,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw), 'b');
  hold on
  pw = cat(1, epochs.etable.Power_frip_nono{:});
  pw = mean(pw,1);
  pw(pw==0) = nan;
  plot(eegtt, powerDb(pw),'r');
  legend('Ripples ','Fast Ripples', 'Location','EastOutside');
  ylabel('dB')
  title('HFO Power (non-overlapping segments)');
  
  ax(5) = nexttile;
  hc = cat(1, epochs.etable.HFOhist_ripple_all{:});
  plot(histT, mean(hc,1), 'Color', [0.6 0.6 1], 'LineWidth', 2);
  hold on
  hc = cat(1, epochs.etable.HFOhist_frip_all{:});
  plot(histT, mean(hc,1), 'Color', [1 0.6 0.6], 'LineWidth', 2);
  legend('Ripples ','Fast Ripples', 'Location','EastOutside');
  ylabel('evts/bin');
  title('HFO Counts (all segments)');
  
  ax(6) = nexttile;
  hc = cat(1, epochs.etable.HFOhist_ripple_nono{:});
  plot(histT, mean(hc,1), 'b');
  hold on
  hc = cat(1, epochs.etable.HFOhist_frip_nono{:});
  plot(histT, mean(hc,1),'r');
  legend('Ripples ','Fast Ripples', 'Location','EastOutside');
  xlabel('epoch time (s)');
  ylabel('evts/bin');
  title('HFO Counts (non-overlapping segments)');
  
  linkaxes(ax,'x');
  title(tiles, figtitle);

  pos = get(fig,'Position');
  pos(2) = pos(2) - pos(4);
  pos(4) = 2*pos(4);
  set(fig,'Position',pos);
  
end