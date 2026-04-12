classdef szplot < handle

  properties (Constant)
    START_WIN__SEC    = [-4 3];
    END_WIN__SEC      = [-3 4];
    SZ_WIN__SEC       = [-45 60];
    HIST_BINSIZE__SEC = 0.5;
  end

  properties
    seizure
    fig
    figTitle
  end
  
  properties (Access = protected)
    sz_win;
    tiles;
    ax;
    menu;
    hSzMarker;
  end
  
  methods
    
    function this = szplot(figTitle, seizure)
      this.figTitle = figTitle;
      this.seizure  = seizure;
      this.sz_win   = [(this.seizure.OnsetPatternStart__sec + this.SZ_WIN__SEC(1)) ...
                       (this.seizure.EndTime__sec   + 2*this.SZ_WIN__SEC(2))];      
    end
    
    function delete(this)
      if ishandle(this.fig)
        delete(this.fig);
      end
    end
    
    function enReview(this)
      cm = uicontextmenu(this.fig);
      this.menu = struct();
      uimenu(cm,'Text','Set Start','MenuSelectedFcn',@this.updateStart);
      uimenu(cm,'Text','Set End','MenuSelectedFcn',@this.updateEnd);
      this.menu.hyp = uimenu(cm,'Text','Set HYP','Separator','on','MenuSelectedFcn',@(~,~) this.sztype('HYP'));
      this.menu.lvf = uimenu(cm,'Text','Set LVF','MenuSelectedFcn',@(~,~) this.sztype('LVF'));
      this.menu.unc = uimenu(cm,'Text','Set Unclear','MenuSelectedFcn',@(~,~) this.sztype('Unclear'));
      uimenu(cm,'Text','Delete seizure','Separator','on','MenuSelectedFcn',@this.szdelete);
      uimenu(cm,'Text','Refresh plot','Separator','on','MenuSelectedFcn',@this.replot);
      uimenu(cm,'Text','Finalize','Separator','on','MenuSelectedFcn',@this.finalize);
      for ii = 1:numel(this.ax)
        set(this.ax(ii),'ContextMenu', cm);
      end
      this.fig.WindowState = 'maximized';
      this.fig.Color = [1 0.9 0.9];
      this.update_sztypemenu();
    end
        
    function replot(this, ~, ~)
      set(this.fig,'Visible','off');
      drawnow();
      this.plot();
    end
    
    function plot(this)

      import sunlab.eeg.powerDb;

      this.hSzMarker.line      = [];
      this.hSzMarker.starttick = [];
      this.hSzMarker.endtick   = [];
      
      cmap     = lines(7);
      spWin    = round(this.seizure.EEGfs__hz/3);
      spFFT    = 2^ceil(log2(spWin));
      spWinOv1 = round(spWin/4);
      spWinOv2 = round(spWin * 7/8);

      tt    = this.seizure.EEG_timestamp;
      tmask = this.seizure.EEG_timestamp >= this.sz_win(1) & this.seizure.EEG_timestamp <= this.sz_win(2);
      t1    = tt(tmask);
      t1    = t1(1);
      binsz = this.HIST_BINSIZE__SEC;
      histT = fliplr(0:binsz:this.seizure.cfg.seizurerange__sec(1));
      histT = [histT, binsz:binsz:binsz:this.seizure.cfg.seizurerange__sec(2)];

      if isempty(this.fig)
        this.fig = figure('Visible','off');
        pos = get(this.fig,'Position');
        pos(1) = pos(1) - pos(3);
        pos(3) = 3*pos(3);
        pos(2) = pos(2) - 1.4*pos(4);
        pos(4) = 2.4*pos(4);
        set(this.fig,'Position',pos);
        drawnow();

        this.tiles = tiledlayout(7,4,'TileSpacing','compact');      
        this.ax    = [];
        this.ax(1,1) = nexttile(1,[2 2]);
        this.ax(2,1) = nexttile(9,[2 2]);
        this.ax(3,1) = nexttile(17,[2 2]);
        this.ax(4,1) = nexttile(25,[1 2]);
        this.ax(1,2) = nexttile(3,[2,1]);
        this.ax(2,2) = nexttile(11,[2,1]);
        this.ax(3,2) = nexttile(19,[2,1]);
        this.ax(4,2) = nexttile(27);
        this.ax(1,3) = nexttile(4,[2 1]);
        this.ax(2,3) = nexttile(12,[2,1]);
        this.ax(3,3) = nexttile(20,[2,1]);
        this.ax(4,3) = nexttile(28);        
      end
      
      % plot eeg signal
      set(this.fig,'CurrentAxes',this.ax(1,1)); % set current axes this way to keep figure invisible
      plot(tt(tmask), 1e6*this.seizure.EEG.EEG_raw(tmask),'Color',[0.7 0.7 0.7],'LineWidth',2);
      hold on
      plot(tt(tmask), 1e6*this.seizure.EEG.EEG_filt(tmask),'Color',cmap(1,:));
      this.hSzMarker.line(1,1)      = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',2);
      this.hSzMarker.paroxmark(1,1) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      this.hSzMarker.behavmark(1,1) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      this.hSzMarker.starttick(1,1) = plot(this.seizure.OnsetPatternStart__sec * [1 1], 1e6*max(abs(this.seizure.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);
      this.hSzMarker.endtick(1,1)   = plot(this.seizure.EndTime__sec   * [1 1], 1e6*max(abs(this.seizure.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);

      grid on
      grid minor
      set(this.ax(1,1),'XMinorTick','on');
      ylim(5*sunlab.utils.estlims(1e6*this.seizure.EEG.EEG_raw(tmask)));
      ylabel('uV')
      title('EEG')
      legend('Filtered EEG', 'Stim response removed', 'Ictal Period', 'Location', 'WestOutside');

      % plot spectrogram
      set(this.fig,'CurrentAxes',this.ax(2,1));
      [~,F,T,P] = spectrogram(double(this.seizure.EEG.EEG_filt(tmask)),spWin,spWinOv1,spFFT,this.seizure.EEGfs__hz,'yaxis'); 
      imagesc(T+t1, F, 10*log10(P+eps)) % add eps like pspectrogram does
      cl = caxis;
      hold on
      this.hSzMarker.line(2,1)      = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',5);
      this.hSzMarker.paroxmark(2,1) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      this.hSzMarker.behavmark(2,1) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      this.hSzMarker.starttick(2,1) = plot(this.seizure.OnsetPatternStart__sec * [1 1], [0 20],'g','LineWidth',2);
      this.hSzMarker.endtick(2,1)   = plot(this.seizure.EndTime__sec * [1 1],   [0 20],'g','LineWidth',2);
      colormap(hot)
      axis xy
      set(this.ax(2,1),'XMinorTick','on');
      ylim([0 300]);
      ylabel('Frequency (Hz)')
      h = colorbar;
      h.Label.String = 'Power/frequency (dB/Hz)';
      h.Location = 'WestOutside';
      title('Spectrogram')

      % plot power signal
      pw.theta = powerDb(this.seizure.EEG.Power_thetaband);
      pw.beta  = powerDb(this.seizure.EEG.Power_betaband);
      pw.ripp  = powerDb(this.seizure.EEG.Power_rippleband);
      pw.frip  = powerDb(this.seizure.EEG.Power_fripband);

      set(this.fig,'CurrentAxes',this.ax(3,1));
      h = [];
      h(5) = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',3);
      hold on
      h(4) = plot(tt(tmask), pw.frip(tmask), 'Color',cmap(6,:));
      h(3) = plot(tt(tmask), pw.ripp(tmask), 'Color',cmap(3,:));
      h(2) = plot(tt(tmask), pw.beta(tmask), 'Color',cmap(2,:));
      h(1) = plot(tt(tmask), pw.theta(tmask),'Color',cmap(4,:));
      this.hSzMarker.paroxmark(3,1) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      this.hSzMarker.behavmark(3,1) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      this.hSzMarker.starttick(3,1) = plot(this.seizure.OnsetPatternStart__sec * [1 1], max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
      this.hSzMarker.endtick(3,1)   = plot(this.seizure.EndTime__sec * [1 1],   max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
      this.hSzMarker.line(3,1)      = h(4);
      grid on
      grid minor
      set(this.ax(3,1),'XMinorTick','on');
      % xlabel('Time (s)')
      ylabel('dB');
      title('Power')
      legend(h, 'theta-band [3-8Hz]', 'beta-band [10-40Hz]', 'Ripple band [80-200Hz]', 'Fast Ripple band [250-500Hz]', ...
        'Ictal Period', 'Location', 'WestOutside');

      % plot hfo counts
%       hfo.ripp = powerDb(this.seizure.HFOhist.ripple_all);
%       hfo.frip = powerDb(this.seizure.HFOhist.frip_all);
      hfo.ripp = histcounts(this.seizure.HFOlist.ripple{1}.start__sec, histT);
      hfo.frip = histcounts(this.seizure.HFOlist.frip{1}.start__sec,   histT);
      histT = histT(1:end-1) + binsz/2 + this.seizure.OnsetPatternStart__sec;

      set(this.fig,'CurrentAxes',this.ax(4,1));
      h = [];
      h(3) = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',3);
      hold on
      plot(histT(1), nan);
      h(1) = bar(histT, hfo.ripp/binsz, 'FaceColor', cmap(3,:));
      h(2) = bar(histT, -hfo.frip/binsz, 'FaceColor', cmap(6,:));
      this.hSzMarker.paroxmark(4,1) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      this.hSzMarker.behavmark(4,1) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      this.hSzMarker.starttick(4,1) = plot(this.seizure.OnsetPatternStart__sec * [1 1], [-5 5],'g','LineWidth',2);
      this.hSzMarker.endtick(4,1)   = plot(this.seizure.EndTime__sec * [1 1],   [-5 5],'g','LineWidth',2);
      this.hSzMarker.line(4,1)      = h(3);
      grid on
      grid minor
      set(this.ax(4,1),'XMinorTick','on');
      xlabel('Time (s)')
      ylabel('evts/s');
      title('HFO counts')
      legend(h, 'Ripples', 'Fast Ripples', 'Ictal Period', 'Location', 'WestOutside');

      linkaxes(this.ax(:,1),'x');
      xlim([this.sz_win(1) (this.sz_win(2)-this.SZ_WIN__SEC(2))]);

      %% Detail near start time
      tmask = tt >= this.seizure.OnsetPatternStart__sec + 10*this.START_WIN__SEC(1) & ...
              tt <= this.seizure.OnsetPatternStart__sec + 10*this.START_WIN__SEC(2);

      % plot eeg signal
      set(this.fig,'CurrentAxes',this.ax(1,2));
      plot(tt(tmask), 1e6*this.seizure.EEG.EEG_raw(tmask), 'Color', [0.7 0.7 0.7], 'LineWidth', 2);
      hold on
      plot(tt(tmask), 1e6*this.seizure.EEG.EEG_filt(tmask), 'Color', cmap(1,:));
      this.hSzMarker.line(1,2)      = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',2);
      this.hSzMarker.paroxmark(1,2) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      this.hSzMarker.behavmark(1,2) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      this.hSzMarker.starttick(1,2) = plot(this.seizure.OnsetPatternStart__sec * [1 1], 1e6*max(abs(this.seizure.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);
      this.hSzMarker.endtick(1,2)   = plot(this.seizure.EndTime__sec * [1 1],   1e6*max(abs(this.seizure.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);

      grid on
      grid minor
      set(this.ax(1,2),'XMinorTick','on');
      ylim(5*sunlab.utils.estlims(1e6*this.seizure.EEG.EEG_raw(tmask)));
      title('Ictal Start')

      % plot spectrogram
      set(this.fig,'CurrentAxes',this.ax(2,2));
      t0 = tt(tmask);
      t0 = t0(1);
      [~,F,T,P] = spectrogram(double(this.seizure.EEG.EEG_filt(tmask)),spWin,spWinOv2,spFFT,this.seizure.EEGfs__hz,'yaxis'); 
      imagesc(T+t0, F, 10*log10(P+eps), cl) % add eps like pspectrogram does
      hold on
      this.hSzMarker.line(2,2)      = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',5);
      this.hSzMarker.paroxmark(2,2) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      this.hSzMarker.behavmark(2,2) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      this.hSzMarker.starttick(2,2) = plot(this.seizure.OnsetPatternStart__sec * [1 1], [0 20],'g','LineWidth',2);
      this.hSzMarker.endtick(2,2)   = plot(this.seizure.EndTime__sec * [1 1],   [0 20],'g','LineWidth',2);
      colormap(hot)
      axis xy
      set(this.ax(2,2),'XMinorTick','on');
      ylim([0 300]);

      % plot power signal
      set(this.fig,'CurrentAxes',this.ax(3,2));
      h = [];
      h(5) = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',3);
      hold on
      h(4) = plot(tt(tmask), pw.frip(tmask), 'Color',cmap(6,:),'LineWidth',1);
      h(3) = plot(tt(tmask), pw.ripp(tmask), 'Color',cmap(3,:),'LineWidth',1);
      h(2) = plot(tt(tmask), pw.beta(tmask), 'Color',cmap(2,:),'LineWidth',1);
      h(1) = plot(tt(tmask), pw.theta(tmask),'Color',cmap(4,:),'LineWidth',1);
      this.hSzMarker.paroxmark(3,2) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      this.hSzMarker.behavmark(3,2) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      this.hSzMarker.starttick(3,2) = plot(this.seizure.OnsetPatternStart__sec * [1 1], max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
      this.hSzMarker.endtick(3,2)   = plot(this.seizure.EndTime__sec * [1 1],   max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
      this.hSzMarker.line(3,2)      = h(4);
      grid on
      grid minor
      set(this.ax(3,2),'XMinorTick','on');

      % HFO counts
      set(this.fig,'CurrentAxes',this.ax(4,2));
      h = [];
      h(3) = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',3);
      hold on
      plot(histT(1), nan);
      h(1) = bar(histT, hfo.ripp/binsz, 'FaceColor', cmap(3,:));
      h(2) = bar(histT, -hfo.frip/binsz, 'FaceColor', cmap(6,:));
      this.hSzMarker.paroxmark(4,2) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
      this.hSzMarker.behavmark(4,2) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
      this.hSzMarker.starttick(4,2) = plot(this.seizure.OnsetPatternStart__sec * [1 1], [-5 5],'g','LineWidth',2);
      this.hSzMarker.endtick(4,2)   = plot(this.seizure.EndTime__sec * [1 1],   [-5 5],'g','LineWidth',2);
      this.hSzMarker.line(4,2)      = h(3);
      grid on
      grid minor
      set(this.ax(4,2),'XMinorTick','on');

      linkaxes(this.ax(:,2),'x');
      xlim(this.seizure.OnsetPatternStart__sec+this.START_WIN__SEC);

      %% Detail near end time
      tmask = tt >= this.seizure.EndTime__sec + 10*this.END_WIN__SEC(1) & ...
              tt <= this.seizure.EndTime__sec + 10*this.END_WIN__SEC(2);

      if any(tmask)

        % plot eeg signal
        set(this.fig,'CurrentAxes',this.ax(1,3));
        plot(tt(tmask), 1e6*this.seizure.EEG.EEG_raw(tmask), 'Color', [0.7 0.7 0.7], 'LineWidth', 2);
        hold on
        plot(tt(tmask), 1e6*this.seizure.EEG.EEG_filt(tmask), 'Color', cmap(1,:));
        this.hSzMarker.line(1,3)      = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',2);
        this.hSzMarker.paroxmark(1,3) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
        this.hSzMarker.behavmark(1,3) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
        this.hSzMarker.starttick(1,3) = plot(this.seizure.OnsetPatternStart__sec * [1 1], 1e6*max(abs(this.seizure.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);
        this.hSzMarker.endtick(1,3)   = plot(this.seizure.EndTime__sec * [1 1],   1e6*max(abs(this.seizure.EEG.EEG_filt))/20 * [-1 1],'g','LineWidth',2);

        grid on
        grid minor
        set(this.ax(1,3),'XMinorTick','on');
        ylim(5*sunlab.utils.estlims(1e6*this.seizure.EEG.EEG_raw(tmask)));
        title('Ictal End')

        % plot spectrogram
        set(this.fig,'CurrentAxes',this.ax(2,3));
        t0 = tt(tmask);
        t0 = t0(1);
        [~,F,T,P] = spectrogram(double(this.seizure.EEG.EEG_filt(tmask)),spWin,spWinOv2,spWin,this.seizure.EEGfs__hz,'yaxis'); 
        imagesc(T+t0, F, 10*log10(P+eps), cl) % add eps like pspectrogram does
        hold on
        this.hSzMarker.line(2,3)      = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',5);
        this.hSzMarker.paroxmark(2,3) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
        this.hSzMarker.behavmark(2,3) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
        this.hSzMarker.starttick(2,3) = plot(this.seizure.OnsetPatternStart__sec * [1 1], [0 20],'g','LineWidth',2);
        this.hSzMarker.endtick(2,3)   = plot(this.seizure.EndTime__sec * [1 1],   [0 20],'g','LineWidth',2);
        colormap(hot)
        axis xy
        set(this.ax(2,3),'XMinorTick','on');
        ylim([0 300]);

        % plot power signal
        set(this.fig,'CurrentAxes',this.ax(3,3));
        h = [];
        h(5) = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',3);
        hold on
        h(4) = plot(tt(tmask), pw.frip(tmask), 'Color',cmap(6,:),'LineWidth',1);
        h(3) = plot(tt(tmask), pw.ripp(tmask), 'Color',cmap(3,:),'LineWidth',1);
        h(2) = plot(tt(tmask), pw.beta(tmask), 'Color',cmap(2,:),'LineWidth',1);
        h(1) = plot(tt(tmask), pw.theta(tmask),'Color',cmap(4,:),'LineWidth',1);
        this.hSzMarker.paroxmark(3,3) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
        this.hSzMarker.behavmark(3,3) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
        this.hSzMarker.starttick(3,3) = plot(this.seizure.OnsetPatternStart__sec * [1 1], max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
        this.hSzMarker.endtick(3,3)   = plot(this.seizure.EndTime__sec * [1 1],   max(abs(pw.theta))/5 * [-1 1],'g','LineWidth',2);
        this.hSzMarker.line(3,3)      = h(4);
        grid on
        grid minor
        set(this.ax(3,3),'XMinorTick','on');

        % HFO counts
        set(this.fig,'CurrentAxes',this.ax(4,3));
        h = [];
        h(3) = plot([this.seizure.OnsetPatternStart__sec this.seizure.EndTime__sec],[0 0],'g','LineWidth',3);
        hold on
        plot(histT(1), nan);
        h(1) = bar(histT, hfo.ripp/binsz, 'FaceColor', cmap(3,:));
        h(2) = bar(histT, -hfo.frip/binsz, 'FaceColor', cmap(6,:));
        this.hSzMarker.paroxmark(4,3) = plot(this.seizure.ParoxysmalStart__sec, 0,'gd','LineWidth',2,'MarkerFaceColor','g');
        this.hSzMarker.behavmark(4,3) = plot(this.seizure.BehaviorStart__sec,   0,'md','LineWidth',2,'MarkerFaceColor','m','Color','m');
        this.hSzMarker.starttick(4,3) = plot(this.seizure.OnsetPatternStart__sec * [1 1], [-5 5],'g','LineWidth',2);
        this.hSzMarker.endtick(4,3)   = plot(this.seizure.EndTime__sec * [1 1],   [-5 5],'g','LineWidth',2);
        this.hSzMarker.line(4,3)      = h(3);
        grid on
        grid minor
        set(this.ax(4,3),'XMinorTick','on');

        linkaxes(this.ax(:,3),'x');
        xlim(this.seizure.EndTime__sec+this.END_WIN__SEC);
      end

      linkaxes(this.ax(4,:),'y');
      this.sztitle();      
      drawnow();
      set(this.fig,'Visible','on');
      
    end
    
    
    function sztitle(this)
      switch this.seizure.SeizureType
        case {'HYP','LVF'}
          sztype = [char(this.seizure.SeizureType),' Seizure'];
        case {'Unclear'}
          sztype = 'Unclear Seizure Type';
        otherwise
          sztype = 'Unclassified Seizure';
      end
      if isfield(this.seizure,'Epoch')
        figTitle2 = sprintf('%s: %s (t = %.1f to %.1f, Epoch#%d, RS%d)', ...
            this.figTitle, sztype, ...
            this.seizure.OnsetPatternStart__sec, this.seizure.EndTime__sec, ...
            this.seizure.Epoch, this.seizure.RacineScore);
      else
        figTitle2 = sprintf('%s: %s (t = %.1f to %.1f, RS%d)', ...
            this.figTitle, sztype, ...
            this.seizure.OnsetPatternStart__sec, this.seizure.EndTime__sec, ...
            this.seizure.RacineScore);
      end
      title(this.tiles, figTitle2);  
    end

    function updateStart(this,~,~)
      tstart  = get(gca,'CurrentPoint');
      tstart  = tstart(1,1);
      for jj = 1:numel(this.hSzMarker.line)
        xdat    = get(this.hSzMarker.line(jj),'XData');
        xdat(1) = tstart;
        set(this.hSzMarker.line(jj),'XData',xdat);
        set(this.hSzMarker.starttick(jj),'XData',[tstart tstart]);
      end
      this.seizure.OnsetPatternStart__sec = tstart;
      this.sztitle();
    end

    function updateEnd(this,~,~)
      tend = get(gca,'CurrentPoint');
      tend = tend(1,1);
      for jj = 1:numel(this.hSzMarker.line)
        xdat    = get(this.hSzMarker.line(jj),'XData');
        xdat(2) = tend;
        set(this.hSzMarker.line(jj),'XData',xdat);
        set(this.hSzMarker.endtick(jj),'XData',[tend tend]);
      end
      this.seizure.EndTime__sec = tend;
      this.sztitle();
    end

    function sztype(this,type)
      this.seizure.SeizureType = string(type);
      this.update_sztypemenu();
      this.sztitle();
    end

    function update_sztypemenu(this)
      switch this.seizure.SeizureType
        case "HYP"
          this.menu.hyp.Checked = 'on';
          this.menu.lvf.Checked = 'off';
          this.menu.unc.Checked = 'off';
        case "LVF"
          this.menu.hyp.Checked = 'off';
          this.menu.lvf.Checked = 'on';
          this.menu.unc.Checked = 'off';
        case "Unclear"
          this.menu.hyp.Checked = 'off';
          this.menu.lvf.Checked = 'off';
          this.menu.unc.Checked = 'on';
        otherwise
          this.menu.hyp.Checked = 'off';
          this.menu.lvf.Checked = 'off';
          this.menu.unc.Checked = 'off';
      end
    end
    
    function szdelete(this,~,~)
      action = questdlg('Delete seizure?','Delete','Delete','Cancel','Cancel');
      if strcmp(action,'Delete')
        this.seizure(1,:) = [];
        this.finalize();
      end
    end
    
    function finalize(this,~,~)
      for jj = 1:numel(this.ax)
        set(this.ax(jj),'ContextMenu', []);
      end
      this.fig.WindowStyle = 'normal';
      closereq();
    end    

  end
  
end