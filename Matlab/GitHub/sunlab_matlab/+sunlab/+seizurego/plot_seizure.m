function fig = plot_seizure(figTitle, seizure, cfg)
%% fig = plot_seizure(figTitle, seizure, cfg)

  import sunlab.eeg.powerDb;

% % % szfig = sunlab.seizurego.szplot(figTitle, seizure);
% % % szfig.plot();
% % % 
% % % % Context menus to reset start and end times
% % % if isfield(cfg,'review') && cfg.review
% % %   szfig.enReview();
% % % end

  SZ_WIN__SEC       = [-20 20];
  ONZ_WIN__SEC      = [-10 10];
  HIST_BINSIZE__SEC = 0.5;

  cmap = lines(7);                     
    
  % Calculate histogram
  if isfield(seizure,'HFOlist')
    binsz = HIST_BINSIZE__SEC;
    histT = fliplr(0:-binsz:seizure.cfg.seizurerange__sec(1));
    histT = [histT, binsz:binsz:seizure.cfg.seizurerange__sec(2)];
    hfo.ripp = histcounts(seizure.HFOlist.ripple{1}.start__sec, histT);
    hfo.frip = histcounts(seizure.HFOlist.frip{1}.start__sec,   histT);
    histT = histT(1:end-1) + binsz/2 + seizure.OnsetPatternStart__sec;
  end
  
  if ~exist('cfg','var')
    cfg = struct();
  end
  if ~isfield(cfg,'FigVisibility')
    cfg.FigVisibility = 'off';
  end
  
  %% Set up Figure
  fig = figure('Visible', cfg.FigVisibility);
  pos = get(fig,'Position');
  pos(1) = pos(1) - pos(3);
  pos(3) = 3*pos(3);
  pos(2) = pos(2) - 1.4*pos(4);
  pos(4) = 2.4*pos(4);
  set(fig,'Position',pos);

  tiles   = tiledlayout(7,3,'TileSpacing','compact');      
  ax      = [];
  ax(1,1) = nexttile(1,  [2 1]);
  ax(2,1) = nexttile(7,  [2 1]);
  ax(3,1) = nexttile(13, [2 1]);
  ax(4,1) = nexttile(19, [1 1]);
  ax(1,2) = nexttile(2,  [2 2]);
  ax(2,2) = nexttile(8,  [2 2]);
  ax(3,2) = nexttile(14, [2 2]);
  ax(4,2) = nexttile(20, [1 2]);

  if isnan(seizure.ParoxysmalStart__sec) || ...
     seizure.OnsetPatternStart__sec >= seizure.ParoxysmalStart__sec
    seizure.ParoxysmalStart__sec = seizure.OnsetPatternStart__sec + 1;
  end
  
  if isnan(seizure.EndTime__sec)
    seizure.EndTime__sec = seizure.OnsetPatternStart__sec + 60;
  elseif seizure.EndTime__sec < seizure.OnsetPatternStart__sec
    seizure.EndTime__sec = seizure.OnsetPatternStart__sec + 60;
  end
  
  % Zoomed Onset Period
  sz_win   = [(seizure.OnsetPatternStart__sec + ONZ_WIN__SEC(1)) ...
              (seizure.ParoxysmalStart__sec   + ONZ_WIN__SEC(2))];      
  spWin = 1/6;
  plotsz(ax(:,1), sz_win, spWin, true)
  
  
  % Full Seizure
  sz_win   = [(seizure.OnsetPatternStart__sec + SZ_WIN__SEC(1)) ...
              (seizure.EndTime__sec           + SZ_WIN__SEC(2))];      
  spWin = 1/3;
  plotsz(ax(:,2), sz_win, spWin, false)

  
  % Adjust color axes
  cdata = get(ax(2,2),'Children');
  img   = arrayfun(@(x) contains(class(x),'Image'), cdata);
  cdata = cdata(img).CData;
  cl    = quantile(cdata(:),[0.02 0.999]);
  set(ax(2,1),'CLim',cl);
  set(ax(2,2),'CLim',cl);
  
  
  % Plot title
  if isempty(seizure.SeizureType) || ismissing(seizure.SeizureType)
    sztype = 'Unclassified Seizure';
  else
    sztype = [char(seizure.SeizureType),' Seizure'];
  end
  if isfield(seizure,'Epoch')
    figTitle2 = sprintf('%s: %s (t = %.1f to %.1f, Epoch#%d, RS%d)', ...
        figTitle, sztype, ...
        seizure.OnsetPatternStart__sec, seizure.EndTime__sec, ...
        seizure.Epoch, seizure.RacineScore);
  else
    figTitle2 = sprintf('%s: %s (t = %.1f to %.1f, RS%d)', ...
        figTitle, sztype, ...
        seizure.OnsetPatternStart__sec, seizure.EndTime__sec, ...
        seizure.RacineScore);
  end
  title(tiles, figTitle2, 'interpreter', 'none');  
  

  
  function plotsz(axs, sz_win, spWin, legendon)
    
    tt    = seizure.EEG_timestamp;
    tmask = tt >= sz_win(1) & tt <= sz_win(2);
    t1    = tt(tmask);
    t1    = t1(1);
    
    % plot eeg signal
