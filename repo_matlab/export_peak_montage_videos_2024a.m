function outputs = export_peak_montage_videos_2024a(block_name, pair_name, channel_index, figure_tag, blkdir_override)
% Export local montage videos around detected Figure 4 peaks.
% Top row: Cam1 and Cam2 snippets.
% Bottom row: full-width stacked raw traces with a moving red time bar.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || pair_name == ""
    pair_name = "A";
  end
  if nargin < 3 || isempty(channel_index)
    channel_index = 1;
  end
  if nargin < 4 || figure_tag == ""
    figure_tag = "figure_4";
  end
  if nargin < 5
    blkdir_override = [];
  end

  block_name = string(block_name);
  pair_name = string(pair_name);
  channel_index = double(channel_index);
  figure_tag = string(lower(figure_tag));

  repo_root = configure_headless_2024a();
  if ~isempty(blkdir_override)
    blkdir = char(string(blkdir_override));
  else
    blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  end
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  raw_store = "Raw" + pair_name;
  eeg_store = "EEG" + pair_name;
  channel_labels = get_display_channel_labels_2024a(12);
  chan_label = channel_labels(channel_index);
  chan_stem = lower(regexprep(char(chan_label), '[^A-Za-z0-9]+', ''));

  organized_dir = get_qc_dashboard_output_dir_2024a(block_name, eeg_store);
  figure4_mat = fullfile(organized_dir, sprintf('%s_full_record_%s.mat', char(figure_tag), chan_stem));
  assert(exist(figure4_mat, 'file') == 2, 'Figure 4 sidecar MAT not found: %s', figure4_mat);
  fig4 = load(figure4_mat);

  [peak_times_sec, peak_envelope, peak_threshold] = detect_30s_peak_times(fig4.raw_rms_tt_sec, fig4.raw_rms);
  thead = sunlab.tdt.tdtsplit(blkdir, Inf);
  camera_info = get_camera_sources(blkdir, thead);
  duration_sec = double(thead.stopTime - thead.startTime);
  peak_times_sec = peak_times_sec(:);
  keep_mask = peak_times_sec >= 0 & peak_times_sec <= duration_sec;
  peak_times_sec = peak_times_sec(keep_mask);

  outdir = fullfile(organized_dir, sprintf('%s_peak_montages_%s', char(figure_tag), chan_stem));
  if ~isfolder(outdir)
    mkdir(outdir);
  end

  outputs = struct();
  outputs.block_name = block_name;
  outputs.pair_name = pair_name;
  outputs.channel_index = channel_index;
  outputs.channel_label = chan_label;
  outputs.figure4_mat = string(figure4_mat);
  outputs.peak_times_sec = peak_times_sec;
  outputs.peak_threshold = peak_threshold;
  outputs.clip_dir = string(outdir);
  outputs.videos = strings(numel(peak_times_sec), 1);
  outputs.trace_pngs = strings(numel(peak_times_sec), 1);
  outputs.clip_ranges_sec = nan(numel(peak_times_sec), 2);
  outputs.timings = repmat(struct('camera_snippet_sec', nan, 'raw_load_sec', nan, 'trace_png_sec', nan, 'ffmpeg_sec', nan), numel(peak_times_sec), 1);

  if isempty(peak_times_sec)
    fprintf('No qualifying 30 s peaks found for %s %s.\n', block_name, chan_label);
    return;
  end

  for kk = 1:numel(peak_times_sec)
    peak_sec = peak_times_sec(kk);
    clip_range = [max(0, peak_sec - 120), min(duration_sec, peak_sec + 120)];
    outputs.clip_ranges_sec(kk, :) = clip_range;

    clip_stub = sprintf('peak_%02d_%0.4gh_pm2min', kk, peak_sec / 3600);
    clip_stub = strrep(clip_stub, '.', 'p');
    video_out = fullfile(outdir, sprintf('%s_montage.mp4', clip_stub));
    meta_out = fullfile(outdir, sprintf('%s_meta.mat', clip_stub));
    trace_png = fullfile(outdir, sprintf('%s_trace_panel.png', clip_stub));

    fprintf('Peak %d/%d | %.4f h | clip [%.1f, %.1f] s\n', kk, numel(peak_times_sec), peak_sec / 3600, clip_range(1), clip_range(2));

    cam_load_sec = 0;
    fprintf('  camera clip inputs: direct ffmpeg trim from source AVIs\n');

    t_stage = tic;
    [raw_clip, raw_fs] = load_store_window_all_channels(blkdir, thead, char(raw_store), clip_range);
    raw_load_sec = toc(t_stage);
    fprintf('  raw load: %.3f s\n', raw_load_sec);

    t_stage = tic;
    render_trace_panel_png(trace_png, raw_clip, raw_fs, clip_range, peak_sec, channel_labels, chan_label, raw_store);
    trace_png_sec = toc(t_stage);
    fprintf('  trace png: %.3f s\n', trace_png_sec);

    t_stage = tic;
    cam1_clip = build_camera_clip_spec(camera_info.cam1_path, camera_info.cam1_onset_sec, camera_info.cam1_frame_idx, clip_range);
    cam2_clip = build_camera_clip_spec(camera_info.cam2_path, camera_info.cam2_onset_sec, camera_info.cam2_frame_idx, clip_range);
    compose_montage_ffmpeg(video_out, cam1_clip, cam2_clip, trace_png, clip_range);
    ffmpeg_sec = toc(t_stage);
    fprintf('  ffmpeg compose: %.3f s\n', ffmpeg_sec);

    clip_meta = struct();
    clip_meta.block_name = block_name;
    clip_meta.pair_name = pair_name;
    clip_meta.channel_label = chan_label;
    clip_meta.raw_store = raw_store;
    clip_meta.eeg_store = eeg_store;
    clip_meta.figure_tag = figure_tag;
    clip_meta.peak_time_sec = peak_sec;
    clip_meta.peak_time_hr = peak_sec / 3600;
    clip_meta.clip_range_sec = clip_range;
    clip_meta.raw_fs = raw_fs;
    clip_meta.cam1_ts_sec = camera_info.cam1_onset_sec;
    clip_meta.cam2_ts_sec = camera_info.cam2_onset_sec;
    clip_meta.cam1_clip = cam1_clip;
    clip_meta.cam2_clip = cam2_clip;
    clip_meta.peak_threshold = peak_threshold;
    clip_meta.peak_envelope = peak_envelope;
    clip_meta.trace_png = string(trace_png);
    clip_meta.timings = struct('camera_snippet_sec', cam_load_sec, 'raw_load_sec', raw_load_sec, 'trace_png_sec', trace_png_sec, 'ffmpeg_sec', ffmpeg_sec);
    save(meta_out, '-struct', 'clip_meta');

    outputs.videos(kk) = string(video_out);
    outputs.trace_pngs(kk) = string(trace_png);
    outputs.timings(kk) = clip_meta.timings;
  end

  fprintf('Exported %d peak montage clips to %s\n', numel(outputs.videos), outdir);
