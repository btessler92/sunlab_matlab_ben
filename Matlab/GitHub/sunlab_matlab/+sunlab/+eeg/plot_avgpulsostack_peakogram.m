function plot_avgpulsostack_peakogram(files, cfg)
%% 

cmap = tab20(20);

  fig = figure;
  fig.Position(3) = 1.45*fig.Position(3);

  % Locate peaks
  psnip = cell(height(DATA),1);
  for ii = 1:numel(psnip)
    P = DATA.sa_pulsogram{ii};
    ymask = P.pulseT__ms < 60;
    xmask = P.pulseOn__sec >= 0 & P.pulseOn__sec < 600;
    psnip{ii} = P.psnip(:,ymask,xmask);
    rmask = P.pulseOn__sec < 0;
    rstd  = std(P.psnip(:,:,rmask),[],[2 3]);
    psnip{ii} = psnip{ii} ./ rstd;
  end
  psnip  = cat(4,psnip{:});
  mpsnip = mean(psnip,4);
  % mpsnip = smoothdata(mpsnip,3,'gaussian',3);

  pulseT = P.pulseT__ms(ymask);
  xT     = P.pulseOn__sec(xmask);

  nexttile
  hold on
  warning off
  sh = [];
  for cc = 1:numel(CH_ORDER)

    ppkLocs = cell(size(mpsnip,3),1);
    npkLocs = cell(size(mpsnip,3),1);

    for tt = 1:size(mpsnip,3)

      mpavg_ = squeeze(mpsnip(CH_ORDER(cc),:,tt));
  
      % Find peaks
      [ppks,plocs,pwid,pprrom] = findpeaks( mpavg_,'MinPeakHeight',1,'MinPeakDistance',7);
      [npks,nlocs,nwid,nprrom] = findpeaks(-mpavg_,'MinPeakHeight',1,'MinPeakDistance',7);

      ppkLocs{tt} = [xT(tt)*ones(numel(plocs),1), pulseT(plocs)', (1:numel(plocs))', ppks(:), pwid(:), pprrom(:)];
      npkLocs{tt} = [xT(tt)*ones(numel(nlocs),1), pulseT(nlocs)', (1:numel(nlocs))', npks(:), nwid(:), nprrom(:)];
      
    end
    ppkLocs = cat(1, ppkLocs{:});
    npkLocs = cat(1, npkLocs{:});
    
    pksize  = quantile([ppkLocs(:,6);npkLocs(:,6)], 0.9);
    ppkLocs(:,end+1) = ppkLocs(:,6) / pksize;
    npkLocs(:,end+1) = npkLocs(:,6) / pksize;
    ppkmask = ppkLocs(:,end) >= 0.2;
    npkmask = npkLocs(:,end) >= 0.2;
    sh(1,cc) = scatter(ppkLocs(ppkmask,1),ppkLocs(ppkmask,2),2*ppkLocs(ppkmask,end).^2,cmap(cc,:).^1.2,'^','filled');
    sh(2,cc) = scatter(npkLocs(npkmask,1),npkLocs(npkmask,2),2*npkLocs(npkmask,end).^2,cmap(cc,:).^0.4,'v','filled');


  end
  warning on  
  xline(SEG_TIMES,'w');
  xlim([-50 500])
  set(gca, 'Color', 'k', 'XTick',SEG_TIMES,'XTickLabel',SEG_LABELS);
  ylabel('Pulse time (ms)')
  title('Peaks')
  legstr1 = string(CH_LABELS) + " Pos Peaks";
  legstr2 = string(CH_LABELS) + " Neg Peaks";
  legstr  = [legstr1; legstr2];
  legend(sh(:),legstr(:),'Color','w','Location','NorthWestOutside')
