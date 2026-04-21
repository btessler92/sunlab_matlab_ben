function debug_figure4a_peak_counts_2024a(block_name)
  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);
  time_range = [0; double(thead.stopTime - thead.startTime)];

  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(time_range);
  tdat.streams.RawA.getstreamdata = 'Deferred load for RawA';
  tdat = sunlab.tdt.getstreamdata(tdat, {'RawA'});
  sig = single(tdat.streams.RawA.data(1, :));
  fs = double(tdat.streams.RawA.fs);

  stride = max(1, round(fs / 128));
  sig_small = double(sig(1:stride:end));
  fs_small = fs / stride;
  nwin = max(256, round(8 * fs_small));
  noverlap = round(0.875 * nwin);
  step = max(1, nwin - noverlap);
  starts = 1:step:max(1, numel(sig_small) - nwin + 1);
  rms_vals = nan(numel(starts), 1);
  tt = nan(numel(starts), 1);
  for ii = 1:numel(starts)
    idx = starts(ii):min(numel(sig_small), starts(ii) + nwin - 1);
    x = sig_small(idx) - median(sig_small(idx), 'omitnan');
    rms_vals(ii) = sqrt(mean(x .^ 2, 'omitnan'));
    tt(ii) = ((idx(1) + idx(end)) / 2 - 1) / fs_small;
  end

  r30 = gaussian_smooth_timecourse_local(rms_vals, tt, 30);
  r60 = gaussian_smooth_timecourse_local(rms_vals, tt, 60);
  r5 = gaussian_smooth_timecourse_local(rms_vals, tt, 300);
  m30 = r30 - r5;
  m60 = r60 - r5;
  a30 = compute_time_acceleration_local(m30, tt);
  a60 = compute_time_acceleration_local(m60, tt);
  e30 = moving_rms_timecourse_local(a30, tt, 300);
  e60 = moving_rms_timecourse_local(a60, tt, 300);

  [n30, thr30] = count_candidate_peaks_local(e30, tt, 300, 600);
  [n60, thr60] = count_candidate_peaks_local(e60, tt, 300, 600);

  fprintf('Block: %s\n', string(block_name));
  fprintf('30 s curve: nPeaks=%d threshold=%g\n', n30, thr30);
  fprintf('60 s curve: nPeaks=%d threshold=%g\n', n60, thr60);
end

function y_sm = gaussian_smooth_timecourse_local(y, tt, sigma_sec)
  y = double(y(:));
  tt = double(tt(:));
  dt = median(diff(tt), 'omitnan');
  sigma_bins = max(1, sigma_sec / dt);
  half_width = max(3, ceil(4 * sigma_bins));
  kk = (-half_width:half_width).';
  ww = exp(-0.5 * (kk / sigma_bins) .^ 2);
  ww = ww / sum(ww);
  bad = ~isfinite(y);
  if any(bad)
    y(bad) = interp1(find(~bad), y(~bad), find(bad), 'linear', 'extrap');
  end
  y_sm = conv(y, ww, 'same');
end

function accel = compute_time_acceleration_local(y, tt)
  y = double(y(:));
  tt = double(tt(:));
  vel = gradient(y, tt);
  accel = gradient(vel, tt);
end

function y_rms = moving_rms_timecourse_local(y, tt, window_sec)
  y = double(y(:));
  tt = double(tt(:));
  dt = median(diff(tt), 'omitnan');
  win_bins = max(3, round(window_sec / dt));
  kernel = ones(win_bins, 1) / win_bins;
  y_rms = sqrt(conv(y .^ 2, kernel, 'same'));
end

function [n, thr] = count_candidate_peaks_local(y, tt, min_width_sec, max_width_sec)
  y = double(y(:));
  tt = double(tt(:));
  thr = 3 * std(y, 0, 'omitnan');
  n = 0;
  dt = median(diff(tt), 'omitnan');
  if ~isfinite(thr) || thr <= 0 || ~isfinite(dt) || dt <= 0
    return
  end
  total_span = tt(end) - tt(1);
  if ~isfinite(total_span) || total_span < min_width_sec
    return
  end
  min_width_bins = max(1, round(min_width_sec / dt));
  max_width_bins = max(min_width_bins, round(max_width_sec / dt));
  max_allowed_distance = max(1, numel(y) - 1);
  min_width_bins = min(min_width_bins, max_allowed_distance);
  max_width_bins = min(max_width_bins, max_allowed_distance);
  min_distance_bins = min(max(1, round(min_width_sec / dt)), max_allowed_distance);
  [~, ~, widths] = findpeaks(y, ...
    'MinPeakHeight', thr, ...
    'MinPeakDistance', min_distance_bins, ...
    'MinPeakWidth', min_width_bins, ...
    'WidthReference', 'halfheight');
  n = sum(widths <= max_width_bins);
end