end


function [peak_times_sec, envelope_y, peak_threshold] = detect_30s_peak_times(tt, raw_rms)
  smooth_sec_fast = 30;
  smooth_sec_med = 5 * 60;
  raw_rms = raw_rms(:);
  tt = tt(:);
  rms_fast = gaussian_smooth_timecourse(raw_rms, tt, smooth_sec_fast);
  rms_med = gaussian_smooth_timecourse(raw_rms, tt, smooth_sec_med);
  rms_fast_minus_base = rms_fast - rms_med;
  rms_accel_fast = compute_time_acceleration(rms_fast_minus_base, tt);
  envelope_y = moving_rms_timecourse(rms_accel_fast, tt, smooth_sec_med);
  [peak_times_sec, ~, peak_threshold] = detect_threshold_segment_peaks(envelope_y, rms_accel_fast, tt);
end


function camera_info = get_camera_sources(blkdir, thead)
  [~, cam_dat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {'Cam1','Cam2'});
  camera_info = struct();
  camera_info.cam1_path = resolve_camera_path(blkdir, 'Cam1');
  camera_info.cam2_path = resolve_camera_path(blkdir, 'Cam2');
  camera_info.cam1_onset_sec = [];
  camera_info.cam2_onset_sec = [];
  camera_info.cam1_frame_idx = [];
  camera_info.cam2_frame_idx = [];
  camera_info.cam1_start_sec = 0;
  camera_info.cam2_start_sec = 0;
  if isfield(cam_dat, 'epocs') && isfield(cam_dat.epocs, 'Cam1') && isfield(cam_dat.epocs.Cam1, 'onset')
    camera_info.cam1_onset_sec = cam_dat.epocs.Cam1.onset(:);
    if isfield(cam_dat.epocs.Cam1, 'data')
      camera_info.cam1_frame_idx = cam_dat.epocs.Cam1.data(:);
    end
    if ~isempty(camera_info.cam1_onset_sec)
      camera_info.cam1_start_sec = camera_info.cam1_onset_sec(1);
    end
  end
  if isfield(cam_dat, 'epocs') && isfield(cam_dat.epocs, 'Cam2') && isfield(cam_dat.epocs.Cam2, 'onset')
    camera_info.cam2_onset_sec = cam_dat.epocs.Cam2.onset(:);
    if isfield(cam_dat.epocs.Cam2, 'data')
      camera_info.cam2_frame_idx = cam_dat.epocs.Cam2.data(:);
    end
    if ~isempty(camera_info.cam2_onset_sec)
      camera_info.cam2_start_sec = camera_info.cam2_onset_sec(1);
    end
  end
