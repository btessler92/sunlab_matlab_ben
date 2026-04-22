function outputs = export_peak_sync_test_2024a(block_name, pair_name, channel_index, peak_index, half_window_sec, blkdir_override)
% Export a short exact-sync montage test around one detected Figure 4 peak.
% Uses exact camera frame mapping from TDT onsets and burns wall-clock time
% into each camera panel.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || pair_name == ""
    pair_name = "A";
  end
  if nargin < 3 || isempty(channel_index)
    channel_index = 1;
  end
  if nargin < 4 || isempty(peak_index)
    peak_index = 1;
  end
  if nargin < 5 || isempty(half_window_sec)
    half_window_sec = 10;
  end
  if nargin < 6
    blkdir_override = [];
  end

  block_name = string(block_name);
  pair_name = string(pair_name);
  channel_index = double(channel_index);
  peak_index = double(peak_index);
  half_window_sec = double(half_window_sec);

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
  figure4_mat = fullfile(organized_dir, sprintf('figure_4_full_record_%s.mat', chan_stem));
  assert(exist(figure4_mat, 'file') == 2, 'Figure 4 sidecar MAT not found: %s', figure4_mat);
  fig4 = load(figure4_mat);

  peak_times_sec = detect_30s_peak_times_local(fig4.raw_rms_tt_sec, fig4.raw_rms);
  assert(~isempty(peak_times_sec), 'No 30 s peaks found.');
  assert(peak_index >= 1 && peak_index <= numel(peak_times_sec), 'peak_index out of range.');
  peak_sec = peak_times_sec(peak_index);

  thead = sunlab.tdt.tdtsplit(blkdir, Inf);
  duration_sec = double(thead.stopTime - thead.startTime);
  clip_range = [max(0, peak_sec - half_window_sec), min(duration_sec, peak_sec + half_window_sec)];

  camera_info = load_camera_info_local(blkdir, thead);

  t_stage = tic;
  [raw_clip, raw_fs] = load_store_window_all_channels_local(blkdir, thead, char(raw_store), clip_range);
  raw_load_sec = toc(t_stage);

  t_stage = tic;
  outputs = render_sync_test_video_local(block_name, raw_store, eeg_store, chan_label, organized_dir, raw_clip, raw_fs, ...
    clip_range, peak_sec, camera_info, channel_labels, peak_index, half_window_sec, thead.startTime);
  outputs.raw_load_sec = raw_load_sec;
  outputs.render_sec = toc(t_stage);

  fprintf('Rendered sync test clip:\n- %s\n', outputs.video_path);
  fprintf('timing: raw load %.3f s | render %.3f s\n', outputs.raw_load_sec, outputs.render_sec);
end


function peak_times_sec = detect_30s_peak_times_local(tt, raw_rms)
  tt = tt(:);
  raw_rms = raw_rms(:);
  rms_fast = gaussian_smooth_timecourse_local(raw_rms, tt, 30);
  rms_med = gaussian_smooth_timecourse_local(raw_rms, tt, 300);
  rms_fast_minus_base = rms_fast - rms_med;
  rms_accel_fast = compute_time_acceleration_local(rms_fast_minus_base, tt);
  env = moving_rms_timecourse_local(rms_accel_fast, tt, 300);
  [peak_times_sec, ~] = detect_threshold_segment_peaks_local(env, rms_accel_fast, tt);
end


function info = load_camera_info_local(blkdir, thead)
  [~, cam_dat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {'Cam1','Cam2'});
  info = struct();
  info.cam1_path = resolve_camera_path_local(blkdir, 'Cam1');
  info.cam2_path = resolve_camera_path_local(blkdir, 'Cam2');
  info.cam1_onset_sec = cam_dat.epocs.Cam1.onset(:);
  info.cam2_onset_sec = cam_dat.epocs.Cam2.onset(:);
  info.cam1_frame_counter = cam_dat.epocs.Cam1.data(:);
  info.cam2_frame_counter = cam_dat.epocs.Cam2.data(:);
  info.cam1_avi_frame_idx = (1:numel(info.cam1_onset_sec)).';
  info.cam2_avi_frame_idx = (1:numel(info.cam2_onset_sec)).';
end


function path_out = resolve_camera_path_local(blkdir, cam_name)
  listing = dir(fullfile(blkdir, ['*_' cam_name '.avi']));
  assert(~isempty(listing), 'Camera AVI not found for %s', cam_name);
  path_out = fullfile(blkdir, listing(1).name);
end


function [sig, fs] = load_store_window_all_channels_local(blkdir, thead, store_name, clip_range)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(clip_range(:));
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  sig = single(tdat.streams.(store_name).data);
  fs = double(tdat.streams.(store_name).fs);
