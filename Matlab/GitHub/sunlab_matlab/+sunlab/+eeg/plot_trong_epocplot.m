function fig = plot_trong_epocplot(figtitle, eeg, stim)
%% plot_strong_epocplot/m
%   fig = plot_trong_epocplot(figtitle, data)
% Make an example epoc plot to show what we are working with

  SCALAR = 1e6;

  time_EEG = (1:length(eeg.data))/eeg.fs; 

  % % StimSync epoc event
  % STIMSYNC = BRST; %pick the epoc
  % pc0_on = data.epocs.(STIMSYNC).onset; 
  % pc0_off = data.epocs.(STIMSYNC).offset;
  % %make an x array based on onsets and offsets
  % pc0_x = reshape(kron([pc0_on, pc0_off], [1, 1])', [], 1);
  % 
  % y_scale = 50; % change scale and shift for nice plotting
  % y_shift = -200; 
  % sz = length(pc0_on);
  % d = data.epocs.(STIMSYNC).data';
  % pc0_y = reshape([zeros(1, sz); d; d; zeros(1, sz)], 1, []);

  pc0_on2 = stim.onset; 
  pc0_off2 = stim.offset;
  %make an x array based on onsets and offsets
  pc0_x2 = reshape(kron([pc0_on2, pc0_off2], [1, 1])', [], 1);

  y_scale = 50; % change scale and shift for nice plotting
  y_shift = -200; 
  sz2 = length(pc0_on2);
  d2 = stim.data';
  pc0_y2 = reshape([zeros(1, sz2); d2; d2; zeros(1, sz2)], 1, []);

  fig = figure; 
  hold on;
  p1 = plot(time_EEG, SCALAR*eeg.data,'LineWidth', 1); 
  % p2 = plot(pc0_x, y_scale*(pc0_y) + y_shift, 'g', 'LineWidth', 2);
  p3 = plot(pc0_x2, y_scale*(pc0_y2) + y_shift, 'r', 'LineWidth', 2); 
  ylim([-1000 1000]); 
  xlabel('Seconds'); 
  ylabel('\muV'); 
  title(figtitle); 
  legend([p1, p3], {'EEG', 'Pulse Epoc'}); 
end