end


function path_out = resolve_camera_path(blkdir, cam_name)
  listing = dir(fullfile(blkdir, ['*_' cam_name '.avi']));
  if isempty(listing)
    path_out = "";
  else
    path_out = fullfile(blkdir, listing(1).name);
  end
end


function [cam_data, cam_paths, temp_files] = build_camera_snippets(blkdir, thead, clip_range, temp_stub)
  [~, epoc_dat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {}, 'T1', clip_range(1), 'T2', clip_range(2));
  tev_listing = dir(fullfile(blkdir, '*.tev'));
  assert(~isempty(tev_listing), 'No TEV file found in %s', blkdir);
  epoc_dat.info.TEV = fullfile(blkdir, tev_listing(1).name);
  cam_data = struct();
  cam_paths = struct();
  temp_files = strings(0, 1);

  [ts1, ts2] = sunlab.seizurego.extractVideo(epoc_dat, clip_range, blkdir, temp_stub);
  cam_data.cam1_ts_sec = force_column(ts1);
  cam_data.cam2_ts_sec = force_column(ts2);
  cam_paths.cam1 = resolve_video_outfile(temp_stub + "_Cam1");
  cam_paths.cam2 = resolve_video_outfile(temp_stub + "_Cam2");
  temp_files = [temp_files; string(cam_paths.cam1); string(cam_paths.cam2); string(cam_paths.cam1) + ".sub"; string(cam_paths.cam2) + ".sub"];
end


function path_out = resolve_video_outfile(path_stub)
  candidates = [string(path_stub) + ".mp4", string(path_stub) + ".MP4", string(path_stub)];
  path_out = "";
  for ii = 1:numel(candidates)
    if exist(candidates(ii), 'file') == 2
      path_out = candidates(ii);
      return;
    end
  end
end


function [sig, fs] = load_store_window_all_channels(blkdir, thead, store_name, clip_range)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(clip_range(:));
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  sig = single(tdat.streams.(store_name).data);
  fs = double(tdat.streams.(store_name).fs);
end


