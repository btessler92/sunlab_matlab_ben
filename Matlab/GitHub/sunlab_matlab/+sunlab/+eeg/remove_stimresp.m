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

cfg.VERSION = 'remove_stimresp(), v3.1, 2021.2.21';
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
win = tukeywin(numel(cfg.svdidx),cfg.tukeywinR)';
artsnip = artsnip .* win;
refsnip = refsnip .* win;

% % % Remove by stimgrp
% % cfg.testmode  = "ttest+dp";
% % cfg.svdstruct = {};
% % cfg.stimart   = zeros(size(artsnip));
% % [ugrps,~,gid] = unique(cfg.stimgrp);
% % for gg = 1:numel(ugrps)
% %   idx = find(gid == gg);
% %   [cfg.svdstruct{gg}, stimart] = getStimResp(artsnip(idx,:),refsnip,cfg,cfg.stimgrp(idx));
% %   cfg.svdstruct{gg}.stimgrp = ugrps(gg);
% %   cfg.stimart(idx,:) = stimart;
% % end

% % % % Remove all together
% % % cfg.testmode = "ttest+dp+anova+fval";
% % % [cfg.SVD, cfg.stimart] = getStimResp(artsnip,refsnip,cfg,cfg.stimgrp);

% % 2-step process
% cfg.testmode = "dponly";
% [cfg.SVD, cfg.stimart] = getStimResp(artsnip,refsnip,cfg);
% 
% artsnip = artsnip - cfg.stimart;
% cfg.stimart1 = cfg.stimart;
% [cfg.PCA, cfg.jitterart] = getJitterResp(artsnip,cfg);
% cfg.stimart = cfg.stimart + cfg.jitterart + cfg.PCA.mean;

% Windowed opca
[cfg.SVD, cfg.stimart] = getStimResp(artsnip,refsnip,cfg,"dponly");

cfg.stimart1 = cfg.stimart;
win2 = tukeywin(2*numel(cfg.svdidx),1)';
win2 = fliplr(win2(1:numel(win)));
artsnip = artsnip - cfg.stimart;
artsnip = artsnip .* win2;
refsnip = refsnip .* win2;
[cfg.SVD2, cfg.jitterart] = getStimResp(artsnip,refsnip,cfg,"anova+fval",cfg.stimgrp);
cfg.stimart = cfg.stimart + cfg.jitterart;
% [cfg.PCA, cfg.jitterart] = getJitterResp(artsnip,cfg);
% cfg.stimart = cfg.stimart + cfg.jitterart + cfg.PCA.mean;


% % % PCA only
% % [cfg.PCA, cfg.jitterart] = getJitterResp(artsnip,cfg);
% % cfg.stimart = cfg.jitterart + cfg.PCA.mean;


% Subtract artefact
cfg.dsnips = cfg.snips;
cfg.dsnips(:,cfg.svdidx) = cfg.dsnips(:,cfg.svdidx) - cfg.stimart;



