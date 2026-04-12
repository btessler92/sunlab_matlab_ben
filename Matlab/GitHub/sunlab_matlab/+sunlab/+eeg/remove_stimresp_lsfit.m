function [sigout, cfg] = remove_stimresp(sigin, stim, cfg)
%% remove_stimresp
%   [sigout, cfg] = remove_stimresp(sigin, stimpulse, cfg)
% Removes stim related artefact/response in sigin to stimulation delivery
% in stimpulse. Post-stim snippets are extracted an decomposed using SVD.
% Reference pre-stim snippets are also included in the same SVD decomposition.
% Heuristics are then used to identify SVD components to be removed.
%
% Fields of the cfg struct:
%   snipsamples - Number of samples for SVD analysis
%   idxoffset - Offset from stim onset to start snipping
%   tukeywinR - Tukey window ratio parameter using for smooth windowed
%               snipping of stim response
%   psig      - Statistical significance for SVD selection
%   dpthresh  - d-prime threshold for SVD selection:
%                  dp = (mean(artsnip) - mean(refsnip)) / 
%                       sqrt((var(artsnip) + var(refsnip)) / 2)
%   Fthresh   - F-value threshold for SVD selection:
%                  F = var(artsnip) / var(refsnip)
%   smoothout - Spline smoothing parameter to further remove jagged leftovers
%
% Recommended starting values:
%   cfg.snipsamples = 60;
%   cfg.idxoffset   = 10;
%   cfg.psig        = 0.001;
%   cfg.dpthresh    = 2;
%   cfg.Fthresh     = 3;
%
% Additional cfg struct fields in output:
%   stimidx - Indices in stimpulse where a rising edge was detected.
%             Snipping are applied relative to these indices.
%   snips   - Extracted snippets for visualization. These are are 3x the
%             specified size to visualize the pre-snip and post-snip data.
%   sniprng - Relative indices of extracted snips.
%   svdidx  - Index into snips for the actual artefact snippets, size as
%             specified in cfg.snipsamples.
%   refidx  - Index into snips for the reference snippets, size as
%             specified in cfg.snipsamples, but time-reversed.
%   U,V     - SVD outputs
%   tpval   - P-values from ttest() between artefact and reference SVD
%             coefficients.
%   vpval   - P-values from vartest2() between artefact and reference SVD
%             coefficients.
%   dp      - d-prime calculated between artefact and reference SVD
%             coefficients.
%   fval    - Ratio of variance between artefact and reference SVD
%             coefficients.
%   SVDs    - Selected stim atrefact SVDs using heuristics:
%               tpval or vpval < cfg.psig
%               dp >= cfg.dpthresh or fval >= cfg.Fthresh
%   stimart - Reconstructed stimulus artefact from selected SVDs.
%   dsnips  - snips as above with cfg.stimart subtracted.

cfg.VERSION = 'remove_stimresp(), v2.5, 2021.2.17';
cfg.README  = getREADME();

cfg.sniprng = cfg.idxoffset + (1:(3*cfg.snipsamples)) - cfg.snipsamples;
cfg.svdidx  = (1:cfg.snipsamples) + cfg.snipsamples;
cfg.refidx  = cfg.snipsamples:-1:1;

% Extract stim-evoked EEG snippets 
cfg.stimidx = stim.onindex;
cfg.stimgrp = stim.group;

[XX,YY] = meshgrid(cfg.sniprng,cfg.stimidx);
snipidx = XX+YY;
cfg.snips = sigin(snipidx);
artsnip = cfg.snips(:,cfg.svdidx);
refsnip = cfg.snips(:,cfg.refidx);
cfg.snipgrp = [stim.group; -1*ones(size(stim.group))];

% window snipped data
if isfield(cfg,'tukeywinR')
  win = tukeywin(numel(cfg.svdidx),cfg.tukeywinR)';
  artsnip = artsnip .* win;
  refsnip = refsnip .* win;
end

getStimRespLS(1:numel(cfg.stimidx));

% % % % First pass
% % % cfg.svdstruct = {};
% % % cfg.stimart   = zeros(size(artsnip));
% % % [ugrps,~,gid] = unique(cfg.stimgrp);
% % % for gg = 1:numel(ugrps)
% % %   idx = find(gid == gg);
% % %   [cfg.svdstruct{gg}, stimart] = getStimResp(idx);
% % %   cfg.svdstruct{gg}.stimgrp = ugrps(gg);
% % %   cfg.stimart(idx,:) = stimart;
% % % end