function render_trace_panel_png(trace_png, raw_clip, raw_fs, clip_range, peak_sec, channel_labels, chan_label, raw_store)
  [trace_x, trace_y, trace_offsets, trace_ylim] = build_trace_display(raw_clip, raw_fs, clip_range, channel_labels);
  fig = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1600 520]);
  cleanup_obj = onCleanup(@() safe_close(fig));
  ax = axes(fig);
  hold(ax, 'on');
  plot(ax, trace_x, trace_y, 'LineWidth', 0.8);
  xlim(ax, [-120, 120]);
  ylim(ax, trace_ylim);
  [offsets_sorted, sort_idx] = sort(trace_offsets, 'ascend');
  yticks(ax, offsets_sorted);
  yticklabels(ax, channel_labels(sort_idx));
  xlabel(ax, 'Time relative to peak (s)');
  ylabel(ax, 'Channel');
  title(ax, sprintf('%s all-channel raw traces | peak %.4g h | clip [%0.1f, %0.1f] s', ...
    raw_store, peak_sec / 3600, clip_range(1), clip_range(2)), 'Interpreter', 'none');
  grid(ax, 'on');
  exportgraphics(fig, trace_png, 'Resolution', 110);
end


function [trace_x, trace_y, offsets, ylims] = build_trace_display(raw_clip, raw_fs, clip_range, channel_labels)
  centered = double(raw_clip) - median(double(raw_clip), 2, 'omitnan');
  scale = prctile(abs(centered(:)), 95);
  if ~isfinite(scale) || scale <= 0
    scale = 1;
  end
  trace_units = 2.5;
  disp_sig = max(min(centered / scale, trace_units), -trace_units);

  max_points = 4000;
  n_samp = size(disp_sig, 2);
  stride = max(1, ceil(n_samp / max_points));
  idx = 1:stride:n_samp;
  clip_mid_sec = mean(clip_range);
  trace_x = (((idx - 1) ./ raw_fs) + clip_range(1) - clip_mid_sec).';

  n_chan = numel(channel_labels);
  spacing = 2 * trace_units + 1.5;
  offsets = spacing * (n_chan:-1:1);
  trace_y = nan(numel(idx), n_chan);
  for cc = 1:n_chan
    trace_y(:, cc) = disp_sig(cc, idx).' + offsets(cc);
  end
  ylims = [min(trace_y(:)) - 2, max(trace_y(:)) + 2];
end


function clip_spec = build_camera_clip_spec(path_in, onset_sec, frame_idx, clip_range)
  clip_spec = struct('path', string(path_in), 'has_frames', false, 'start_frame0', 0, 'end_frame0', 0, ...
    'start_pad_sec', 0, 'stop_pad_sec', clip_range(2) - clip_range(1));
  if path_in == "" || exist(path_in, 'file') ~= 2 || isempty(onset_sec) || isempty(frame_idx)
    return;
  end
  onset_sec = onset_sec(:);
  frame_idx = frame_idx(:);
  mask = onset_sec >= clip_range(1) & onset_sec <= clip_range(2) & isfinite(frame_idx) & frame_idx >= 1;
  if ~any(mask)
    return;
  end
  sel_onset = onset_sec(mask);
  sel_frame = frame_idx(mask);
  clip_spec.has_frames = true;
  clip_spec.start_frame0 = max(0, round(sel_frame(1) - 1));
  clip_spec.end_frame0 = max(clip_spec.start_frame0, round(sel_frame(end) - 1));
  clip_spec.start_pad_sec = max(0, sel_onset(1) - clip_range(1));
  clip_spec.stop_pad_sec = max(0, clip_range(2) - sel_onset(end));
end


