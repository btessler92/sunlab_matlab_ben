function [sigout, cfg] = cleanline(sigin, cfg)
%% sigout = cleanline(sigin, cfg)
%   cfg.params.tapers  = [cfg.fscanbw__hz, cfg.movingwin__sec(1), 1];
%   cfg.params.Fs      = cfg.fs__hz;
%   cfg.params.pad     = cfg.fftpad;

  cfg.VERSION = 'v1.9 2021.10.18';

  cfg.params = struct();
  cfg.params.tapers  = [cfg.fscanbw__hz, cfg.movingwin__sec(1), 1];
  cfg.params.Fs      = cfg.fs__hz;
  cfg.params.pad     = cfg.fftpad;

  chs = size(sigin,1);
  improve = cell(chs,1);
  sigout  = cell(chs,1);
  enditer = zeros(chs,1);
  for cc = 1:chs
%       [sigout{cc}, improve{cc}, enditer(cc)] = cleanline1(sigin(cc,:), cfg, ...
%         @sunlab.chronux.spectral_analysis.continuous.rmlinesmovingwinc);
    [sigout{cc}, improve{cc}, enditer(cc)] = cleanline1(sigin(cc,:), cfg, ...
      @sunlab.chronux.spectral_analysis.continuous.rmlinesmovingwinc_parfor);
  end
  cfg.enditer = enditer;
  cfg.improve = cell2mat(improve);
  sigout      = cell2mat(sigout);

end

function [sigout_, improve_, enditer] = cleanline1(sigin, cfg, execfun)
  winsize = 2^16;

  % interpolate sigin at stim response points
  if isfield(cfg,'stimidx')
    stimoff = round(cfg.stimoffset__ms * cfg.fs__hz / 1000);
    spanf0  = round(2*cfg.fs__hz/cfg.line__hz(1));
    irng1   = stimoff + (1:spanf0) - 1;
    irng0   = irng1 - spanf0;
    irng2   = irng1 + spanf0;
    [XX0,YY0] = meshgrid(irng0,cfg.stimidx);
    [XX1,YY1] = meshgrid(irng1,cfg.stimidx);
    [XX2,YY2] = meshgrid(irng2,cfg.stimidx);
    XY0 = XX0 + YY0;
    XY2 = XX2 + YY2;
    XY1 = XX1 + YY1;
    sigsub   = sigin(XY0);
  %   sigsub   = (sigin(XY0) + sigin(XY2)) / 2;
    sigsub   = sigsub - sigsub(:,1) + sigin(XY1(:,1))';
    graddiff = sigin(XY1(:,end)) - sigin(XY1(:,1));
    graddiff = sigsub(:,end) - graddiff';
    graddiff = linspace(0,1,spanf0) .* graddiff;
    sigsub   = sigsub + graddiff;
    sigin_ = sigin;
    sigin_(XY1(:)) = sigsub(:);
  else
    sigin_ = sigin;
  end

%   xx = 1:numel(sigin);
%   x0 = setdiff(xx,XY);
%   isig = interp1(x0,double(sigin(x0)),XY,'spline');
%   sigin_ = sigin;
%   sigin_(XY) = isig;
  
  sigout_  = sigin_(:);  
  if cfg.iter
    [P0,f0]  = pwelch(double(sigout_),winsize,[],[],cfg.fs__hz);
    linep    = zeros(numel(cfg.iter)+1,1);
    linep(1) = linepower(P0, f0, cfg);
  end
  improve_ = zeros(1,cfg.iter);
  for ii = 1:max(cfg.iter,1)
    sigoutnew = execfun(sigout_, ...
      cfg.movingwin__sec, cfg.smoothtau, cfg.params, cfg.psig, 'n', cfg.line__hz, cfg.fscanbw__hz);
    
    if cfg.iter
      [P1,f1] = pwelch(double(sigoutnew), winsize,[],[],cfg.fs__hz);
      linep(1+ii) = linepower(P1, f1, cfg);
      improve_(ii) = (linep(ii)-linep(ii+1)) / linep(ii);
      if improve_(ii) < 0.01
        sigoutnew = sigout_;  % revert to previous
        enditer = ii - 1;
        break;
      end    
    end

    sigout_ = sigoutnew;
    enditer = ii;

  end
%   sigout_ = sigoutnew';
  sigfit_ = sigin_(1:numel(sigoutnew)) - sigoutnew';
  sigout_ = sigin(1:numel(sigfit_))    - sigfit_;
end


function LP = linepower(P, fs, cfg)
  LP = false(numel(cfg.line__hz),numel(fs));
  for ff = 1:numel(cfg.line__hz)
    bw = cfg.line__hz(ff) + (cfg.fscanbw__hz*[-1 1]);
    LP(ff,:) = fs >= bw(1) & fs <= bw(2);
  end    
  LP = any(LP,1);
  LP = sum(P(LP)) / sum(LP);
end