%     axes(axs(1));
    h = [];
%     plot(axs(1), tt(tmask), 1e6*seizure.EEG.EEG_raw(tmask),'Color',[0.7 0.7 0.7],'LineWidth',2);
    hold(axs(1),'on')
    h(1) = plot(axs(1), tt(tmask), 1e6*seizure.EEG.EEG_filt(tmask),'Color',cmap(1,:));
    h(2) = plot(axs(1), [seizure.OnsetPatternStart__sec seizure.EndTime__sec],[0 0],'g','LineWidth',2);
    plot(axs(1), seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
    plot(axs(1), seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
    plot(axs(1), seizure.OnsetPatternStart__sec * [1 1], 1e6*max(abs(seizure.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);
    plot(axs(1), seizure.EndTime__sec   * [1 1], 1e6*max(abs(seizure.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);
    grid(axs(1), 'on');
    grid(axs(1), 'minor');
    set(axs(1),'XMinorTick','on');
    ylim(axs(1), 5*sunlab.utils.estlims(1e6*seizure.EEG.EEG_filt(tmask)) + [-1 1]*eps);
    if legendon
      ylabel(axs(1), 'uV')
      title(axs(1), 'EEG')
%       legend('Filtered EEG', 'Stim response removed', 'Ictal Period', 'Location', 'WestOutside');
      legend(h, {'Filtered EEG', 'Ictal Period'}, 'Location', 'WestOutside');
    end

    % plot spectrogram
%     axes(axs(2));
    S = sunlab.eeg.getEEGSpectro(seizure.EEG.EEG_filt(tmask), seizure.EEGfs__hz, ...
      struct('spwin__s',spWin,'spovl__pc',25,'movwin__s',1));
    S.spectroT = S.spectroT+t1;
%       [~,F,T,P] = spectrogram(double(seizure.EEG.EEG_filt(tmask)),spWin,spWinOv1,spFFT,seizure.EEGfs__hz,'yaxis'); 
%       P = 10*log10(P+eps);
    S.spectroP = S.spectroP - mean(S.spectroP,2);
    imagesc(S.spectroT, S.spectroF, S.spectroP, 'Parent', axs(2)) % add eps like pspectrogram does
    hold(axs(2), 'on');
    plot(axs(2), [seizure.OnsetPatternStart__sec seizure.EndTime__sec],[0 0],'g','LineWidth',5);
    plot(axs(2), seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
    plot(axs(2), seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
    plot(axs(2), seizure.OnsetPatternStart__sec * [1 1], [0 20],'g','LineWidth',2);
    plot(axs(2), seizure.EndTime__sec * [1 1],   [0 20],'g','LineWidth',2);
    colormap(axs(2), hot)
    axis(axs(2), 'xy');
    set(axs(2),'XMinorTick','on');
    ylim(axs(2), [0 400]);
    if legendon
      ylabel(axs(2), 'Frequency (Hz)')
      title(axs(2), 'Normalized Spectrogram')    
      h = colorbar(axs(2));
      h.Label.String = 'Power/frequency (dB/Hz)';
      h.Location = 'WestOutside';
    end

    % plot power signal
%     axes(axs(3));
    tpre0    = S.spectroT >= seizure.OnsetPatternStart__sec-20 & ...
               S.spectroT <  seizure.OnsetPatternStart__sec;
    S.Ptheta = S.Ptheta - mean(S.Ptheta(tpre0));
    S.Pbeta  = S.Pbeta  - mean(S.Pbeta(tpre0));
    S.Pripp  = S.Pripp  - mean(S.Pripp(tpre0));
    S.Pfrip  = S.Pfrip  - mean(S.Pfrip(tpre0));            
    h = [];
    h(5) = plot(axs(3), [seizure.OnsetPatternStart__sec seizure.EndTime__sec],[0 0],'g','LineWidth',3);
    hold(axs(3), 'on');
    h(4) = plot(axs(3), S.spectroT, S.Pfrip, 'Color',cmap(6,:));
    h(3) = plot(axs(3), S.spectroT, S.Pripp, 'Color',cmap(3,:));
    h(2) = plot(axs(3), S.spectroT, S.Pbeta, 'Color',cmap(2,:));
    h(1) = plot(axs(3), S.spectroT, S.Ptheta,'Color',cmap(4,:));
    plot(axs(3), seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
    plot(axs(3), seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
    plot(axs(3), seizure.OnsetPatternStart__sec * [1 1], max(abs(S.Ptheta))/5 * [-1 1],'g','LineWidth',2);
    plot(axs(3), seizure.EndTime__sec * [1 1],   max(abs(S.Ptheta))/5 * [-1 1],'g','LineWidth',2);
    grid(axs(3), 'on');
    grid(axs(3), 'minor')
    set(axs(3),'XMinorTick','on');
    if legendon
      ylabel(axs(3), 'dB');
      title(axs(3), 'Power')
      legend(h, 'theta-band [3-8Hz]', 'beta-band [10-40Hz]', 'Ripple band [80-200Hz]', 'Fast Ripple band [250-500Hz]', ...
        'Ictal Period', 'Location', 'WestOutside');
    end

    % plot hfo counts
    if isfield(seizure,'HFOlist')
%       axes(axs(4));
      h = [];
      h(3) = plot(axs(4), [seizure.OnsetPatternStart__sec seizure.EndTime__sec],[0 0],'g','LineWidth',3);
      hold(axs(4), 'on');
      plot(axs(4), histT(1), nan);
      h(1) = bar(axs(4), histT, hfo.ripp/binsz, 'FaceColor', cmap(3,:));
      h(2) = bar(axs(4), histT, -hfo.frip/binsz, 'FaceColor', cmap(6,:));
      plot(axs(4), seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      plot(axs(4), seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      plot(axs(4), seizure.OnsetPatternStart__sec * [1 1], [-5 5],'g','LineWidth',2);
      plot(axs(4), seizure.EndTime__sec * [1 1],   [-5 5],'g','LineWidth',2);
      grid(axs(4), 'on')
      grid(axs(4), 'minor');
      set(axs(4),'XMinorTick','on');
      xlabel(axs(4), 'Time (s)')
      if legendon
        ylabel(axs(4), 'evts/s');
        title(axs(4), 'HFO counts')
        legend(h, 'Ripples', 'Fast Ripples', 'Ictal Period', 'Location', 'WestOutside');
      end
    end

    linkaxes(axs,'x');
    xlim(axs(1), sz_win);
  end

end