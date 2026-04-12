function fig = plot_stimresp2(figTitle, resp_stim)
%% fig = plot_stimresp(resp_stim)

  nChan = numel(resp_stim.EEG.sigTrain.varofmean);
  nPhom = numel(resp_stim.cfg.photom);
  fig   = figure;
  tiles = tiledlayout(2*(nChan+nPhom)+1,3, 'TileSpacing', 'tight');
  title(tiles, figTitle, 'interpreter', 'none');
  pos = get(fig,'Position');
  pos(3) = 2*pos(3);
  
  if nChan > 2
    k = (nChan - 2)/2;
    pos(2) = pos(2) - k*pos(4);
    pos(4) = (k+1)*pos(4);
  end
  set(fig,'Position',pos);

  ax    = zeros(nChan+nPhom,2);

%   tt    = 0:(size(resp_stim.EEG.sigTrain.mean,2)-1);
%   tt    = tt / resp_stim.EEG.fs__hz;
%   tp    = 0:(size(resp_stim.EEG.sigPulse.mean,2)-1);
%   tp    = 1000 * tp / resp_stim.EEG.fs__hz;
  tt = resp_stim.EEG.trainTT;
  tp = 1000*resp_stim.EEG.pulseTT;
  
  [~,maxTrain] = max(resp_stim.EEG.sigTrain.varofmean./resp_stim.EEG.sigTRef.varofmean);
  [~,maxPulse] = max(resp_stim.EEG.sigPulse.varofmean./resp_stim.EEG.sigPRef.varofmean);
  
  % Stimulus waveform
  ax(1,1) = nexttile([1 2]);
  area(tt,resp_stim.EEG.sigTStim.mean,'FaceColor',[0.7 0.7 0.7]);
  title('Stim Pulse Train');    
  xlabel('time (s)');
  ylim([-0.5 1.5]);

  ax(1,2) = nexttile;
  area(tp,resp_stim.EEG.sigPStim.mean,'FaceColor',[0.7 0.7 0.7]);
  title('Stim Pulse');
  xlabel('time (ms)');
  ylim([-0.5 1.5]);
  
  % Plot response
  yl = [0 0];
  for cc = 1:nChan
    ax(cc+1,1) = nexttile([2 2]);
    hold on
      plot(tt,1e6*resp_stim.EEG.sigTrain.mean(cc,:));
      plot(tt,1e6*resp_stim.EEG.sigTRef.mean(cc,:));
    hold off
    th = title(sprintf('Ch%d Burst: VarS=%.f, VarR=%.f, VarS/VarR=%.1f', ...
      cc, ...
      1e12*resp_stim.EEG.sigTrain.varofmean(cc), ...
      1e12*resp_stim.EEG.sigTRef.varofmean(cc), ...
      resp_stim.EEG.sigTrain.varofmean(cc)/resp_stim.EEG.sigTRef.varofmean(cc)));    
    if (cc == maxTrain)
      set(th,'Color','r');
    end
    if (cc == 1)
      legend('Stimulus-driven response','Pre-stim reference','Location','WestOutside');
    end    
    if (cc == nChan)
      ylabel('uV');
    end
    
    ax(cc+1,2) = nexttile([2 1]);
    hold on
      plot(tp,1e6*resp_stim.EEG.sigPulse.mean(cc,:), 'LineWidth', 3);
      plot(tp,1e6*resp_stim.EEG.sigPRef.mean(cc,:),  'LineWidth', 2);
    hold off
    th = title(sprintf('Ch%d Pulse: VarS=%.f, VarR=%.f, VarS/VarR=%.1f', ...
      cc, ...
      1e12*resp_stim.EEG.sigPulse.varofmean(cc), ...
      1e12*resp_stim.EEG.sigPRef.varofmean(cc), ...
      resp_stim.EEG.sigPulse.varofmean(cc)/resp_stim.EEG.sigPRef.varofmean(cc)));
    axis tight;
    yl_ = ylim;
    yl(1) = min(yl(1),yl_(1));
    yl(2) = max(yl(2),yl_(2));
    if (cc == maxPulse)
      set(th,'Color','r');
    end
    if (cc == nChan)
      ylabel('uV');
    end
  end
    
  linkaxes(ax(2:(nChan+1),:),'y');
%   ylim(ax(2,1), yl);
%   ylim(ax(2,1), 1.5*1e6*sunlab.utils.estlims(resp_stim.EEG.sigTrain.mean(:)));

  % Plot phtometry
  for pp = 1:numel(resp_stim.cfg.photom)
    PH = resp_stim.cfg.photom{pp}(1:3);
    
%     tt = 0:(size(resp_stim.(PH).sigTrain.mean,2)-1);
%     tt = tt / resp_stim.(PH).fs__hz;
%     tp = 0:(size(resp_stim.(PH).sigPulse.mean,2)-1);
%     tp = 1000 * tp / resp_stim.(PH).fs__hz;
    tt = resp_stim.(PH).trainTT;
    tp = 1000*resp_stim.(PH).pulseTT;
    
    ax(pp+nChan+1,1) = nexttile([2 2]);
    hold on
      plot(tt,resp_stim.(PH).sigTrain.mean);
      plot(tt,resp_stim.(PH).sigTRef.mean);
    hold off
    th = title(sprintf('%s Burst: VarS=%.f, VarR=%.f, VarS/VarR=%.1f', ...
      PH, ...
      resp_stim.(PH).sigTrain.varofmean, ...
      resp_stim.(PH).sigTRef.varofmean, ...
      resp_stim.(PH).sigTrain.varofmean/resp_stim.(PH).sigTRef.varofmean));    
    if (cc == maxTrain)
      set(th,'Color','r');
    end
    ylabel('F');
    
    ax(pp+nChan+1,2) = nexttile([2 1]);
    hold on
      plot(tp,resp_stim.(PH).sigPulse.mean, 'LineWidth', 3);
      plot(tp,resp_stim.(PH).sigPRef.mean,  'LineWidth', 2);
    hold off
    th = title(sprintf('%s Pulse: VarS=%.f, VarR=%.f, VarS/VarR=%.1f', ...
      PH, ...
      resp_stim.(PH).sigPulse.varofmean, ...
      resp_stim.(PH).sigPRef.varofmean, ...
      resp_stim.(PH).sigPulse.varofmean/resp_stim.(PH).sigPRef.varofmean));
    axis tight;
    ylabel('F');
  end


  linkaxes(ax(:,1),'x');
  linkaxes(ax(:,2),'x');
%   tr = tt(end)-tt(1);
%   pr = tp(end)-tp(1);
%   xlim(ax(1,1),tt([1 end]) + tr*[-0.05 0.05]);
%   xlim(ax(1,2),tp([1 end]) + pr*[-0.1 0.1]);
try
  xlim(ax(1,1),tt([1 end]));
  xlim(ax(1,2),tp([1 end]));
end
  
  