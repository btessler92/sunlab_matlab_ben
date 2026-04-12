function fig = plot_stepopto(figtitle, pstep)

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

  tiles = tiledlayout(nrows,5,'TileSpacing','tight');
  title(tiles, figtitle, 'interpreter','none');

  nexttile;
  colororder(jet(height(pstep.summary)))
  xx = 1000 * cfg.sniprange.eeg / cfg.fs__hz.eeg;
  plot(xx, pstep.summary.mean_stim__V/10 * cfg.expcfg.MaxPower__mA)
  ylabel('mA')
  title('Stim')
  xlim(cfg.eegsnip__ms);
  set(gca,'XTickLabel',{});

  for ii = 1:nchan
    chanstr   = ['Ch',num2str(ii)];
    mean_snip = ['mean_',chanstr,'_snip__V'];
    abs_snip  = [chanstr,'_maxabs__V'];

    nexttile(5*(ii-1)+2);
    plot(xx, 1e6 * pstep.summary.(mean_snip));
    xlim(cfg.eegsnip__ms);
    if ii == nchan
      title(chanstr)  
      ylabel('uV')
      xlabel('ms');
    elseif ii == 1
      set(gca,'XTickLabel',{});
      title(sprintf('Ch1 oPD (avg of %d)',median(pstep.summary.GroupCount)));
    else
      set(gca,'XTickLabel',{});
      title(chanstr)    
    end

    nexttile(5*(ii-1)+3);
    imagesc(pp, xx, 1e6 * pstep.summary.(mean_snip)');
    axis('xy');
    colormap(gca,inferno);
    if ii == nchan
      ylabel('ms')
      xlabel('mA');
    elseif ii == 1
      set(gca,'XTickLabel',{});
      title(sprintf('oPD (avg of %d)',median(pstep.summary.GroupCount)));
    else
      set(gca,'XTickLabel',{});    
    end

    ax = nexttile(5*(ii-1)+4);
    scatter(pp,1e6*pstep.summary.(abs_snip),30,pstep.summary.power__V,'filled');
    if isfield(pstep,'respfitV')
      fx = xlim(ax)*10/cfg.expcfg.MaxPower__mA;
      fx = linspace(0, fx(2), 101);
      hold on
      plot(fx/10*cfg.expcfg.MaxPower__mA,1e6*pstep.respfitV.(abs_snip)(fx),'k');
    end
    grid on
    colormap(ax, jet(height(pstep.summary)))
    if ii == nchan
      ylabel('oPD (uV)');
      xlabel('LED output (mA)')
    elseif ii == 1
      set(gca,'XTickLabel',{});
      title('Response curves');
    else
      set(gca,'XTickLabel',{});  
    end

    ax = nexttile(5*(ii-1)+5);
    if cfg.expcfg.MeasuredPower__mW
      scatter(pstep.summary.power__mW,1e6*pstep.summary.(abs_snip),30,pstep.summary.power__mW,'filled');
      if isfield(pstep,'respfitW')
        hold on
        fx = xlim(ax);
        fx = linspace(0, fx(2), 101);
        plot(fx,1e6*pstep.respfitW.(abs_snip)(fx),'k');
      end
      grid on
      colormap(ax, jet(height(pstep.summary)))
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
      nexttile(5*(mm+roff)+1);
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
  colororder(jet(height(pstep.summary)))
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
      if isfield(pstep,'respfitV')
        fx = xlim(ax)*10/cfg.expcfg.MaxPower__mA;
        fx = linspace(0, fx(2), 101);
        hold on
        plot(fx/10*cfg.expcfg.MaxPower__mA,pstep.respfitV.(abs_snip)(fx),'k');    
      end
      grid on
      colormap(ax, jet(height(pstep.summary)))
      if isempty(phsr) && mm == numel(cfg.PHOTOM)
        ylabel('oPD (V)');
        xlabel('LED output (mA)')
      else
        set(gca,'XTickLabel',{});
      end
      
      ax = nexttile(5*(mm-1)+5);
      if cfg.expcfg.MeasuredPower__mW
        scatter(pstep.summary.power__mW,pstep.summary.(abs_snip),30,pstep.summary.power__mW,'filled');
        if isfield(pstep,'respfitW')
          hold on
          fx = xlim(ax);
          fx = linspace(0, fx(2), 101);
          plot(fx,pstep.respfitW.(abs_snip)(fx),'k');
        end
        grid on
        colormap(ax, jet(height(pstep.summary)))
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
      if isfield(pstep,'respfitV')
        fx = xlim(ax)*10/cfg.expcfg.MaxPower__mA;
        fx = linspace(0, fx(2), 101);
        hold on
        plot(fx/10*cfg.expcfg.MaxPower__mA,pstep.respfitV.(abs_snip)(fx),'k');    
      end
      grid on
      ylabel('oPD (V)');
      colormap(ax, jet(height(pstep.summary)))
      if mm == numel(phsr)
        xlabel('LED output (mA)')
      else
        set(gca,'XTickLabel',{});
      end
      
      ax = nexttile(5*(mm+roff)+5);
      if cfg.expcfg.MeasuredPower__mW
        scatter(pstep.summary.power__mW,pstep.summary.(abs_snip),30,pstep.summary.power__mW,'filled');
        if isfield(pstep,'respfitW')
          hold on
          fx = xlim(ax);
          fx = linspace(0, fx(2), 101);
          plot(fx,pstep.respfitW.(abs_snip)(fx),'k');
        end
        grid on
        ylabel('oPD (V)');
        colormap(ax, jet(height(pstep.summary)))
        if mm == numel(phsr)
          xlabel('Stim Power (mW)');
        else
          set(gca,'XTickLabel',{});
        end
      end
    end
  end
  
end

end