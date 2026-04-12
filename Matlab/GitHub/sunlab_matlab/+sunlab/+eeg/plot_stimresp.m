function fig = plot_stimresp(figTitle, resp_stim)
%% fig = plot_stimresp(resp_stim)

  nChan = numel(resp_stim.eegTrain.varofmean);
  fig   = figure;
  tiles = tiledlayout(2*nChan+1,3, 'TileSpacing', 'tight');
  ax    = zeros(nChan,2);
  tt    = 0:(size(resp_stim.eegTrain.mean,2)-1);
  tt    = tt / resp_stim.fs__hz;
  tp    = 0:(size(resp_stim.eegPulse.mean,2)-1);
  tp    = 1000 * tp / resp_stim.fs__hz;
  
  [~,maxTrain] = max(resp_stim.eegTrain.varofmean./resp_stim.eegTRef.varofmean);
  [~,maxPulse] = max(resp_stim.eegPulse.varofmean./resp_stim.eegPRef.varofmean);
  

  % Stimulus waveform
  ax(1,1) = nexttile([1 2]);
  area(tt,resp_stim.eegTStim.mean,'FaceColor',[0.7 0.7 0.7]);
  title('Stim Pulse Train');    
  xlabel('time (s)');
  ylim([-0.5 1.5]);

  ax(1,2) = nexttile;
  area(tp,resp_stim.eegPStim.mean,'FaceColor',[0.7 0.7 0.7]);
  title('Stim Pulse');
  xlabel('time (ms)');
  ylim([-0.5 1.5]);
  
  % Plot response
  yl = [0 0];
  for cc = 1:nChan
    ax(cc+1,1) = nexttile([2 2]);
    hold on
      plot(tt,1e6*resp_stim.eegTrain.mean(cc,:));
      plot(tt,1e6*resp_stim.eegTRef.mean(cc,:));
    hold off
    th = title(sprintf('Ch%d Burst: VarS=%.f, VarR=%.f, VarS/VarR=%.1f', ...
      cc, ...
      1e12*resp_stim.eegTrain.varofmean(cc), ...
      1e12*resp_stim.eegTRef.varofmean(cc), ...
      resp_stim.eegTrain.varofmean(cc)/resp_stim.eegTRef.varofmean(cc)));    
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
      plot(tp,1e6*resp_stim.eegPulse.mean(cc,:), 'LineWidth', 3);
      plot(tp,1e6*resp_stim.eegPRef.mean(cc,:),  'LineWidth', 2);
    hold off
    th = title(sprintf('Ch%d Pulse: VarS=%.f, VarR=%.f, VarS/VarR=%.1f', ...
      cc, ...
      1e12*resp_stim.eegPulse.varofmean(cc), ...
      1e12*resp_stim.eegPRef.varofmean(cc), ...
      resp_stim.eegPulse.varofmean(cc)/resp_stim.eegPRef.varofmean(cc)));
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
  
  title(tiles, figTitle, 'interpreter', 'none');
  pos = get(fig,'Position');
  pos(3) = 2*pos(3);
  
  if nChan > 2
    k = (nChan - 2)/2;
    pos(2) = pos(2) - k*pos(4);
    pos(4) = (k+1)*pos(4);
  end
  set(fig,'Position',pos);
  
  linkaxes(ax(2:end,:),'y');
%   ylim(ax(2,1), yl);
%   ylim(ax(2,1), 1.5*1e6*sunlab.utils.estlims(resp_stim.eegTrain.mean(:)));

  linkaxes(ax(:,1),'x');
  linkaxes(ax(:,2),'x');
  tr = tt(end)-tt(1);
  pr = tp(end)-tp(1);
  xlim(ax(1,1),tt([1 end]) + tr*[-0.05 0.05]);
  xlim(ax(1,2),tp([1 end]) + pr*[-0.1 0.1]);
  
  
  