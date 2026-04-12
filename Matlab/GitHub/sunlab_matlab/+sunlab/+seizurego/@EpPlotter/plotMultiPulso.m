function H = plotMultiPulso(me, ax, pulsogram, cfg)

  if isempty(pulsogram)
    cla(ax);
    ax.UserData  = [];    
    H.markers    = [];
    return;
  end

  if ~isfield(cfg,'sniplen__ms')
    cfg.sniplen__ms = 50;
  end
  
  fspacing__ms = cfg.sniplen__ms/40;
  [~,fspacing] = min(abs(pulsogram.pulseT__ms - fspacing__ms));
  fmask     = pulsogram.pulseT__ms <= cfg.sniplen__ms;
  flast     = find(fmask,1,'last');
  foffset   = pulsogram.pulseT__ms(flast+fspacing);

  [nCh, nF, nT]  = size(pulsogram.psnip);
  ch_offset = foffset*(0:(nCh-1));
  pulsogram.pulseT__ms = pulsogram.pulseT__ms(1:(flast+fspacing));
  [XX,YY] = meshgrid(ch_offset,pulsogram.pulseT__ms);  
  pulsogram.pulseT__ms = XX(:)+YY(:);

%   rms = sqrt(mean(pulsogram.psnip(:).^2));
%   clim = [-7 7]*rms;
  eeg_scale  = 1e6;
  clim       = 500*[-1 1];
  
  pulsogram.psnip = pulsogram.psnip(:,fmask,:);
  pulsogram.psnip(:,end+1:end+fspacing,:) = nan;
  pulsogram.psnip = permute(pulsogram.psnip(end:-1:1,:,:), [2 1 3]);
  pulsogram.psnip = reshape(pulsogram.psnip, [], nT);
    
  H.pulsoplot = imagesc(ax, pulsogram.pulseOn__sec, pulsogram.pulseT__ms, eeg_scale*pulsogram.psnip, clim);
  yl = [0 foffset*nCh-fspacing__ms];

  colormap(ax, inferno)
  axis(ax,'xy');
  ylim(ax,yl);
  chanlabel  = arrayfun(@(x) ['Ch',num2str(x)], nCh:-1:1, 'UniformOutput', false);
  set(ax, 'YTick', cfg.sniplen__ms/2+ch_offset, 'YTickLabel', chanlabel);
  H.markers   = me.plotMarkers(ax, 0, ax.YLim);
  H.ch_offset = ch_offset;
  H.scale     = clim(2);

  ax.UserData = H;
  
end