end


function outputs = render_sync_test_video_local(block_name, raw_store, eeg_store, chan_label, organized_dir, raw_clip, raw_fs, clip_range, peak_sec, camera_info, channel_labels, peak_index, half_window_sec, block_start_epoch)
  fps_out = 10;
  clip_dur = clip_range(2) - clip_range(1);
  t_rel = (0:(1 / fps_out):clip_dur).';
  if isempty(t_rel) || t_rel(end) < clip_dur
    t_rel(end + 1, 1) = clip_dur;
  end
  t_abs = clip_range(1) + t_rel;

  cam1_sel = map_camera_frames_local(camera_info.cam1_onset_sec, camera_info.cam1_avi_frame_idx, camera_info.cam1_frame_counter, t_abs);
  cam2_sel = map_camera_frames_local(camera_info.cam2_onset_sec, camera_info.cam2_avi_frame_idx, camera_info.cam2_frame_counter, t_abs);
  [cam1_frames, cam1_tmpdir] = read_needed_frames_local(camera_info.cam1_path, cam1_sel.frame_idx, 'cam1');
  [cam2_frames, cam2_tmpdir] = read_needed_frames_local(camera_info.cam2_path, cam2_sel.frame_idx, 'cam2');
  tmp_cleanup = onCleanup(@() cleanup_temp_dirs_local({cam1_tmpdir, cam2_tmpdir}));

  [trace_x, trace_y, trace_offsets, trace_ylim] = build_trace_display_local(raw_clip, raw_fs, clip_range, channel_labels);
  spec_panel = build_spectrogram_panel_local(raw_clip, raw_fs, clip_range, channel_labels);

  fig = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1600 980]);
  cleanup = onCleanup(@() safe_close_local(fig));
  ax1 = axes(fig, 'Position', [0.04 0.57 0.44 0.36]);
  im1 = image(ax1, zeros(448, 800, 3, 'uint8'));
  axis(ax1, 'image'); axis(ax1, 'off');

  ax2 = axes(fig, 'Position', [0.52 0.57 0.44 0.36]);
  im2 = image(ax2, zeros(448, 800, 3, 'uint8'));
  axis(ax2, 'image'); axis(ax2, 'off');

  ax3 = axes(fig, 'Position', [0.06 0.34 0.90 0.14]);
  hold(ax3, 'on');
  plot(ax3, trace_x, trace_y, 'LineWidth', 0.8);
  red_bar = line(ax3, [-half_window_sec -half_window_sec], trace_ylim, 'Color', [0.85 0 0], 'LineWidth', 1.2);
  xlim(ax3, [-half_window_sec, half_window_sec]);
  ylim(ax3, trace_ylim);
  [offsets_sorted, sort_idx] = sort(trace_offsets, 'ascend');
  yticks(ax3, offsets_sorted);
  yticklabels(ax3, channel_labels(sort_idx));
  xlabel(ax3, 'Time relative to peak (s)');
  ylabel(ax3, 'Channel');
  title(ax3, sprintf('%s all-channel raw traces | peak %.4f h | clip [%0.1f, %0.1f] s', ...
    raw_store, peak_sec / 3600, clip_range(1), clip_range(2)), 'Interpreter', 'none');
  grid(ax3, 'on');

  spec_axes = gobjects(spec_panel.n_chan, 1);
  spec_bar = gobjects(spec_panel.n_chan, 1);
  spec_bottom = 0.05;
  spec_total_h = 0.22;
  spec_gap = 0.003;
  spec_h = (spec_total_h - spec_gap * (spec_panel.n_chan - 1)) / spec_panel.n_chan;
  for cc = 1:spec_panel.n_chan
    ypos = spec_bottom + (spec_panel.n_chan - cc) * (spec_h + spec_gap);
    spec_axes(cc) = axes(fig, 'Position', [0.06 ypos 0.90 spec_h]);
    imagesc(spec_axes(cc), spec_panel.t_rel_sec, spec_panel.f_hz, spec_panel.spec_mag{cc});
    axis(spec_axes(cc), 'xy');
    xlim(spec_axes(cc), [-half_window_sec, half_window_sec]);
    ylim(spec_axes(cc), [1 80]);
    set(spec_axes(cc), 'YTick', [1 80], 'FontSize', 7);
    if cc < spec_panel.n_chan
      set(spec_axes(cc), 'XTickLabel', []);
    else
      xlabel(spec_axes(cc), 'Time relative to peak (s)');
    end
    ylabel(spec_axes(cc), channel_labels(cc), 'Rotation', 0, 'HorizontalAlignment', 'right', 'VerticalAlignment', 'middle');
    spec_bar(cc) = line(spec_axes(cc), [-half_window_sec -half_window_sec], [1 80], 'Color', [0.85 0 0], 'LineWidth', 0.8);
  end
  title(spec_axes(1), sprintf('%s all-channel spectrograms | linear freq 1-80 Hz', raw_store), 'Interpreter', 'none');

  sgtitle(fig, sprintf('%s sync test | %s | peak %d | +/- %.0f s', raw_store, chan_label, peak_index, half_window_sec), 'Interpreter', 'none');

  outdir = fullfile(organized_dir, sprintf('figure_4_peak_sync_test_%s', lower(regexprep(char(chan_label), '[^A-Za-z0-9]+', ''))));
  if ~isfolder(outdir)
    mkdir(outdir);
  end
  video_path = fullfile(outdir, sprintf('peak_%02d_%0.4gh_pm%0.0fs_sync_test.mp4', peak_index, peak_sec/3600, half_window_sec));
  video_path = strrep(video_path, '.', 'p');
  video_path = regexprep(video_path, 'mp4$', '.mp4');

  ffmpeg_path = strtrim(system_capture_local('which ffmpeg'));
  frame_tmpdir = fullfile(tempdir, ['codex_sync_frames_' char(java.util.UUID.randomUUID)]);
  mkdir(frame_tmpdir);
  frame_cleanup = onCleanup(@() cleanup_temp_dirs_local({frame_tmpdir}));

  for ii = 1:numel(t_rel)
    cur_rel = t_rel(ii) - half_window_sec;
    set(im1, 'CData', cam1_frames{cam1_sel.local_idx(ii)});
    set(im2, 'CData', cam2_frames{cam2_sel.local_idx(ii)});
    set(red_bar, 'XData', [cur_rel cur_rel]);
    for cc = 1:numel(spec_bar)
      set(spec_bar(cc), 'XData', [cur_rel cur_rel]);
    end

    title(ax1, sprintf('Cam1 | tgt %s EDT | sel %s EDT | d %+0.1f ms', ...
      format_wallclock_local(block_start_epoch + cam1_sel.target_time_sec(ii)), ...
      format_wallclock_local(block_start_epoch + cam1_sel.frame_time_sec(ii)), ...
      1000 * cam1_sel.delta_sec(ii)), 'Interpreter', 'none');
    title(ax2, sprintf('Cam2 | tgt %s EDT | sel %s EDT | d %+0.1f ms', ...
      format_wallclock_local(block_start_epoch + cam2_sel.target_time_sec(ii)), ...
      format_wallclock_local(block_start_epoch + cam2_sel.frame_time_sec(ii)), ...
      1000 * cam2_sel.delta_sec(ii)), 'Interpreter', 'none');

    drawnow limitrate nocallbacks;
    frame_rgb = print(fig, '-RGBImage', '-r110');
    imwrite(frame_rgb, fullfile(frame_tmpdir, sprintf('frame_%06d.png', ii)));
    if ii == 1 || ii == numel(t_rel) || mod(ii, 10) == 0
      fprintf('  rendering frame %d / %d (t=%+.1f s)\n', ii, numel(t_rel), cur_rel);
    end
  end

  fprintf('  encoding %d rendered frames with ffmpeg\n', numel(t_rel));
  encode_cmd = sprintf('%s -y -framerate %g -i %s -vf %s -c:v libx264 -pix_fmt yuv420p -movflags +faststart %s', ...
    shell_quote_local(ffmpeg_path), fps_out, shell_quote_local(fullfile(frame_tmpdir, 'frame_%06d.png')), ...
    shell_quote_local('pad=ceil(iw/2)*2:ceil(ih/2)*2'), shell_quote_local(video_path));
  [status, outtxt] = system(encode_cmd);
  assert(status == 0, 'ffmpeg encode failed:\n%s', outtxt);

  delete(frame_cleanup);
  delete(tmp_cleanup);
  delete(cleanup);
  safe_close_local(fig);

  outputs = struct();
  outputs.video_path = string(video_path);
  outputs.peak_time_sec = peak_sec;
  outputs.clip_range_sec = clip_range;
