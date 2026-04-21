function peak_info = inspect_figure4_peak_times_2024a(figure4_mat)
% Inspect 30 s and 60 s Figure 4 peak detections from a saved sidecar MAT.

  if nargin < 1 || figure4_mat == ""
    figure4_mat = "/Users/benjamin/Downloads/AnimalData/QC_Figures/016A019B020C022D-260324-174051/EEGA/figure_4_full_record_ca1l.mat";
  end

  dat = load(char(figure4_mat));
  tt = dat.raw_rms_tt_sec(:);
  y = dat.raw_rms(:);

  peak_info = struct();
  peak_info.figure4_mat = string(figure4_mat);
  peak_info.fast = compute_one(tt, y, 30, 300);
  peak_info.slow = compute_one(tt, y, 60, 300);

  fprintf('FAST_30S_COUNT=%d\n', numel(peak_info.fast.peak_times_sec));
  fprintf('FAST_30S_HOURS=\n');
  disp((peak_info.fast.peak_times_sec(:).' ./ 3600));
  fprintf('SLOW_60S_COUNT=%d\n', numel(peak_info.slow.peak_times_sec));
  fprintf('SLOW_60S_HOURS=\n');
  disp((peak_info.slow.peak_times_sec(:).' ./ 3600));
end


function out = compute_one(tt, y, smooth_sec, baseline_sec)
  y_sm = gaussian_smooth_timecourse_local(y, tt, smooth_sec);
  y_base = gaussian_smooth_timecourse_local(y, tt, baseline_sec);
  y_minus = y_sm - y_base;
  y_accel = compute_time_acceleration_local(y_minus, tt);
  y_env = moving_rms_timecourse_local(y_accel, tt, baseline_sec);
  [peak_times_sec, peak_vals, peak_threshold] = detect_threshold_segment_peaks_local(y_env, y_accel, tt);
  out = struct();
  out.smooth_sec = smooth_sec;
  out.baseline_sec = baseline_sec;
  out.peak_times_sec = peak_times_sec;
  out.peak_values = peak_vals;
  out.peak_threshold = peak_threshold;
end


function y_sm = gaussian_smooth_timecourse_local(y, tt, sigma_sec)
  y = y(:);
  tt = tt(:);
  if numel(y) <= 1 || sigma_sec <= 0
    y_sm = y;
    return;
  end
  dt = median(diff(tt), 'omitnan');
  if ~isfinite(dt) || dt <= 0
    y_sm = y;
    return;
  end
  sigma_samples = max(1, sigma_sec / dt);
  half_width = max(3, ceil(4 * sigma_samples));
  xx = (-half_width:half_width).';
  kernel = exp(-0.5 * (xx / sigma_samples) .^ 2);
  kernel = kernel / sum(kernel);
  valid = isfinite(y);
  y0 = y;
  y0(~valid) = 0;
  numer = conv(y0, kernel, 'same');
  denom = conv(double(valid), kernel, 'same');
  y_sm = numer ./ max(denom, eps);
  y_sm(denom <= 0) = nan;
end


function accel = compute_time_acceleration_local(y, tt)
  y = y(:);
  tt = tt(:);
  accel = nan(size(y));
  if numel(y) < 3
    return;
  end
  dt = gradient(tt);
  vel = gradient(y) ./ max(dt, eps);
  accel = gradient(vel) ./ max(dt, eps);
end


function y_rms = moving_rms_timecourse_local(y, tt, window_sec)
  y = y(:);
  tt = tt(:);
  y_rms = nan(size(y));
  if numel(y) <= 1
    return;
  end
  dt = median(diff(tt), 'omitnan');
  if ~isfinite(dt) || dt <= 0
    return;
  end
  nwin = max(1, round(window_sec / dt));
  if nwin <= 1
    y_rms = abs(y);
    return;
  end
  kernel = ones(nwin, 1) / nwin;
  y_rms = sqrt(conv(y .^ 2, kernel, 'same'));
end


function [peak_locs_tt, peak_vals, peak_threshold] = detect_threshold_segment_peaks_local(envelope_y, accel_y, tt)
  envelope_y = envelope_y(:);
  accel_y = accel_y(:);
  tt = tt(:);
  peak_threshold = 3 * std(envelope_y, 'omitnan');
  above = envelope_y > peak_threshold;
  dmask = diff([false; above; false]);
  seg_start = find(dmask == 1);
  seg_end = find(dmask == -1) - 1;
  peak_locs_tt = nan(numel(seg_start), 1);
  peak_vals = nan(numel(seg_start), 1);
  for ii = 1:numel(seg_start)
    idx = seg_start(ii):seg_end(ii);
    [~, local_idx] = max(abs(accel_y(idx)));
    peak_idx = idx(local_idx);
    peak_locs_tt(ii) = tt(peak_idx);
    peak_vals(ii) = envelope_y(peak_idx);
  end
  valid = isfinite(peak_locs_tt) & isfinite(peak_vals);
  peak_locs_tt = peak_locs_tt(valid);
  peak_vals = peak_vals(valid);
end
