function fig = plot_powerstep(figtitle, pstep)

cfg = pstep.cfg;
pp  = pstep.summary.power__V/10*cfg.expcfg.MaxPower__mA;
nchan = cfg.nchan;

phsr = {};
if ~isempty(cfg.PHSRC)
  phsr = pstep.summary.Properties.VariableNames;
  phsr = phsr(startsWith(phsr,{'Fi','PM01','ADC4'}));
  phsr = cellfun(@(x) strtok(x,'_'), phsr, 'UniformOutput', false);
end

fig(1) = plot_eeg();

if ~isempty(cfg.PHOTOM)
  fig(2) = plot_photom();
end

if isfield(pstep, 'hasThresholdAnalysis') && pstep.hasThresholdAnalysis
  fig(end+1) = plot_opd();
end




%%

function fig = plot_eeg()

  nrows = nchan;
  if ~isempty(phsr)
    nrows = max(nrows, numel(phsr)+1);
  end

  fig = figure;
  pos = get(fig,'Position');
  postop = pos(2) + pos(4);
  pos(3) = 1.5*pos(3);
  pos(4) = max(0.6,min(nrows*0.4,4))*pos(4);
  pos(2) = postop - pos(4);
  set(fig,'Position',pos);

  tiles = tiledlayout(nrows,6,'TileSpacing','tight');
  title(tiles, figtitle, 'interpreter','none');

  nexttile;
  colororder(flipud(copper(height(pstep.summary))))
  xx = 1000 * cfg.sniprange.eeg / cfg.fs__hz.eeg;
  plot(xx, pstep.summary.mean_stim__V/10 * cfg.expcfg.MaxPower__mA)
  ylabel('mA')
  title('Stim')
  xlim(cfg.eegsnip__ms);
  set(gca,'XTickLabel',{});

  for ii = 1:nchan
    chanstr     = ['Ch',num2str(ii)];
    mean_snip   = ['mean_',chanstr,'_snip__V'];
    armean_snip = ['mean_ar',chanstr,'_snip__V'];
    abs_snip    = ['ar',chanstr,'_maxabs__V'];

    if isfield(cfg.expcfg,chanstr) && ~isempty(cfg.expcfg.(chanstr))
      chantitle = sprintf('%s (%s)', chanstr, cfg.expcfg.(chanstr));
    else
      chantitle = chanstr;
    end
    
    nexttile(6*(ii-1)+2);
    plot(xx, 1e6 * pstep.summary.(mean_snip));
    xlim(cfg.eegsnip__ms);
    if ii == 1
      set(gca,'XTickLabel',{});
      title(sprintf('%s oPD (avg of %d)',chantitle, median(pstep.summary.GroupCount)));
    elseif ii == nchan
      title(chantitle)  
      ylabel('uV')
      xlabel('ms');
    else
      set(gca,'XTickLabel',{});
      title(chantitle)    
    end


    nexttile(6*(ii-1)+3);
    plot(xx, 1e6 * pstep.summary.(armean_snip));
    xlim(cfg.eegsnip__ms);
    if ii == 1
      set(gca,'XTickLabel',{});
      title('AR decorrelated');
    elseif ii == nchan
      title(chantitle)  
      ylabel('uV')
      xlabel('ms');
    else
      set(gca,'XTickLabel',{});
      title(chantitle)    
    end

    nexttile(6*(ii-1)+4);
    imagesc(pp, xx, 1e6 * pstep.summary.(armean_snip)');
    axis('xy');
    colormap(gca,inferno);
    if ii == 1
      set(gca,'XTickLabel',{});
      title(sprintf('AR (avg of %d)',median(pstep.summary.GroupCount)));
    elseif ii == nchan
      ylabel('ms')
      xlabel('mA');
    else
      set(gca,'XTickLabel',{});    
    end

    ax = nexttile(6*(ii-1)+5);
    scatter(pp,1e6*pstep.summary.(abs_snip),30,pstep.summary.power__V,'filled');
    if ismember('fit_maxabsV',pstep.chtable.Properties.VariableNames)
      fx = xlim(ax)*10/cfg.expcfg.MaxPower__mA;
      fx = linspace(0, fx(2), 101);
      hold on
      plot(fx/10*cfg.expcfg.MaxPower__mA,1e6*pstep.chtable.fit_maxabsV{chanstr}(fx),'k');
    end
    grid on
    colormap(ax, flipud(copper(height(pstep.summary))))
    if ii == 1
      set(gca,'XTickLabel',{});
      title('Response curves');
    elseif ii == nchan
      ylabel('oPD (uV)');
      xlabel('LED output (mA)')
    else
      set(gca,'XTickLabel',{});  
    end

    ax = nexttile(6*(ii-1)+6);
    if cfg.expcfg.MeasuredPower__mW
      scatter(pstep.summary.power__mW,1e6*pstep.summary.(abs_snip),30,pstep.summary.power__V,'filled');
      if ismember('fit_maxabsW',pstep.chtable.Properties.VariableNames)
        hold on
        fx = xlim(ax);
        fx = linspace(0, fx(2), 101);
        plot(fx,1e6*pstep.chtable.fit_maxabsW{chanstr}(fx),'k');
      end
      grid on
      colormap(ax, flipud(copper(height(pstep.summary))))
      if ii == nchan
        ylabel('oPD (uV)');      
        xlabel('Stim Power (mW)')
      else
        set(gca,'XTickLabel',{});      
      end
    end
  end

  if ~isempty(phsr)
    roff = nrows - numel(phsr) - 1;
    for mm = 1:numel(phsr)
      chstr = phsr{mm};
      if startsWith(chstr,'Fi')
        chstr = [phsr{mm}(1:3),'r'];
      end
      xx = 1000 * cfg.sniprange.(chstr) / cfg.fs__hz.(chstr);
      mean_snip = ['mean_',phsr{mm},'_snip__V'];
      nexttile(6*(mm+roff)+1);
      plot(xx, pstep.summary.(mean_snip));
      ylabel('V')
      xlim(cfg.eegsnip__ms);
      if mm == numel(phsr)
        xlabel('ms');
      else
        set(gca,'XTickLabel',{});
      end
      title(phsr{mm})
    end
  end

end

function fig = plot_photom()

  nrows = numel(cfg.PHOTOM);

  if ~isempty(phsr)
    nrows = nrows + numel(phsr);
  end

  fig = figure;
  pos = get(fig,'Position');
  postop = pos(2) + pos(4);
  pos(3) = 1.5*pos(3);
  pos(4) = max(0.6,min(nrows*0.4,4))*pos(4);
  pos(2) = postop - pos(4);
  set(fig,'Position',pos);

  tiles = tiledlayout(nrows,5,'TileSpacing','tight');
  title(tiles, figtitle, 'interpreter','none');

  nexttile;
  colororder(flipud(copper(height(pstep.summary))))
  xx = 1000 * cfg.sniprange.eeg / cfg.fs__hz.eeg;
  plot(xx, pstep.summary.mean_stim__V/10 * cfg.expcfg.MaxPower__mA)
  ylabel('mA')
  title('Stim')
  xlim(cfg.photomsnip__ms);
  set(gca,'XTickLabel',{});

  if ~isempty(cfg.PHOTOM)
    xx = 1000 * cfg.sniprange.photom / cfg.fs__hz.photom;
    for mm = 1:numel(cfg.PHOTOM)
  
      chanstr   = cfg.PHOTOM{mm};
      mean_snip = ['mean_',chanstr,'_snip__V'];
      abs_snip  = [chanstr,'_maxabs__V'];
  
      nexttile(5*(mm-1)+2);
      plot(xx, pstep.summary.(mean_snip));
      xlim(cfg.photomsnip__ms);
      title(chanstr)
      if isempty(phsr) && mm == numel(cfg.PHOTOM)
        ylabel('V')
        xlabel('ms');
      else
        set(gca,'XTickLabel',{});
      end
  
      nexttile(5*(mm-1)+3);
      imagesc(pp, xx, pstep.summary.(mean_snip));
      axis('xy');
      colormap(gca,inferno);
      if isempty(phsr) && mm == numel(cfg.PHOTOM)
        ylabel('ms')
        xlabel('mA');
      else
        set(gca,'XTickLabel',{});
      end
      
      ax = nexttile(5*(mm-1)+4);
      scatter(pp,pstep.summary.(abs_snip),30,pstep.summary.power__V,'filled');
      if ismember('fit_maxabsV',pstep.chtable.Properties.VariableNames)
        fx = xlim(ax)*10/cfg.expcfg.MaxPower__mA;
        fx = linspace(0, fx(2), 101);
        hold on
        plot(fx/10*cfg.expcfg.MaxPower__mA,pstep.chtable.fit_maxabsV{chanstr}(fx),'k');    
      end
      grid on
      colormap(ax, flipud(copper(height(pstep.summary))))
      if isempty(phsr) && mm == numel(cfg.PHOTOM)
        ylabel('oPD (V)');
        xlabel('LED output (mA)')
      else
        set(gca,'XTickLabel',{});
      end
      
      ax = nexttile(5*(mm-1)+5);
      if cfg.expcfg.MeasuredPower__mW
        scatter(pstep.summary.power__mW,pstep.summary.(abs_snip),30,pstep.summary.power__V,'filled');
        if ismember('fit_maxabsW',pstep.chtable.Properties.VariableNames)
          hold on
          fx = xlim(ax);
          fx = linspace(0, fx(2), 101);
          plot(fx,pstep.chtable.fit_maxabsW{chanstr}(fx),'k');
        end
        grid on
        colormap(ax, flipud(copper(height(pstep.summary))))
        if isempty(phsr) && mm == numel(cfg.PHOTOM)
          ylabel('oPD (V)');
          xlabel('Stim Power (mW)');
        else
          set(gca,'XTickLabel',{});
        end
      end
    end
  end


  if ~isempty(phsr)
    roff = numel(cfg.PHOTOM) - 1;
    for mm = 1:numel(phsr)
      chstr = phsr{mm};
      if startsWith(chstr,'Fi')
        chstr = [phsr{mm}(1:3),'r'];
      end
      xx = 1000 * cfg.sniprange.(chstr) / cfg.fs__hz.(chstr);

      mean_snip = ['mean_',phsr{mm},'_snip__V'];
      abs_snip  = [phsr{mm},'_maxabs__V'];

      nexttile(5*(mm+roff)+2);
      plot(xx, pstep.summary.(mean_snip));
      ylabel('V')
      xlim(cfg.photomsnip__ms);
      if mm == numel(phsr)
        xlabel('ms');
      else
        set(gca,'XTickLabel',{});
      end
      title(phsr{mm})

      nexttile(5*(mm+roff)+3);
      imagesc(pp, xx, pstep.summary.(mean_snip));
      axis('xy');
      ylabel('ms')
      colormap(gca,inferno);
      if mm == numel(phsr)
        xlabel('mA');
      else
        set(gca,'XTickLabel',{});
      end
      
      ax = nexttile(5*(mm+roff)+4);
      scatter(pp,pstep.summary.(abs_snip),30,pstep.summary.power__V,'filled');
      if ismember('fit_maxabsV',pstep.chtable.Properties.VariableNames)
        fx = xlim(ax)*10/cfg.expcfg.MaxPower__mA;
        fx = linspace(0, fx(2), 101);
        hold on
        plot(fx/10*cfg.expcfg.MaxPower__mA,pstep.chtable.fit_maxabsV{chanstr}(fx),'k');    
      end
      grid on
      ylabel('oPD (V)');
      colormap(ax, flipud(copper(height(pstep.summary))))
      if mm == numel(phsr)
        xlabel('LED output (mA)')
      else
        set(gca,'XTickLabel',{});
      end
      
      ax = nexttile(5*(mm+roff)+5);
      if cfg.expcfg.MeasuredPower__mW
        scatter(pstep.summary.power__mW,pstep.summary.(abs_snip),30,pstep.summary.power__mW,'filled');
        if ismember('fit_maxabsW',pstep.chtable.Properties.VariableNames)
          hold on
          fx = xlim(ax);
          fx = linspace(0, fx(2), 101);
          plot(fx,pstep.chtable.fit_maxabsW{chanstr}(fx),'k');
        end
        grid on
        ylabel('oPD (V)');
        colormap(ax, flipud(copper(height(pstep.summary))))
        if mm == numel(phsr)
          xlabel('Stim Power (mW)');
        else
          set(gca,'XTickLabel',{});
        end
      end
    end
  end
  
end

  function fig = plot_opd()
    
    st = sortrows(pstep.sniptable,'power__V');
    xx = unique(st.power__V);
    xx = linspace(xx(1),xx(end) + xx(2), height(st));

    fig = figure;
    T = tiledlayout(pstep.cfg.nchan,5,'TileSpacing','tight');
    title(T, 'Klorig Threshold Analysis');

    for ii = 1:pstep.cfg.nchan
      
      % All pulses sorted by power level
      nexttile;
      chstr   = ['Ch',num2str(ii)];
      snipstr = [chstr,'_snip__V'];
      imagesc(xx,pstep.ts__ms.eeg,1e6*st.(snipstr)');
      axis xy
      colorbar;
      ylabel('ms');
%       set(gca,'XTick',unique(st.power__V));
      if ii == pstep.cfg.nchan
        xlabel('Driving Voltage (V)');
      end
      if ii == 1
        title([chstr,': Snips']);
      else
        title(chstr);
      end
      
      % 2nd derivative RMS
      nexttile;
      dat  = st.([chstr,'_d2rms'])';
      cmax = min(3*pstep.chtable.fit_d2maxrms{chstr}(Inf), max(dat(:)));
      clim = [0 cmax];
      imagesc(xx,pstep.ts__ms.eeg,dat,clim);
      hold on
      plot(xx([1 end]), cfg.d2rms.win__ms(1)*[1 1], 'g:');
      plot(xx([1 end]), cfg.d2rms.win__ms(2)*[1 1], 'g:');
      axis xy
      colorbar
%       set(gca,'XTick',unique(st.power__V));
      ylabel('ms');
      if ii == pstep.cfg.nchan
        xlabel('Driving Voltage (V)');
      end
      if ii == 1
        title('2nd deriv RMS');
      end
      
      % Maximum RMS within window
      nexttile
      maxrms = st.([chstr,'_d2maxrms']);
      plot(xx,maxrms,'.');
      hold on
      plot(xx,pstep.chtable.fit_d2maxrms{chstr}(st.power__V));
      plot(xx([1 end]), pstep.chtable.d2maxrms_thresh(chstr)*[1 1],'g');
%       set(gca,'XTick',unique(st.power__V));
      xlim([0 xx(end)]);
      ylabel('rms');
      if ii == pstep.cfg.nchan
        xlabel('Driving Voltage (V)');
      end
      if ii == 1
        title(sprintf('Max RMS [%d-%d] ms', cfg.d2rms.win__ms(1), cfg.d2rms.win__ms(2)));
      end
      
      % oPD probability vs driving voltage
      nexttile;      
      popd  = pstep.summary.([chstr,'_prob_opd']);
      popd0 = pstep.summary.([chstr,'_prob_opd_adj']);
      pV    = pstep.summary.power__V;
      plot(pV,popd0,'.','MarkerSize',15);
      hold on
      pp = linspace(0,pV(end),100);
      plot(pp,pstep.chtable.fit_popdV{chstr}(pp),'LineWidth',2);
      h = plot(pV,popd,'Color',[0.7 0.7 0.7],'LineWidth',1);
      uistack(h,'bottom');
      plot([0 pV(end)],[0.5 0.5],'k:');
      text(pV(end),0.5, ...
        sprintf('V_{50} = %.2f',pstep.chtable.prob_opd_thresh__V(chstr)), ...
        'HorizontalAlignment','right','VerticalAlignment','bottom','FontSize',8);
      ylabel('P(oPD|I)');
      ylim([0 1]);
      xlim([0 pV(end)]);
      box off
      if ii == pstep.cfg.nchan
        xlabel('Driving Voltage (V)');
      end
      if ii == 1
        title('oPD probability');
      end

      % oPD probability vs light power
      nexttile;      
      popd  = pstep.summary.([chstr,'_prob_opd']);
      popd0 = pstep.summary.([chstr,'_prob_opd_adj']);
      pW    = pstep.summary.power__mW;
      if max(pW) > 0
        plot(pW,popd0,'.','MarkerSize',15);
        hold on
        pp = linspace(0,pW(end),100);
        plot(pp,pstep.chtable.fit_popdW{chstr}(pp),'LineWidth',2);
        h = plot(pW,popd,'Color',[0.7 0.7 0.7],'LineWidth',1);
        uistack(h,'bottom');
        plot([0 pW(end)],[0.5 0.5],'k:');
        text(pW(end),0.5, ...
          sprintf('mW_{50} = %.2f',pstep.chtable.prob_opd_thresh__mW(chstr)), ...
          'HorizontalAlignment','right','VerticalAlignment','bottom','FontSize',8);
        ylabel('P(oPD|I)');
        ylim([0 1]);
        xlim([0 max(pW)]);
        box off
        if ii == pstep.cfg.nchan
          xlabel('Light Power (mW)');
        end
      end
      
    end

    colormap('inferno');    
    
  end

end