end


function out = build_spectrogram_panel_local(raw_clip, raw_fs, clip_range, channel_labels)
  raw_clip = single(raw_clip);
  decim = max(1, floor(raw_fs / 256));
  raw_small = raw_clip(:, 1:decim:end);
  fs_small = raw_fs / decim;
  if fs_small < 160
    raw_small = raw_clip;
    fs_small = raw_fs;
  end
  n_chan = size(raw_small, 1);
  out = struct();
  out.n_chan = n_chan;
  out.f_hz = [];
  out.t_rel_sec = [];
  out.spec_mag = cell(n_chan, 1);
  f_grid = linspace(1, 80, 120);
  nwin = max(64, round(1.0 * fs_small));
  nover = round(0.9 * nwin);
  for cc = 1:n_chan
    x = double(raw_small(cc, :));
    [S, F, T] = spectrogram(x, nwin, nover, f_grid, fs_small, 'yaxis');
    mag = abs(S);
    if isempty(out.f_hz)
      out.f_hz = F(:);
      out.t_rel_sec = T(:) + clip_range(1) - mean(clip_range);
    end
    out.spec_mag{cc} = mag;
  end
end


function map = map_camera_frames_local(onset_sec, avi_frame_idx, frame_counter, t_abs)
  onset_sec = onset_sec(:);
  avi_frame_idx = avi_frame_idx(:);
  frame_counter = frame_counter(:);
  n = numel(t_abs);
  sel_frame = nan(n,1);
  sel_time = nan(n,1);
  sel_counter = nan(n,1);
  sel_row = nan(n,1);
  for ii = 1:n
    [~, jj] = min(abs(onset_sec - t_abs(ii)));
    sel_frame(ii) = avi_frame_idx(jj);
    sel_time(ii) = onset_sec(jj);
    sel_counter(ii) = frame_counter(jj);
    sel_row(ii) = jj;
  end
  [uniq_frame, ~, local_idx] = unique(sel_frame, 'stable');
  map = struct();
  map.frame_idx = uniq_frame;
  map.local_idx = local_idx;
  map.frame_time_sec = sel_time;
  map.frame_counter = sel_counter;
  map.row_idx = sel_row;
  map.target_time_sec = t_abs(:);
  map.delta_sec = sel_time - t_abs(:);
