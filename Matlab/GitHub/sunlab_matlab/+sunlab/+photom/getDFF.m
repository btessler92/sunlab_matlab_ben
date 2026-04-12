function dff = getDFF(phstream, cfg)
%% dff = getDFF(phstream, cfg)
%     cfg.Fmovemedian__s

  dff         = struct();
  dff.fs__hz  = phstream.fs;
  dff.Fsmooth = round(cfg.Fmovemedian__s * dff.fs__hz);
  dff.F       = movmedian(phstream.data', dff.Fsmooth)';
  dff.dF      = phstream.data ./ dff.F;
  dff.ts__sec = (0:(numel(dff.dF)-1)) / dff.fs__hz;
  
  if isfield(phstream,'orgdata')
    n = min(numel(phstream.data),numel(phstream.orgdata));    
    dff.F(2,1:n)  = movmedian(phstream.orgdata(1:n)', dff.Fsmooth)';
    dff.dF(2,1:n) = phstream.orgdata(1:n) ./ dff.F(2,1:n);
  end

end