%% Assign output
sigout = sigin;
sigout(snipidx(:,cfg.svdidx)) = cfg.dsnips(:,cfg.svdidx);

  function [svdstruct, stimart] = getStimResp(artsnip, refsnip, cfg, testmode, stimgrp)

    % Use SVD identify common snippet patterns and remove
    [svdstruct.U,S,svdstruct.V] = svd([artsnip;refsnip],'econ');

    % work out which SVD is significantly different
    artidx   = 1:size(artsnip,1);
    refidx   = (1:size(refsnip,1)) + numel(artidx);
    artmean  = mean(svdstruct.U(artidx,:),1);
    refmean  = mean(svdstruct.U(refidx,:),1);
    artvar   = var (svdstruct.U(artidx,:),[],1);
    refvar   = var (svdstruct.U(refidx,:),[],1);

    combvar  = sqrt((artvar + refvar)/2);
    svdstruct.dp   = (artmean - refmean) ./ combvar;
    svdstruct.fval = artvar ./ refvar;

    [~,svdstruct.tpval] = ttest2(svdstruct.U(artidx,:),svdstruct.U(refidx,:));
    
    if contains(testmode,"anova")
      for ii = 1:size(svdstruct.U,2)
        u = svdstruct.U(artidx,ii);
        svdstruct.anovapval(ii) = anova1(u,stimgrp,'off');
      end      
    end
    
    % Extract stim artefact estimates and remove any linear trends
    svdstruct.testmode = testmode;
    sigmask = false(1,size(svdstruct.V,2));
    switch testmode
      case "dponly"
        sigmask = abs(svdstruct.dp) >= cfg.dpthresh;
      case "ttest+dp"
        sigmask = (svdstruct.tpval < cfg.psig) & (abs(svdstruct.dp) >= cfg.dpthresh);
      case "ttest+dp+anova+fval"
        sigmask = (svdstruct.tpval     < cfg.psig & abs(svdstruct.dp) >= cfg.dpthresh) | ...
                  (svdstruct.anovapval < cfg.psig & svdstruct.fval    >= cfg.Fthresh);
      case "anova+fval"
        sigmask = (svdstruct.anovapval < cfg.psig & svdstruct.fval    >= cfg.Fthresh);
      case "anovaonly"
        sigmask = svdstruct.anovapval < cfg.psig;
    end
    svdstruct.sigSVDs = find(sigmask);
   
    svdstruct.V = svdstruct.V * S';
    stimart = svdstruct.U(artidx,svdstruct.sigSVDs)  * ...              
              svdstruct.V(:,svdstruct.sigSVDs)';

    if contains(testmode, "fval") && isfield(cfg,'Fscale')
      fscale  = svdstruct.fval .^ cfg.Fscale;    
      fscale(sigmask)    = 1;
      fscale(fscale < 1) = 1;
      fscale  = 1 - 1./fscale;
      fscale  = diag(fscale);
      scaledrem = svdstruct.U(artidx,:) * fscale * svdstruct.V';
      stimart  = stimart + scaledrem;
    end
    
            
  end

  function [pcastruct, jitterart] = getJitterResp(artsnip, cfg)

    pcastruct.mode = "rotateSigSCORE";
    
    % Use SVD identify common snippet patterns and remove
    pcastruct.mean = mean(artsnip,1);
    [pcastruct.COEFF,pcastruct.SCORE] = pca(artsnip - pcastruct.mean);
    
    switch pcastruct.mode
      case "rotateCOEFF"
        pcastruct.SCORE0 = pcastruct.SCORE;
        pcastruct.COEFF0 = pcastruct.COEFF;
        [pcastruct.COEFF, pcastruct.T] = rotatefactors(pcastruct.COEFF);
        pcastruct.SCORE = pcastruct.SCORE * pcastruct.T;
      case "rotateSCORE"
        pcastruct.SCORE0 = pcastruct.SCORE;
        pcastruct.COEFF0 = pcastruct.COEFF;
        [pcastruct.SCORE, pcastruct.T] = rotatefactors(pcastruct.SCORE);
        pcastruct.COEFF = pcastruct.COEFF * pcastruct.T;
      case "rotateSigCOEFF"
        pcastruct.SCORE0 = pcastruct.SCORE;
        pcastruct.COEFF0 = pcastruct.COEFF;
        for ii = 1:size(pcastruct.SCORE,2)
          [pcastruct.anovapval0(ii), atab] = anova1(pcastruct.SCORE(:,ii),cfg.stimgrp,'off');
          pcastruct.fval0(ii) = atab{2,5};
          sigmask = pcastruct.anovapval0 < sqrt(cfg.psig);
          pcastruct.sigPCA0s = find(sigmask);
        end      
        [pcastruct.COEFF, pcastruct.T] = rotatefactors(pcastruct.COEFF(2:end-1,pcastruct.sigPCA0s));
        pcastruct.COEFF = [zeros(1,size(pcastruct.COEFF,2));  pcastruct.COEFF; zeros(1,size(pcastruct.COEFF,2))];
        pcastruct.SCORE = pcastruct.SCORE(:,pcastruct.sigPCA0s) * pcastruct.T;
      case "rotateSigSCORE"
        pcastruct.SCORE0 = pcastruct.SCORE;
        pcastruct.COEFF0 = pcastruct.COEFF;
        for ii = 1:size(pcastruct.SCORE,2)
          [pcastruct.anovapval0(ii), atab] = anova1(pcastruct.SCORE(:,ii),cfg.stimgrp,'off');
          pcastruct.fval0(ii) = atab{2,5};
          sigmask = pcastruct.anovapval0 < sqrt(cfg.psig);
          pcastruct.sigPCA0s = find(sigmask);
        end      
        [pcastruct.SCORE, pcastruct.T] = rotatefactors(pcastruct.SCORE(:,pcastruct.sigPCA0s));
        pcastruct.COEFF = pcastruct.COEFF(:,pcastruct.sigPCA0s) * pcastruct.T;
    end

    for ii = 1:size(pcastruct.SCORE,2)
      [pcastruct.anovapval(ii), atab] = anova1(pcastruct.SCORE(:,ii),cfg.stimgrp,'off');
      pcastruct.fval(ii) = atab{2,5};
    end      
    
    % Extract stim artefact estimates and remove any linear trends
    sigmask = pcastruct.anovapval < cfg.psig;
    pcastruct.sigPCAs = find(sigmask);
    
    jitterart = pcastruct.SCORE(:,pcastruct.sigPCAs)  * ...              
                pcastruct.COEFF(:,pcastruct.sigPCAs)';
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