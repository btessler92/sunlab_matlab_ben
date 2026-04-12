function fig = plot_hfo_summary(figtitle, seizures, cfg)

  %%
  lvfSz = seizures.SeizureType == "LVF";
  hypSz = seizures.SeizureType == "HYP";
  binsz = 0.5;
  pcbinsz = 1;

  sz2  = table();
  tt   = cfg.seizurerange__sec(1):binsz:cfg.seizurerange__sec(2);
  pc   = -50:pcbinsz:150;
  preT = tt >= -10 & tt <= 0;
  warning off
  for ii = 1:height(seizures)
    % FIXME: add this to seizurego
    seizures.HFOlist.ripple{ii}.normstart__pc = ...
      100 * seizures.HFOlist.ripple{ii}.start__sec / seizures.Duration__sec(ii);
    seizures.HFOlist.frip{ii}.normstart__pc = ...
      100 * seizures.HFOlist.frip{ii}.start__sec / seizures.Duration__sec(ii); 
    
    sz2.ripp(ii,:) = hist(seizures.HFOlist.ripple{ii}.start__sec, tt);
    sz2.frip(ii,:) = hist(seizures.HFOlist.frip{ii}.start__sec,   tt);
    sz2.ripp_nono(ii,:) = hist(seizures.HFOlist.ripple{ii}.start__sec(~seizures.HFOlist.ripple{ii}.overlap), tt);
    sz2.frip_nono(ii,:) = hist(seizures.HFOlist.frip{ii}.start__sec(~seizures.HFOlist.frip{ii}.overlap),     tt);
    sz2.normripp(ii,:) = hist(seizures.HFOlist.ripple{ii}.normstart__pc, pc);
    sz2.normfrip(ii,:) = hist(seizures.HFOlist.frip{ii}.normstart__pc,   pc);
    sz2.normripp_nono(ii,:) = hist(seizures.HFOlist.ripple{ii}.normstart__pc(~seizures.HFOlist.ripple{ii}.overlap), pc);
    sz2.normfrip_nono(ii,:) = hist(seizures.HFOlist.frip{ii}.normstart__pc(~seizures.HFOlist.frip{ii}.overlap),     pc);
    
    pcbinsz_ = seizures.Duration__sec(ii) / 100 * pcbinsz;
    sz2.normripp(ii,:) = sz2.normripp(ii,:) / pcbinsz_;
    sz2.normfrip(ii,:) = sz2.normfrip(ii,:) / pcbinsz_;
    sz2.normripp_nono(ii,:) = sz2.normripp_nono(ii,:) / pcbinsz_;
    sz2.normfrip_nono(ii,:) = sz2.normfrip_nono(ii,:) / pcbinsz_;

    sz2.preripp(ii)      = mean(sz2.ripp(ii,preT));
    sz2.preripp_nono(ii) = mean(sz2.ripp_nono(ii,preT));
    sz2.prefrip(ii)      = mean(sz2.frip(ii,preT));
    sz2.prefrip_nono(ii) = mean(sz2.frip_nono(ii,preT));
    
  end
  warning on
  sz2.ripp = sz2.ripp / binsz;
  sz2.frip = sz2.frip / binsz;
   
  %%
  fig   = figure;
  tiles = tiledlayout(4,9,'tileSpacing','compact');
  cmap.lines = lines(7);
  cmap.hyp   = cmap.lines(1,:);
  cmap.lvf   = cmap.lines(2,:);
  cmap.hypo  = [0.6 0.6 1];
  cmap.lvfo  = [1 0.6 0.6];
  
  ax = nan(4,5);
  for ii = 1:4
    row = (ii-1) * 9;
    ax(ii,1) = nexttile(row+1,[1 3]);
    ax(ii,2) = nexttile(row+4,[1 3]);
    ax(ii,3) = nexttile(row+7);
    ax(ii,4) = nexttile(row+8);
    ax(ii,5) = nexttile(row+9);
  end
  
  
  %% Ripples
  
  % peri-onset
  axes(ax(1,1));
  hc = mean(sz2.ripp(hypSz,:),1);
  plot(tt, hc, 'Color', cmap.hyp, 'LineWidth', 2);
  hold on
  plot(nan, nan, 'Color', cmap.hypo, 'LineWidth', 2);
  hc = mean(sz2.ripp(lvfSz,:),1);
  plot(tt, hc, 'Color', cmap.lvf, 'LineWidth', 2);
  plot(nan, nan, 'Color', cmap.lvfo, 'LineWidth', 2);
  ylabel('evts/s');
  legend('HYP','HYP (non-overlap)','LVF','LVF (non-overlap)','Location','WestOutside');
  title('Ripples');
  xlim([-20 40]);

  % ictal progression
  axes(ax(1,2));
  hc = mean(sz2.normripp(hypSz,:),1);
  plot(pc, hc, 'Color', cmap.hyp, 'LineWidth', 2);
  hold on
  hc = mean(sz2.normripp(lvfSz,:),1);
  plot(pc, hc, 'Color', cmap.lvf, 'LineWidth', 2);
  xlim([-20 120]);

  % pre-ictal avg
  axes(ax(1,3));
  m1 = mean(sz2.preripp(hypSz));
  m2 = mean(sz2.preripp(lvfSz));
  s1 = std(sz2.preripp(hypSz));
  s2 = std(sz2.preripp(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hyp);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvf);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
  title('Average Pre-Ictal Rate')
  
  % ictal avg
  axes(ax(1,4));
  m1 = mean(seizures.HFOcount.ripple_all__hz(hypSz));
  m2 = mean(seizures.HFOcount.ripple_all__hz(lvfSz));
  s1 = std(seizures.HFOcount.ripple_all__hz(hypSz));
  s2 = std(seizures.HFOcount.ripple_all__hz(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hyp);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvf);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
  title('Average Ictal Rate')

  % non-stim ictal avg
  axes(ax(1,5));
  m1 = mean(seizures.HFOcountSF.ripple_all__hz(hypSz));
  m2 = mean(seizures.HFOcountSF.ripple_all__hz(lvfSz));
  s1 = std(seizures.HFOcountSF.ripple_all__hz(hypSz));
  s2 = std(seizures.HFOcountSF.ripple_all__hz(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hyp);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvf);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
  title({'Average Ictal Rate','(stim-free)'})

  % peri-onset
  axes(ax(2,1));
  hc = mean(sz2.ripp_nono(hypSz,:),1);
  plot(tt, hc, 'Color', cmap.hypo, 'LineWidth', 2);
  hold on
  hc = mean(sz2.ripp_nono(lvfSz,:),1);
  plot(tt, hc, 'Color', cmap.lvfo, 'LineWidth', 2);
  ylabel('evts/s');
  title('Ripples (non-overlap)');
  xlim([-20 40]);

  % ictal progression
  axes(ax(2,2));
  hc = mean(sz2.normripp_nono(hypSz,:),1);
  plot(pc, hc, 'Color', cmap.hypo, 'LineWidth', 2);
  hold on
  hc = mean(sz2.normripp_nono(lvfSz,:),1);
  plot(pc, hc, 'Color', cmap.lvfo, 'LineWidth', 2);
  xlim([-20 120]);
  
  % pre-ictal avg
  axes(ax(2,3));
  m1 = mean(sz2.preripp_nono(hypSz));
  m2 = mean(sz2.preripp_nono(lvfSz));
  s1 = std(sz2.preripp_nono(hypSz));
  s2 = std(sz2.preripp_nono(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hypo);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvfo);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
    
  % ictal avg
  axes(ax(2,4));
  m1 = mean(seizures.HFOcount.ripple_nono__hz(hypSz));
  m2 = mean(seizures.HFOcount.ripple_nono__hz(lvfSz));
  s1 = std(seizures.HFOcount.ripple_nono__hz(hypSz));
  s2 = std(seizures.HFOcount.ripple_nono__hz(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hypo);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvfo);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});

  % non-stim ictal avg
  axes(ax(2,5));
  m1 = mean(seizures.HFOcountSF.ripple_nono__hz(hypSz));
  m2 = mean(seizures.HFOcountSF.ripple_nono__hz(lvfSz));
  s1 = std(seizures.HFOcountSF.ripple_nono__hz(hypSz));
  s2 = std(seizures.HFOcountSF.ripple_nono__hz(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hypo);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvfo);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});

  
  %% Fast Ripple
  
  % peri-onset
  axes(ax(3,1));
  hc = mean(sz2.frip(hypSz,:),1);
  plot(tt, hc, 'Color', cmap.hyp, 'LineWidth', 2);
  hold on
  hc = mean(sz2.frip(lvfSz,:),1);
  plot(tt, hc, 'Color', cmap.lvf, 'LineWidth', 2);
  ylabel('evts/s');
  title('Fast Ripples');
  xlim([-20 40]);
  
  % ictal progression
  axes(ax(3,2));
  hc = mean(sz2.normfrip(hypSz,:),1);
  plot(pc, hc, 'Color', cmap.hyp, 'LineWidth', 2);
  hold on
  hc = mean(sz2.normfrip(lvfSz,:),1);
  plot(pc, hc, 'Color', cmap.lvf, 'LineWidth', 2);
  xlim([-20 120]);
  
  % pre-ictal avg
  axes(ax(3,3));
  m1 = mean(sz2.prefrip(hypSz));
  m2 = mean(sz2.prefrip(lvfSz));
  s1 = std(sz2.prefrip(hypSz));
  s2 = std(sz2.prefrip(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hyp);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvf);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
    
  % ictal avg
  axes(ax(3,4));
  m1 = mean(seizures.HFOcount.frip_all__hz(hypSz));
  m2 = mean(seizures.HFOcount.frip_all__hz(lvfSz));
  s1 = std(seizures.HFOcount.frip_all__hz(hypSz));
  s2 = std(seizures.HFOcount.frip_all__hz(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hyp);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvf);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
  
  % non-stim ictal avg
  axes(ax(3,5));
  m1 = mean(seizures.HFOcountSF.frip_all__hz(hypSz));
  m2 = mean(seizures.HFOcountSF.frip_all__hz(lvfSz));
  s1 = std(seizures.HFOcountSF.frip_all__hz(hypSz));
  s2 = std(seizures.HFOcountSF.frip_all__hz(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hyp);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvf);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
  
  % peri-onset
  axes(ax(4,1));
  hc = mean(sz2.frip_nono(hypSz,:),1);
  plot(tt, hc, 'Color', cmap.hypo, 'LineWidth', 2);
  hold on
  hc = mean(sz2.frip_nono(lvfSz,:),1);
  plot(tt, hc, 'Color', cmap.lvfo, 'LineWidth', 2);
  ylabel('evts/s');
  xlabel('seizure time (s)');
  title('Fast Ripples (non-overlap)');
  xlim([-20 40]);
  
  % ictal progression
  axes(ax(4,2));
  hc = mean(sz2.normfrip_nono(hypSz,:),1);
  plot(pc, hc, 'Color', cmap.hypo, 'LineWidth', 2);
  hold on
  hc = mean(sz2.normfrip_nono(lvfSz,:),1);
  plot(pc, hc, 'Color', cmap.lvfo, 'LineWidth', 2);
  ylabel('evts/s');
  xlabel('ictal progression (%)');
  xlim([-20 120]);
  
  % pre-ictal avg
  axes(ax(4,3));
  m1 = mean(sz2.prefrip_nono(hypSz));
  m2 = mean(sz2.prefrip_nono(lvfSz));
  s1 = std(sz2.prefrip_nono(hypSz));
  s2 = std(sz2.prefrip_nono(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hypo);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvfo);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
  
  % ictal avg
  axes(ax(4,4));
  m1 = mean(seizures.HFOcount.frip_nono__hz(hypSz));
  m2 = mean(seizures.HFOcount.frip_nono__hz(lvfSz));
  s1 = std(seizures.HFOcount.frip_nono__hz(hypSz));
  s2 = std(seizures.HFOcount.frip_nono__hz(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hypo);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvfo);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
  
  % non-stim ictal avg
  axes(ax(4,5));
  m1 = mean(seizures.HFOcountSF.frip_nono__hz(hypSz));
  m2 = mean(seizures.HFOcountSF.frip_nono__hz(lvfSz));
  s1 = std(seizures.HFOcountSF.frip_nono__hz(hypSz));
  s2 = std(seizures.HFOcountSF.frip_nono__hz(lvfSz));
  s1 = s1 / sqrt(sum(hypSz));
  s2 = s2 / sqrt(sum(lvfSz));
  bar(1, m1, 'FaceColor', cmap.hypo);
  hold on
  bar(2, m2, 'FaceColor', cmap.lvfo);
  errorbar([1 2], [m1 m2], [s1 s2], 'k.');
  set(gca,'XTick',[1 2],'XTickLabel',{'HYP','LVF'});
  
  
  %%
  title(tiles, figtitle);

  linkaxes(ax(1,:),'y');
  linkaxes(ax(2,:),'y');
  linkaxes(ax(3,:),'y');
  linkaxes(ax(4,:),'y');
  
  pos = get(fig,'Position');
  pos(1) = pos(1) - pos(3);
  pos(3) = 2.5*pos(3);
  pos(2) = pos(2) - pos(4);
  pos(4) = 2*pos(4);
  set(fig,'Position',pos);
  
end