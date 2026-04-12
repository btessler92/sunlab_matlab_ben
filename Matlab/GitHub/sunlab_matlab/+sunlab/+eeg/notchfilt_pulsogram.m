function [pgf, cfg, dfilt] = notchfilt_pulsogram(pg, cfg)
%  pgf = notchfilt_pulsogram(pg, cfg)
% Use discrete cosine transform to filter out 60Hz noise.
%   cfg.nNotch  - Number of notch points to auto-detect 
%                 (default: 1/8 * sqrt(pixels))
%   cfg.colmask - Do not filter these columns (default: 1-5)
%   cfg.rowmask - Do not filter these rows (default: 1-7)
%   cfg.gausigma - sigmal of gaussian notch filter (pixels) (default:2)

%% Sort out configurations
if ~exist('cfg','var')
  cfg = struct();
end

if ~isfield(cfg,'nNotch')
  cfg.nNotch = round(sqrt(numel(pg))/8);
end

if ~isfield(cfg,'colmask')
  cfg.colmask = 1:5;
end

if ~isfield(cfg,'rowmask')
  cfg.rowmask = 1:7;
end

if ~isfield(cfg,'gausigma')
  cfg.gausigma = 2;
end

%% Auto-detect notches to filter out is DCT space

% Work with DCT power
PG  = dct2(pg);
PGp = PG.^2;

% Normalize power by the sum of each row/col to contrast out the outliers
PGp1 = PGp ./ sum(PGp,1);
PGp2 = PGp ./ sum(PGp,2);
PGpx = PGp1 + PGp2;

% These rows and columns we want to keep
PGpx(cfg.rowmask,:) = 0;
PGpx(:,cfg.colmask) = 0;

% Find the maximum nNotch outliers and mark them
[~,dfilt.notch_idx] = maxk(PGpx(:),cfg.nNotch);
PGf = zeros(size(PG));
PGf(dfilt.notch_idx) = 1;

% Convolve the marked outliers with a gaussian to create notch filter
dfilt.gau = fspecial('gaussian',6*ceil(cfg.gausigma)+1,cfg.gausigma);
dfilt.gau = dfilt.gau / max(dfilt.gau(:));
dfilt.PGfg = imfilter(PGf,dfilt.gau);
dfilt.PGfg(dfilt.PGfg>1) = 1; %cap

% Apply filter and inverse DCT
PG2 = PG .* (1-dfilt.PGfg);
pgf = idct2(PG2);

% f = figure;
% subplot(2,2,1);
% imagesc(log(abs(PG)));
% subplot(2,2,2);
% imagesc(D1px);
% subplot(2,2,3);
% imagesc(log(PGfg));
% subplot(2,2,4);
% imagesc(log(abs(PG2)));
% linkaxes(f.Children);

% f2 = figure;
% subplot(2,1,1);
% imagesc(1:300,EEG.pulseTT*1000,1e6*d1ep1,[-1000 1000]);
% axis xy
% ylim([0 40]);
% subplot(2,1,2);
% imagesc(1:300,EEG.pulseTT*1000,1e6*idct2(PG2),[-1000 1000]);
% axis xy
% ylim([0 40]);
% colormap(bone)
% linkaxes(f2.Children);


end