function compose_montage_ffmpeg(video_out, cam1_clip, cam2_clip, trace_png, clip_range)
  ffmpeg_path = strtrim(system_capture('which ffmpeg'));
  assert(~isempty(ffmpeg_path), 'ffmpeg not found on PATH.');

  clip_dur = clip_range(2) - clip_range(1);
  trace_w = 1600;
  trace_h = 520;
  top_h = 448;
  bar_w = 4;
  usable_w = trace_w - bar_w;
  xpos_expr = sprintf('%d+%d*(t/%0.6f)', 0, usable_w, clip_dur);

  cam1_in = choose_existing_or_color_frame_input(cam1_clip, clip_dur, 'cam1');
  cam2_in = choose_existing_or_color_frame_input(cam2_clip, clip_dur, 'cam2');

  filter_complex = sprintf(['%s' ...
    '%s' ...
    '[2:v]scale=%d:%d[tracebg];' ...
    '[3:v]scale=%d:%d[bar];' ...
    '[tracebg][bar]overlay=x=%s:y=0[trace];' ...
    '[cam1][cam2]hstack=inputs=2[top];' ...
    '[top][trace]vstack=inputs=2[out]'], ...
    camera_filter_stage(0, cam1_clip, 'cam1'), ...
    camera_filter_stage(1, cam2_clip, 'cam2'), ...
    trace_w, trace_h, bar_w, trace_h, xpos_expr);

  cmd = sprintf('%s -y %s %s -loop 1 -framerate 10 -t %.6f -i %s -f lavfi -t %.6f -i color=c=red:s=%dx%d:r=10 -filter_complex %s -map %s -r 10 -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p -movflags +faststart -shortest %s', ...
    shell_quote(ffmpeg_path), cam1_in, cam2_in, clip_dur, shell_quote(trace_png), clip_dur, bar_w, trace_h, shell_quote(filter_complex), shell_quote('[out]'), shell_quote(video_out));

  [status, out_text] = system(cmd);
  assert(status == 0, 'ffmpeg compose failed:\n%s', out_text);
end


function cleanup_temp_files(files_in)
  files_in = string(files_in);
  for ii = 1:numel(files_in)
    if exist(files_in(ii), 'file') == 2
      delete(files_in(ii));
    end
  end
end


function input_arg = choose_existing_or_color_frame_input(clip_spec, clip_dur, tag)
  if clip_spec.has_frames && clip_spec.path ~= "" && exist(clip_spec.path, 'file') == 2
    input_arg = sprintf('-i %s', shell_quote(clip_spec.path));
  else
    input_arg = sprintf('-f lavfi -t %.6f -i color=c=black:s=800x448:r=10', clip_dur);
    fprintf('  %s missing; using black filler input\n', tag);
  end
end


function out = camera_filter_stage(input_idx0, clip_spec, label)
  if clip_spec.has_frames
    out = sprintf(['[%d:v]select=between(n\\,%d\\,%d),' ...
      'setpts=N/(10*TB),' ...
      'tpad=start_duration=%0.6f:stop_duration=%0.6f,' ...
      'fps=10,scale=800:448:force_original_aspect_ratio=decrease,' ...
      'pad=800:448:(ow-iw)/2:(oh-ih)/2,setsar=1[%s];'], ...
      input_idx0, clip_spec.start_frame0, clip_spec.end_frame0, ...
      clip_spec.start_pad_sec, clip_spec.stop_pad_sec, label);
  else
    out = sprintf('[%d:v]fps=10,scale=800:448,setsar=1[%s];', input_idx0, label);
  end
end


function y_sm = gaussian_smooth_timecourse(y, tt, sigma_sec)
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


function accel = compute_time_acceleration(y, tt)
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


function y_rms = moving_rms_timecourse(y, tt, window_sec)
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


function [peak_locs_tt, peak_vals, peak_threshold] = detect_threshold_segment_peaks(envelope_y, accel_y, tt)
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


function x = force_column(x)
  if isempty(x)
    x = zeros(0, 1);
  else
    x = x(:);
  end
end


function txt = system_capture(cmd)
  [status, txt] = system(cmd);
  assert(status == 0, 'Command failed: %s', cmd);
end


function out = shell_quote(str_in)
  str_in = char(string(str_in));
  out = ['''' strrep(str_in, '''', '''"''"''') ''''];
end


function safe_close(fig)
  if ~isempty(fig) && isgraphics(fig)
    close(fig);
  end
end