end


function [frames, tmpdir_out] = read_needed_frames_local(video_path, frame_idx, tag)
  frame_idx = round(frame_idx(:));
  min_idx = min(frame_idx);
  max_idx = max(frame_idx);
  ffmpeg_path = strtrim(system_capture_local('which ffmpeg'));
  tmpdir_out = fullfile(tempdir, ['codex_sync_' tag '_' char(java.util.UUID.randomUUID)]);
  mkdir(tmpdir_out);
  outpat = fullfile(tmpdir_out, 'frame_%06d.png');
  select_expr = sprintf('select=between(n\\,%d\\,%d)', min_idx - 1, max_idx - 1);
  cmd = sprintf('%s -y -i %s -vf %s -vsync 0 %s', ...
    shell_quote_local(ffmpeg_path), shell_quote_local(video_path), shell_quote_local(select_expr), shell_quote_local(outpat));
  [status, outtxt] = system(cmd);
  assert(status == 0, 'ffmpeg frame extract failed:\n%s', outtxt);

  frames = cell(numel(unique(frame_idx, 'stable')), 1);
  uniq_frame = unique(frame_idx, 'stable');
  for ii = 1:numel(uniq_frame)
    rel = uniq_frame(ii) - min_idx + 1;
    frames{ii} = imread(fullfile(tmpdir_out, sprintf('frame_%06d.png', rel)));
  end
end


function cleanup_temp_dirs_local(dir_list)
  for ii = 1:numel(dir_list)
    d = dir_list{ii};
    if ~isempty(d) && exist(d, 'dir') == 7
      files = dir(fullfile(d, '*'));
      for jj = 1:numel(files)
        if ~files(jj).isdir
          delete(fullfile(d, files(jj).name));
        end
      end
      rmdir(d);
    end
  end
end


function [trace_x, trace_y, offsets, ylims] = build_trace_display_local(raw_clip, raw_fs, clip_range, channel_labels)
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


function txt = format_wallclock_local(epoch_sec)
  dt = datetime(epoch_sec, 'ConvertFrom', 'posixtime', 'TimeZone', 'America/New_York');
  txt = char(string(dt, 'yyyy-MM-dd HH:mm:ss.SSS'));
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


function [peak_locs_tt, peak_vals] = detect_threshold_segment_peaks_local(envelope_y, accel_y, tt)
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


function safe_close_local(fig)
  if ~isempty(fig) && isgraphics(fig)
    close(fig);
  end
end


function txt = system_capture_local(cmd)
  [status, txt] = system(cmd);
  assert(status == 0, 'Command failed: %s', cmd);
end


function out = shell_quote_local(str_in)
  str_in = char(string(str_in));
  out = ['''' strrep(str_in, '''', '''"''"''') ''''];
end