% Second pass
% cfg.stimart1 = cfg.stimart;
% artsnip  = artsnip - cfg.stimart;
[cfg.U,S,cfg.V] = svd([artsnip;refsnip],'econ');

% work out which SVD is significantly different
nsnip    = size(artsnip,1);
artidx   = 1:nsnip;
refidx   = artidx + nsnip;
artmean  = mean(cfg.U(artidx,:),1);
refmean  = mean(cfg.U(refidx,:),1);
artvar   = var (cfg.U(artidx,:),[],1);
refvar   = var (cfg.U(refidx,:),[],1);

combvar  = sqrt((artvar + refvar)/2);
cfg.fval = artvar ./ refvar;
cfg.dp   = (artmean - refmean) ./ combvar;

[~,cfg.tpval] = ttest   (cfg.U(artidx,:),cfg.U(refidx,:));
for ii = 1:size(cfg.U,2)
  cfg.anovapval(ii) = anova1(cfg.U(artidx,ii),cfg.stimgrp,'off');
end

% Extract stim artefact estimates and remove any linear trends
% cfg.SVDs = (cfg.tpval < cfg.psig | cfg.vpval < cfg.psig) & ...
%            (abs(cfg.dp) >= cfg.dpthresh | cfg.fval >= cfg.Fthresh);
cfg.SVDs = (cfg.tpval     < cfg.psig & abs(cfg.dp) >= cfg.dpthresh) | ...
           (cfg.anovapval < cfg.psig & cfg.fval    >= cfg.Fthresh);
% cfg.SVDs = (cfg.tpval     < cfg.psig & abs(cfg.dp) >= cfg.dpthresh);
% MADs     = find(~cfg.SVDs); 
cfg.SVDs = find(cfg.SVDs);
cfg.stimart = cfg.U(artidx,cfg.SVDs) * S(cfg.SVDs,cfg.SVDs) * cfg.V(:,cfg.SVDs)';
% cfg.stimart = cfg.stimart + cfg.stimart2;


% % % % Use SVD identify common snippet patterns and remove
% % % [cfg.U,S,cfg.V] = svd([artsnip;refsnip],'econ');
% % % 
% % % % work out which SVD is significantly different
% % % nsnip    = size(artsnip,1);
% % % artidx   = 1:nsnip;
% % % refidx   = artidx + nsnip;
% % % artmean  = mean(cfg.U(artidx,:),1);
% % % refmean  = mean(cfg.U(refidx,:),1);
% % % artvar   = var (cfg.U(artidx,:),[],1);
% % % refvar   = var (cfg.U(refidx,:),[],1);
% % % 
% % % combvar  = sqrt((artvar + refvar)/2);
% % % cfg.fval = artvar ./ refvar;
% % % cfg.dp   = (artmean - refmean) ./ combvar;
% % % 
% % % [~,cfg.tpval] = ttest   (cfg.U(artidx,:),cfg.U(refidx,:));
% % % [~,cfg.vpval] = vartest2(cfg.U(artidx,:),cfg.U(refidx,:));
% % % 
% % % for ii = 1:size(cfg.U,2)
% % %   cfg.anovapval(ii) = anova1(cfg.U(artidx,ii),cfg.stimgrp,'off');
% % % end
% % % 
% % % % Extract stim artefact estimates and remove any linear trends
% % % % cfg.SVDs = (cfg.tpval < cfg.psig | cfg.vpval < cfg.psig) & ...
% % % %            (abs(cfg.dp) >= cfg.dpthresh | cfg.fval >= cfg.Fthresh);
% % % cfg.SVDs = (cfg.tpval     < cfg.psig & abs(cfg.dp) >= cfg.dpthresh) | ...
% % %            (cfg.anovapval < cfg.psig & cfg.fval    >= cfg.Fthresh);
% % % % cfg.SVDs = (cfg.tpval     < cfg.psig & abs(cfg.dp) >= cfg.dpthresh);
% % % % MADs     = find(~cfg.SVDs); 
% % % cfg.SVDs = find(cfg.SVDs);
% % % cfg.stimart = cfg.U(artidx,cfg.SVDs) * S(cfg.SVDs,cfg.SVDs) * cfg.V(:,cfg.SVDs)';


% Subtract artefact
cfg.dsnips = cfg.snips;
cfg.dsnips(:,cfg.svdidx) = cfg.dsnips(:,cfg.svdidx) - cfg.stimart;

