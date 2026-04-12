function [plx, cfg] = calculate_pca_complexity(PCA, cfg)


% cfg.seg.avg__sec
% cfg.seg.angle_threshold__deg
% cfg.vtx.vertices_per_sec

VERSION = 'v1.0, 2022.5.16';

plx.time_base__sec = PCA.time_base__sec;

%% Length of travel (PCA)

plx.pcadist.dist     = cell(PCA.nEpoch, 1);
plx.pcadist.mah_dist = zeros(PCA.nEpoch, numel(PCA.PCA.latent));
plx.pcadist.euc_dist = zeros(PCA.nEpoch, 1);
for ii = 1:PCA.nEpoch
  bmask = PCA.contrast.stimon == ii;
  dist_ = diff(PCA.PCA.score(bmask,:),1,1);
  plx.pcadist.dist{ii}       = dist_;
  plx.pcadist.mah_dist(ii,:) = mean(abs(dist_),1);    
  plx.pcadist.euc_dist(ii)   = mean(sqrt(sum(dist_.^2,2))); 
end
plx.pcadist.mean_step = mean(plx.pcadist.euc_dist);



%% Length of travel (base units)

plx.dist.dist     = cell(PCA.nEpoch, 1);
plx.dist.euc_dist = zeros(PCA.nEpoch, 1);
for ii = 1:PCA.nEpoch
  bmask = PCA.contrast.stimon == ii;
  dist_ = diff(PCA.base.data(:,bmask)',1,1);
  plx.dist.dist{ii}       = dist_;
  plx.dist.euc_dist(ii)   = mean(sqrt(sum(dist_.^2,2))); 
end
plx.dist.mean_step = mean(plx.dist.euc_dist);


%% Segments (PCA)

cfg.seg.avg_span = round(cfg.seg.avg__sec      * cfg.pulse.fs__Hz);
cfg.seg.min_step = round(cfg.seg.min_step__sec * cfg.pulse.fs__Hz);
% cfg.seg.min_step = round(cfg.seg.avg_span * cfg.seg.min_step__sec);


%% Segments (base units)

plx.seg.peaks   = cell(PCA.nEpoch,1);
plx.seg.troughs = cell(PCA.nEpoch,1);
plx.seg.angles  = cell(PCA.nEpoch,1);
plx.seg.idx_angles  = cell(PCA.nEpoch,1);
plx.seg.idx_peaks   = cell(PCA.nEpoch,1);
plx.seg.idx_troughs = cell(PCA.nEpoch,1);
plx.seg.idx_segs    = cell(PCA.nEpoch,1);
for ii = 1:PCA.nEpoch
  bmask = find(PCA.contrast.stimon == ii);
  preb  = (-cfg.seg.avg_span:-1) + bmask(1);
  postb = (1:cfg.seg.avg_span+1) + bmask(end);
  bmask_ = [preb'; bmask; postb'];
  ep_score  = diff(PCA.base.data(:,bmask_)',1);
  vec_angle = nan(numel(bmask),1);
  for tt = 1:numel(bmask)
    tt_ = tt + numel(preb);
    v1 = mean(ep_score(tt_+(-cfg.seg.avg_span:0),:));
    v2 = mean(ep_score(tt_+(0:cfg.seg.avg_span),:));
    vec_angle(tt) = acos((v1/norm(v1)) * (v2/norm(v2))');
  end
 
  plx.seg.angles{ii} = rad2deg(vec_angle);
  plx.seg.idx_angles{ii} = bmask(1:end-1);
  [plx.seg.peaks{ii},loc] = findpeaks(plx.seg.angles{ii},...
    'MinPeakHeight',cfg.seg.angle_threshold__deg,'MinPeakProminence',cfg.seg.angle_prominence__deg);
  plx.seg.idx_peaks{ii} = loc + bmask(1) - 1;
  
  [plx.seg.troughs{ii},loc] = findpeaks(180-plx.seg.angles{ii},...
    'MinPeakHeight',cfg.seg.angle_threshold__deg,'MinPeakProminence',cfg.seg.angle_prominence__deg);
  plx.seg.troughs{ii}     = 180 - plx.seg.troughs{ii};
  plx.seg.idx_troughs{ii} = loc + bmask(1) - 1;

  % Remove segments that are too close
  nidx = [bmask(1); plx.seg.idx_troughs{ii}; bmask(end)];
  while 1
    nodes = nan(size(PCA.base.data,1),numel(nidx)-1);
    midpoint = nan(numel(nidx)-1,1);
    for nn = 1:numel(nidx)-1
      nidx_ = nidx(nn):nidx(nn+1);
      nodes(:,nn) = mean(PCA.base.data(:,nidx_),2);
      midpoint(nn) = mean(nidx_);
    end
    ndist = sqrt(sum(diff(nodes',1,1).^2,2)) / plx.dist.mean_step;
    tdist = sqrt(diff(midpoint));
    crr   = corr(nodes);
    crr   = abs(crr(numel(nidx):numel(nidx):end));
    [mindist, minidx] = min(ndist);
    if isempty(mindist) || ...
       (mindist >= tdist(minidx)*cfg.seg.min_step_k && ...
        mindist >= cfg.seg.min_step && ...
        crr(minidx) < cfg.seg.max_corr)
      break;
    end
    nidx(minidx+1,:) = [];
  end
  plx.seg.idx_segs{ii} = nidx;

end


%% Calculate number of vertices to represent path (PCA)
% Using Recursive Douglas-Peucker Polyline Simplification, Simplify

burstDur = median(cfg.burst.offset__sec - cfg.burst.onset__sec);
cfg.vtx.targetV = round(PCA.nEpoch * (cfg.vtx.vertices_per_sec * burstDur + 1));


%% Simplified path (base units)
tol = plx.dist.mean_step * cfg.pulse.fs__Hz;
start = true;
while 1
  idx  = cell(PCA.nEpoch,1);
  nVtx = zeros(PCA.nEpoch,1);
  for ii = 1:PCA.nEpoch
    bmask   = PCA.contrast.stimon == ii;
    [~,idx{ii}] = dpsimplify(PCA.base.data(:,bmask)',tol);
    idx{ii}  = idx{ii} + find(bmask,1) - 1;
    nVtx(ii) = numel(idx{ii});
  end
  if sum(nVtx) < cfg.vtx.targetV
    if start
      tol = tol / 2;
    else
      break; 
    end
  else
    tol = tol * 1.1;
    start = false;
  end
end

plx.vtx.idx = idx;
plx.vtx.tol = tol;
plx.vtx.counts = nVtx;


%% Path similarity distance (PCA)
% using Hausdorff Distance
if isfield(cfg,'szlist')
  [issz, szidx] = ismember(1:PCA.nEpoch, cfg.szlist.Epoch);
else
  issz = false(1,PCA.nEpoch);
end



%% Hausdorff distance (base units)
plx.dist.mhausdorff = nan(PCA.nEpoch,PCA.nEpoch);
plx.dist.mhausdorffP = nan(PCA.nEpoch,PCA.nEpoch);
plx.dist.dtw  = nan(PCA.nEpoch,PCA.nEpoch);
plx.dist.dtwP = nan(PCA.nEpoch,PCA.nEpoch);
plx.dist.edr  = nan(PCA.nEpoch,PCA.nEpoch);
plx.dist.edrP  = nan(PCA.nEpoch,PCA.nEpoch);

plx.dist.wrapxx = linspace(0,1,101);
plx.dist.dtw_wtrac = nan(PCA.nEpoch,PCA.nEpoch,numel(plx.dist.wrapxx),'single');

for ii = 1:PCA.nEpoch
  bmask1 = PCA.contrast.stimon == ii;
  for jj = ii:PCA.nEpoch
    bmask2 = PCA.contrast.stimon == jj;

    mhdist = vectorized_MHD(PCA.base.data(:,bmask1)',PCA.base.data(:,bmask2)');
    plx.dist.mhausdorff(ii,jj) = mhdist;
    plx.dist.mhausdorff(jj,ii) = mhdist;
    
    [dtwdist,idx1,idx2] = dtw(PCA.base.data(:,bmask1),PCA.base.data(:,bmask2));    
    plx.dist.dtw(ii,jj) = dtwdist;
    plx.dist.dtw(jj,ii) = dtwdist;
    
    
    % relative wrap traversal
    idx1  = idx1 + max(idx1)*eps*(1:numel(idx1))';
    idx2  = idx2 + max(idx2)*eps*(1:numel(idx2))';
    idx1 = idx1 / max(idx1);
    idx2 = idx2 / max(idx2);    
    plx.dist.dtw_wtrac(ii,jj,:) = interp1(idx1, idx2, plx.dist.wrapxx, 'linear');
    plx.dist.dtw_wtrac(jj,ii,:) = interp1(idx2, idx1, plx.dist.wrapxx, 'linear');
    
    edrdist = edr(PCA.base.data(:,bmask1),PCA.base.data(:,bmask2),1.5*plx.vtx.tol);    
    plx.dist.edr(ii,jj) = edrdist;
    plx.dist.edr(jj,ii) = edrdist;
    
    % Pre-Paroxysmal similarity
    if issz(ii) && issz(jj)
      pmask1 = bmask1 & PCA.base.xx <= cfg.szlist.ParoxysmalStart__sec(szidx(ii));
      pmask2 = bmask2 & PCA.base.xx <= cfg.szlist.ParoxysmalStart__sec(szidx(jj));

      mhdist = vectorized_MHD(PCA.base.data(:,pmask1)',PCA.base.data(:,pmask2)');
      plx.dist.mhausdorffP(ii,jj) = mhdist;
      plx.dist.mhausdorffP(jj,ii) = mhdist;
      
      dtwdist = dtw(PCA.base.data(:,pmask1),PCA.base.data(:,pmask2));
      plx.dist.dtwP(ii,jj) = dtwdist;
      plx.dist.dtwP(jj,ii) = dtwdist;      
      
      edrdist = edr(PCA.base.data(:,pmask1),PCA.base.data(:,pmask2),1.5*plx.vtx.tol);    
      plx.dist.edrP(ii,jj) = edrdist;
      plx.dist.edrP(jj,ii) = edrdist;
    
    end
    
  end
end

plx.README     = getREADME();
plx.README.cfg = getCFGREADME();



function README = getREADME()
  
  README.DESCRIPTION          = ['Pulsogram response complexity/similarity analysis: ',VERSION];
  README.time_base__sec       = 'Reference pulsogram timestamp (sec)';
  
  README.dist.DESCRIPTION     = 'Trajectory and Pulsogram similarity analysis';
  README.dist.dist            = 'N-dimensional trajectory between each pulsogram y-script for each epoch';
  README.dist.euc_dist        = 'Average Euclidean distance between each y-strip for each epoch';
  README.dist.mean_step       = 'Average of dist.euc_dist across all epochs';
  README.dist.mhausdorff      = 'Modified Hausdorff distance between all epoch pairs';
  README.dist.mhausdorffP     = 'Modified Hausdorff distance up to the paroxysmal point + grace period between all epoch pairs';
  README.dist.dtw             = 'Dynamic time warp distance between all epoch pairs';
  README.dist.dtwP            = 'Dynamic time warp distance up to the paroxysmal point + grace period between all epoch pairs';
  README.dist.edr             = 'Edit distance between all epoch pairs';
  README.dist.edrP            = 'Edit distance up to the paroxysmal point + grace period between all epoch pairs';

  README.pcadist.DESCRIPTION  = 'Pulsogram trajectory distances calculated in PCA space';
  README.pcadist.dist         = 'N-dimensional trajectory between each PCA scores for each epoch';
  README.pcadist.mah_dist     = 'Mahalanobis distance between each PCA score for each epoch';
  README.pcadist.euc_dist     = 'Average Euclidean distance between each PCA score for each epoch';
  README.pcadist.mean_step    = 'Average of dist.euc_dist across all epochs';
  
  README.seg.DESCRIPTION      = 'Angular segmentation of the pulsogram response';
  README.seg.peaks            = 'Detected trajectory vector angle peaks';
  README.seg.troughs          = 'Detected trajectory vector angle troughs';
  README.seg.angles           = 'Trajectory vector angles for the entire epoch';
  README.seg.idx_angles       = 'Timestamp indices for angular values';
  README.seg.idx_peaks        = 'Timestamp indices for angular peaks';
  README.seg.idx_troughs      = 'Timestamp indices for angular troughs';
  README.seg.idx_segs         = 'Timestamp indices for angular segment boundaries';
  
  README.vtx.DESCRIPTION      = 'Douglas-Peucker trajectory simplication';
  README.vtx.idx              = 'Timestamp index for simplified trajectory vertices';
  README.vtx.tol              = 'Tolerance distance used for DP algorithm';
  README.vtx.counts           = 'Vertex counts for each epoch';
end

function README = getCFGREADME()

  README.DESCRIPTION                  = 'Complexity analysis configuration settings';

  README.cfg.pulse.DESCRIPTION        = 'Stimulus pulse information';
  README.cfg.pulse.pre_pulse__ms      = 'Amount of pre-pulse time for pulsogram extraction (ms)';
  README.cfg.pulse.offset_adjust__ms  = 'EEG response offset adjustment (ms)';
  README.cfg.pulse.length__ms         = 'Duration of stimulus pulse (ms)';
  README.cfg.pulse.onset__sec         = 'Start of each stimulus pulse wrt to recording (sec)';
  README.cfg.pulse.offset__sec        = 'End of each stimulus pulse wrt to recording (sec)';
  README.cfg.pulse.fs__Hz             = 'Pulse frequency (Hz)';
    
  README.cfg.burst.DESCRIPTION        = 'Stimulation epoch (burst) information';
  README.cfg.burst.onset__sec         = 'Start of each stiumulation epoch wrt to recording (sec)';
  README.cfg.burst.offset__sec        = 'End of each stimulation epoch wrt to recording (sec)';
  README.cfg.burst.seizure            = 'TRUE if the seizure was marked for the corresponding epoch';
  
  README.seg.DESCRIPTION              = 'Angular segmentation configurations';
  README.seg.avg__sec                 = 'Moving average window for trajectory angles (sec)';
  README.seg.avg_span                 = 'Moving average window for trajectory angles (# samples)';
  README.seg.angle_threshold__deg     = 'Threshold angle for peak detection (180-thresthold for troughs) (sec)';
  README.seg.angle_prominence__deg    = 'Minimum prominent angle for peak detection';
  README.seg.min_step__sec            = 'Minimum separation between peaks (sec)';
  README.seg.min_step                 = 'Minimum separation between peaks (# samples)';
  README.seg.min_step_k               = 'Minimum separation dynamic scaler';
  README.seg.max_corr                 = 'Maximum correlation heuristic for average response between segments';
  
  README.vtx.DESCRIPTION              = 'Configuratrion for Douglas-Peucker trajectory simplification algorithm';
  README.vtx.vertices_per_sec         = 'Target average vertices per second after simplification';
  README.vtx.targetV                  = 'Target total number of vertices after simplification';
  
  README.szlist.DESCRIPTION           = 'Seizure information';
  README.szlist.Epoch                 = 'Epoch number for each seizure';
  README.szlist.ParoxysmalStart__sec  = 'Time of paroxysmal point for each seizure wrt to recording (sec)';
end


end
