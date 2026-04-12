function H = plotMultiSpectro(me, ax, sbase, cfg)

  if isempty(sbase)
    cla(ax);
    ax.UserData  = [];    
    H.base       = {};  
%     H.rmstim     = {};
    H.markers    = [];
    return;
  end
  
  fspacing__hz = 10;
  [~,fspacing] = min(abs(sbase.spectroF - fspacing__hz));
  fmask     = sbase.spectroF <= 200;
  flast     = find(fmask,1,'last');
  foffset   = sbase.spectroF(flast+fspacing);

  [nF, nT, nCh]  = size(sbase.spectroP);
  ch_offset = foffset*(0:(nCh-1));
  sbase.spectroF = sbase.spectroF(1:(flast+fspacing));
  [XX,YY] = meshgrid(ch_offset,sbase.spectroF);  
  sbase.spectroF = XX(:)+YY(:);
  
  sbase.spectroP = sbase.spectroP(fmask,:,:);
  sbase.spectroP(end+1:end+fspacing,:,:) = nan;
  sbase.spectroP = permute(sbase.spectroP(:,:,end:-1:1), [1 3 2]);
  sbase.spectroP = reshape(sbase.spectroP, [], nT);

%   if ~isempty(srmstim)
%     srmstim.spectroF = sbase.spectroF;
%     srmstim.spectroP = srmstim.spectroP(fmask,:,:);
%     srmstim.spectroP(end+1:end+fspacing,:,:) = nan;
%     srmstim.spectroP = permute(srmstim.spectroP(:,:,end:-1:1), [1 3 2]);
%     srmstim.spectroP = reshape(srmstim.spectroP, [], nT);
%   end
    
%   H.base   = sbase;
%   H.rmstim = srmstim;
  H.spectroplot = imagesc(ax, sbase.spectroT, sbase.spectroF, sbase.spectroP);
  yl = [0 foffset*nCh-fspacing__hz];

  colormap(ax, jet)
  axis(ax,'xy');
  ylim(ax,yl);
  ylabel(ax,'Frequency')
  chanlabel  = arrayfun(@(x) ['Ch',num2str(x)], nCh:-1:1, 'UniformOutput', false);
  set(ax, 'YTick', 200+ch_offset, 'YTickLabel', chanlabel);
  H.markers = me.plotMarkerLines(ax, ylim(ax));

  ax.UserData = H;
  ax.CLim = quantile(sbase.spectroP(:),[0.1 0.999]); 
end