% Smooth dsnip to remove DC edge shifts and jagged leftovers from subtraction
% xx   = [1 cfg.svdidx 3*cfg.snipsamples];
% smoo = csaps(xx, double(cfg.dsnips(:,xx)), cfg.smoothout, cfg.svdidx);
% res  = cfg.dsnips(:,cfg.svdidx) - smoo;
% cfg.stimart = cfg.stimart + res;
% cfg.dsnips(:,cfg.svdidx) = smoo;


%% Assign output
sigout = sigin;
sigout(snipidx(:,cfg.svdidx)) = cfg.dsnips(:,cfg.svdidx);

  function [svdstruct, stimart] = getStimRespLS(idx)
    % Use least squares fit
    %   R = W.r + noise
    R  = double(artsnip(idx,:));
    r0 = mean(R,1);
    w0 = ones(numel(idx),1);
    
    B  = fmincon(@(x) fitfun(x, R), double([r0(:); w0(:)]), [],[],[],[],[],[],[],optimoptions('fmincon','display','iter'));
    
    function err = fitfun(x0, Y)
      [nW, nR] = size(Y);
      r1   = x0(1:nR);
      w1   = x0((1:nW) + nR);
      Yest = w1(:) .* r1(:)';
      err  = (Y - Yest).^2;
      err  = sum(err(:));
    end
    
  end

  function [svdstruct, stimart] = getStimResp(idx)

    % Use SVD identify common snippet patterns and remove
    [svdstruct.U,S,svdstruct.V] = svd([artsnip(idx,:);refsnip(idx,:)],'econ');

    % work out which SVD is significantly different
    nsnips   = numel(idx);
    artidx   = 1:nsnips;
    refidx   = artidx + nsnips;
    artmean  = mean(svdstruct.U(artidx,:),1);
    refmean  = mean(svdstruct.U(refidx,:),1);
    artvar   = var (svdstruct.U(artidx,:),[],1);
    refvar   = var (svdstruct.U(refidx,:),[],1);

    combvar  = sqrt((artvar + refvar)/2);
    svdstruct.dp   = (artmean - refmean) ./ combvar;

    [~,svdstruct.tpval] = ttest(svdstruct.U(artidx,:),svdstruct.U(refidx,:));
    
    % Extract stim artefact estimates and remove any linear trends
    svdstruct.sigSVDs = abs(svdstruct.dp) >= cfg.dpthresh;
    svdstruct.sigSVDs = find(svdstruct.sigSVDs);
    
    stimart = svdstruct.U(artidx,svdstruct.sigSVDs)  * ...
              S(svdstruct.sigSVDs,svdstruct.sigSVDs) * ...
              svdstruct.V(:,svdstruct.sigSVDs)';
    
  end

  %% Self-describing cfg structure
  function readme = getREADME()
    readme = struct();
    readme.snipsamples = 'Number of samples for SVD analysis';
    readme.idxoffset   = 'Offset from stim onset to start snipping';
    readme.psig        = 'Statistical significance for SVD selection';
    readme.dpthresh    = 'd-prime threshold for SVD selection';
    readme.Fthresh     = 'F-value threshold for SVD selection';
    readme.tukeywinR   = 'Tukey window tukeywin() parameter for smoothed stim response edge effect. 0 for no windowing';
    readme.smoothout   = 'Smoothing factor for csaps(). 1 for no smooth, 0 for most';
    readme.stimidx     = 'Indices in stimpulse where a rising edge was detected';
    readme.snips       = 'Extracted snippets for visualization: [-1 2]x snipsamples';
    readme.sniprng     = 'Relative indices of extracted snips';
    readme.svdidx      = 'Index into snips for the actual artefact snippets';
    readme.refidx      = 'Index into snips for the reference snippets';
    readme.U           = 'SVD output (see svd())';
    readme.V           = 'SVD output (see svd())';
    readme.tpval       = 'P-values from ttest() between artefact and reference SVD coefficients';
    readme.vpval       = 'P-values from vartest2() between artefact and reference SVD coefficients';
    readme.dp          = 'd-prime calculated between artefact and reference SVD coefficients';
    readme.fval        = 'Ratio of variance between artefact and reference SVD coefficients';
    readme.SVDs        = 'Selected stim artefact SVDs from heuristics';
    readme.stimart     = 'Reconstructed stimulus artefact from selected SVDs';
    readme.dsnips      = 'snips with stimart subtracted';
  end

end