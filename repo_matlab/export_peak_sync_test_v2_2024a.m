function outputs = export_peak_sync_test_v2_2024a(block_name, pair_name, channel_index, peak_index, half_window_sec, blkdir_override)
% Faster sync-test exporter:
% - MATLAB computes timing and renders one static bottom panel.
% - MATLAB writes subtitle text for each output frame.
% - ffmpeg trims/aligns camera clips, composites frames, and draws moving bars.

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

  peak_times_sec = detect_30s_peak_times_local_v2(fig4.raw_rms_tt_sec, fig4.raw_rms);
  assert(~isempty(peak_times_sec), 'No 30 s peaks found.');
  assert(peak_index >= 1 && peak_index <= numel(peak_times_sec), 'peak_index out of range.');
  peak_sec = peak_times_sec(peak_index);

  thead = sunlab.tdt.tdtsplit(blkdir, Inf);
  duration_sec = double(thead.stopTime - thead.startTime);
  clip_range = [max(0, peak_sec - half_window_sec), min(duration_sec, peak_sec + half_window_sec)];

  camera_info = load_camera_info_local_v2(blkdir, thead);

  t_stage = tic;
  [raw_clip, raw_fs] = load_store_window_all_channels_local_v2(blkdir, thead, char(raw_store), clip_range);
  raw_load_sec = toc(t_stage);

  t_stage = tic;
  outputs = render_sync_test_video_local_v2(block_name, raw_store, eeg_store, chan_label, organized_dir, raw_clip, raw_fs, ...
    clip_range, peak_sec, camera_info, channel_labels, peak_index, half_window_sec, thead.startTime, fig4, blkdir, thead, channel_index);
  outputs.raw_load_sec = raw_load_sec;
  outputs.render_sec = toc(t_stage);

  fprintf('Rendered sync test clip v2:\n- %s\n', outputs.video_path);
  fprintf('timing: raw load %.3f s | render %.3f s\n', outputs.raw_load_sec, outputs.render_sec);
end


function peak_times_sec = detect_30s_peak_times_local_v2(tt, raw_rms)
  tt = tt(:);
  raw_rms = raw_rms(:);
  rms_fast = gaussian_smooth_timecourse_local_v2(raw_rms, tt, 30);
  rms_med = gaussian_smooth_timecourse_local_v2(raw_rms, tt, 300);
  rms_fast_minus_base = rms_fast - rms_med;
  rms_accel_fast = compute_time_acceleration_local_v2(rms_fast_minus_base, tt);
  env = moving_rms_timecourse_local_v2(rms_accel_fast, tt, 300);
  [peak_times_sec, ~] = detect_threshold_segment_peaks_local_v2(env, rms_accel_fast, tt);
end


function info = load_camera_info_local_v2(blkdir, thead)
  [~, cam_dat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {'Cam1','Cam2'});
  info = struct();
  info.cam1_path = resolve_camera_path_local_v2(blkdir, 'Cam1');
  info.cam2_path = resolve_camera_path_local_v2(blkdir, 'Cam2');
  info.cam1_onset_sec = cam_dat.epocs.Cam1.onset(:);
  info.cam2_onset_sec = cam_dat.epocs.Cam2.onset(:);
  info.cam1_frame_counter = cam_dat.epocs.Cam1.data(:);
  info.cam2_frame_counter = cam_dat.epocs.Cam2.data(:);
  info.cam1_frame_idx = cam_dat.epocs.Cam1.data(:);
  info.cam2_frame_idx = cam_dat.epocs.Cam2.data(:);
  info.cam1_avi_frame_idx = (1:numel(info.cam1_onset_sec)).';
  info.cam2_avi_frame_idx = (1:numel(info.cam2_onset_sec)).';
end


function path_out = resolve_camera_path_local_v2(blkdir, cam_name)
  listing = dir(fullfile(blkdir, ['*_' cam_name '.avi']));
  assert(~isempty(listing), 'Camera AVI not found for %s', cam_name);
  path_out = fullfile(blkdir, listing(1).name);
end


function [sig, fs] = load_store_window_all_channels_local_v2(blkdir, thead, store_name, clip_range)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(clip_range(:));
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  sig = single(tdat.streams.(store_name).data);
  fs = double(tdat.streams.(store_name).fs);
end


function [sig, fs] = load_store_window_channel_local_v2(blkdir, thead, store_name, clip_range, channel_index)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(clip_range(:));
  tdat.streams.(store_name).getstreamdata = sprintf('Deferred load for %s', store_name);
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  sig = single(tdat.streams.(store_name).data(channel_index, :));
  fs = double(tdat.streams.(store_name).fs);
end


function outputs = render_sync_test_video_local_v2(block_name, raw_store, eeg_store, chan_label, organized_dir, raw_clip, raw_fs, clip_range, peak_sec, camera_info, channel_labels, peak_index, half_window_sec, block_start_epoch, fig4, blkdir, thead, channel_index)
  fps_out = 10;
  clip_dur = clip_range(2) - clip_range(1);
  t_rel = (0:(1 / fps_out):clip_dur).';
  if isempty(t_rel) || t_rel(end) < clip_dur
    t_rel(end + 1, 1) = clip_dur;
  end
  t_abs = clip_range(1) + t_rel;

  ffmpeg_path = strtrim(system_capture_local_v2('which ffmpeg'));
  outdir = fullfile(organized_dir, sprintf('figure_4_peak_sync_test_v2_%s', lower(regexprep(char(chan_label), '[^A-Za-z0-9]+', ''))));
  if ~isfolder(outdir)
    mkdir(outdir);
  end
  video_path = fullfile(outdir, sprintf('peak_%02d_%0.4gh_pm%0.0fs_sync_test_v2.mp4', peak_index, peak_sec/3600, half_window_sec));
  video_path = strrep(video_path, '.', 'p');
  video_path = regexprep(video_path, 'mp4$', '.mp4');

  workdir = fullfile(tempdir, ['codex_sync_v2_' char(java.util.UUID.randomUUID)]);
  mkdir(workdir);
  cleanup_work = onCleanup(@() cleanup_temp_dirs_local_v2({workdir}));
  cam1_sub = fullfile(workdir, 'cam1_sub.srt');
  cam2_sub = fullfile(workdir, 'cam2_sub.srt');
  bottom_png = fullfile(workdir, 'bottom_panel.png');

  cam1_sel = map_camera_frames_local_v2(camera_info.cam1_onset_sec, camera_info.cam1_avi_frame_idx, camera_info.cam1_frame_counter, t_abs);
  cam2_sel = map_camera_frames_local_v2(camera_info.cam2_onset_sec, camera_info.cam2_avi_frame_idx, camera_info.cam2_frame_counter, t_abs);
  fprintf('  camera mapping prepared: %d output frames\n', numel(t_rel));

  write_subtitle_file_local_v2(cam1_sub, 'Cam1', block_start_epoch, cam1_sel, fps_out);
  write_subtitle_file_local_v2(cam2_sub, 'Cam2', block_start_epoch, cam2_sel, fps_out);

  t_stage = tic;
  long_half_window_sec = 30 * 60;
  long_clip_range = [max(0, peak_sec - long_half_window_sec), min(double(fig4.duration_sec), peak_sec + long_half_window_sec)];
  [raw_long, raw_long_fs] = load_store_window_channel_local_v2(blkdir, thead, char(raw_store), long_clip_range, channel_index);
  bottom_layout = render_static_bottom_panel_local_v2(bottom_png, raw_clip, raw_fs, clip_range, peak_sec, channel_labels, raw_store, half_window_sec, fig4, chan_label, ...
    raw_long, raw_long_fs, long_clip_range, long_half_window_sec);
  fprintf('  rendered static bottom panel in %.3f s\n', toc(t_stage));

  t_stage = tic;
  cam1_clip = build_camera_clip_spec_local_v2(camera_info.cam1_path, camera_info.cam1_onset_sec, camera_info.cam1_frame_idx, clip_range);
  cam2_clip = build_camera_clip_spec_local_v2(camera_info.cam2_path, camera_info.cam2_onset_sec, camera_info.cam2_frame_idx, clip_range);
  compose_sync_test_video_ffmpeg_local_v2(ffmpeg_path, video_path, cam1_clip, cam2_clip, cam1_sub, cam2_sub, bottom_png, clip_dur, fps_out, bottom_layout);
  fprintf('  ffmpeg compose in %.3f s\n', toc(t_stage));

  delete(cleanup_work);

  outputs = struct();
  outputs.video_path = string(video_path);
  outputs.peak_time_sec = peak_sec;
  outputs.clip_range_sec = clip_range;
end


function txt = build_camera_audit_text_local_v2(cam_label, block_start_epoch, sel)
  n = numel(sel.target_time_sec);
  txt = strings(n, 1);
  for ii = 1:n
    txt(ii) = sprintf('%s | tgt %s EDT | sel %s EDT | d %+0.1f ms', ...
      cam_label, ...
      format_wallclock_local_v2(block_start_epoch + sel.target_time_sec(ii)), ...
      format_wallclock_local_v2(block_start_epoch + sel.frame_time_sec(ii)), ...
      1000 * sel.delta_sec(ii));
  end
end


function write_camera_sequence_local_v2(outdir, frame_cells, local_idx, overlay_text, tag)
  n = numel(local_idx);
  fig = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 700 392]);
  cleanup = onCleanup(@() safe_close_local_v2(fig));
  ax = axes(fig, 'Position', [0 0 1 1]);
  im = image(ax, frame_cells{local_idx(1)});
  axis(ax, 'image');
  axis(ax, 'off');
  t = title(ax, char(overlay_text(1)), 'Interpreter', 'none', 'FontSize', 12, 'FontWeight', 'bold', 'BackgroundColor', [1 1 1], 'Margin', 2);
  set(t, 'Units', 'normalized');
  set(t, 'Position', [0.5 1.01 0]);
  for ii = 1:n
    set(im, 'CData', frame_cells{local_idx(ii)});
    set(t, 'String', char(overlay_text(ii)));
    drawnow limitrate nocallbacks;
    frame_rgb = print(fig, '-RGBImage', '-r96');
    outpath = fullfile(outdir, sprintf('frame_%06d.jpg', ii));
    imwrite(frame_rgb, outpath, 'Quality', 90);
    if ii == 1 || ii == n || mod(ii, 10) == 0
      fprintf('  %s frame %d / %d\n', tag, ii, n);
    end
  end
  delete(cleanup);
  safe_close_local_v2(fig);
end


function layout = render_static_bottom_panel_local_v2(outpath, raw_clip, raw_fs, clip_range, peak_sec, channel_labels, raw_store, half_window_sec, fig4, chan_label, ...
  raw_long, raw_long_fs, long_clip_range, long_half_window_sec)
  [trace_x, trace_y, trace_offsets, trace_ylim] = build_trace_display_local_v2(raw_clip, raw_fs, clip_range, channel_labels);
  spec_short = build_clip_spectrogram_panel_local_v2(raw_clip, raw_fs, clip_range, channel_labels, chan_label);
  rms_short = build_clip_rms_minus_baseline_panel_local_v2(fig4, raw_store, clip_range);
  spec_long = build_signal_spectrogram_panel_local_v2(raw_long, raw_long_fs, long_clip_range);
  rms_long = build_clip_rms_minus_baseline_panel_local_v2(fig4, raw_store, long_clip_range);

  fig = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1400 610]);
  cleanup = onCleanup(@() safe_close_local_v2(fig));

  main_left = 0.055;
  main_width = 0.905;
  cb_gap = 0.008;
  cb_width = 0.014;
  rms_long_pos = [main_left 0.055 main_width 0.075];
  spec_long_pos = [main_left 0.155 main_width 0.075];
  rms_short_pos = [main_left 0.255 main_width 0.075];
  spec_short_pos = [main_left 0.355 main_width 0.075];
  trace_pos = [main_left 0.505 main_width 0.37];

  ax1 = axes(fig, 'Position', trace_pos);
  hold(ax1, 'on');
  plot(ax1, trace_x, trace_y, 'LineWidth', 0.8);
  xlim(ax1, [-half_window_sec, half_window_sec]);
  ylim(ax1, trace_ylim);
  [offsets_sorted, sort_idx] = sort(trace_offsets, 'ascend');
  yticks(ax1, offsets_sorted);
  yticklabels(ax1, channel_labels(sort_idx));
  set(ax1, 'XTickLabel', []);
  ylabel(ax1, 'Channel');
  title(ax1, sprintf('%s all-channel raw traces | peak %.4f h | clip [%0.1f, %0.1f] s', ...
    raw_store, peak_sec / 3600, clip_range(1), clip_range(2)), 'Interpreter', 'none');
  grid(ax1, 'on');

  ax_spec_short = axes(fig, 'Position', spec_short_pos);
  imagesc(ax_spec_short, spec_short.tt_rel_sec, spec_short.ff_hz, min(max(spec_short.spec_db, spec_short.clim(1)), spec_short.clim(2)));
  axis(ax_spec_short, 'xy');
  colormap(ax_spec_short, turbo);
  caxis(ax_spec_short, spec_short.clim);
  cb_short = colorbar(ax_spec_short);
  set(cb_short, 'Position', [main_left + main_width + cb_gap spec_short_pos(2) cb_width spec_short_pos(4)]);
  set(ax_spec_short, 'Position', spec_short_pos);
  ylabel(cb_short, 'dB');
  title(ax_spec_short, sprintf('%s %s spectrogram | local clip | +/- %.0f min', raw_store, chan_label, half_window_sec / 60), 'Interpreter', 'none');
  set(ax_spec_short, 'XTickLabel', []);
  ylabel(ax_spec_short, 'Hz');
  xlim(ax_spec_short, [-half_window_sec, half_window_sec]);
  ylim(ax_spec_short, [0, max(spec_short.ff_hz)]);

  ax_rms_short = axes(fig, 'Position', rms_short_pos);
  hold(ax_rms_short, 'on');
  plot(ax_rms_short, rms_short.tt_rel_sec, rms_short.y_raw, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 0.8);
  plot(ax_rms_short, rms_short.tt_rel_sec, rms_short.y_30, '-', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.5);
  plot(ax_rms_short, rms_short.tt_rel_sec, rms_short.y_60, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.5);
  yline(ax_rms_short, 0, ':', 'Color', [0.3 0.3 0.3], 'HandleVisibility', 'off');
  xline(ax_rms_short, 0, ':', 'Color', [0.7 0 0], 'LineWidth', 1.2, 'HandleVisibility', 'off');
  hold(ax_rms_short, 'off');
  title(ax_rms_short, sprintf('Raw RMS minus 5 min baseline | local clip | +/- %.0f min', half_window_sec / 60), 'Interpreter', 'none');
  set(ax_rms_short, 'XTickLabel', []);
  ylabel(ax_rms_short, 'RMS-5m');
  xlim(ax_rms_short, [-half_window_sec, half_window_sec]);
  apply_tight_rms_ylim_local_v2(ax_rms_short, rms_short.y_raw, rms_short.y_30, rms_short.y_60);
  grid(ax_rms_short, 'on');

  ax_spec_long = axes(fig, 'Position', spec_long_pos);
  imagesc(ax_spec_long, spec_long.tt_rel_sec, spec_long.ff_hz, min(max(spec_long.spec_db, spec_long.clim(1)), spec_long.clim(2)));
  axis(ax_spec_long, 'xy');
  colormap(ax_spec_long, turbo);
  caxis(ax_spec_long, spec_long.clim);
  cb_long = colorbar(ax_spec_long);
  set(cb_long, 'Position', [main_left + main_width + cb_gap spec_long_pos(2) cb_width spec_long_pos(4)]);
  set(ax_spec_long, 'Position', spec_long_pos);
  ylabel(cb_long, 'dB');
  title(ax_spec_long, sprintf('%s %s spectrogram | local context | +/- %.0f min', raw_store, chan_label, long_half_window_sec / 60), 'Interpreter', 'none');
  set(ax_spec_long, 'XTickLabel', []);
  ylabel(ax_spec_long, 'Hz');
  xlim(ax_spec_long, [-long_half_window_sec, long_half_window_sec]);
  ylim(ax_spec_long, [0, max(spec_long.ff_hz)]);

  ax_rms_long = axes(fig, 'Position', rms_long_pos);
  hold(ax_rms_long, 'on');
  plot(ax_rms_long, rms_long.tt_rel_sec, rms_long.y_raw, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 0.8, ...
    'DisplayName', raw_store + " raw - 5 min");
  plot(ax_rms_long, rms_long.tt_rel_sec, rms_long.y_30, '-', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.5, ...
    'DisplayName', raw_store + " 30 s - 5 min");
  plot(ax_rms_long, rms_long.tt_rel_sec, rms_long.y_60, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.5, ...
    'DisplayName', raw_store + " 60 s - 5 min");
  yline(ax_rms_long, 0, ':', 'Color', [0.3 0.3 0.3], 'HandleVisibility', 'off');
  xline(ax_rms_long, 0, ':', 'Color', [0.7 0 0], 'LineWidth', 1.2, 'HandleVisibility', 'off');
  hold(ax_rms_long, 'off');
  title(ax_rms_long, sprintf('Raw RMS minus 5 min baseline | local context | +/- %.0f min', long_half_window_sec / 60), 'Interpreter', 'none');
  xlabel(ax_rms_long, 'Time relative to peak (s)');
  ylabel(ax_rms_long, 'RMS-5m');
  xlim(ax_rms_long, [-long_half_window_sec, long_half_window_sec]);
  apply_tight_rms_ylim_local_v2(ax_rms_long, rms_long.y_raw, rms_long.y_30, rms_long.y_60);
  grid(ax_rms_long, 'on');
  legend(ax_rms_long, 'Location', 'best');

  exportgraphics(fig, outpath, 'Resolution', 96);
  png_info = imfinfo(outpath);
  layout = struct();
  layout.image_width = png_info.Width;
  layout.image_height = png_info.Height;
  layout.trace_pos = trace_pos;
  layout.short_t0 = -half_window_sec;
  layout.short_t1 = half_window_sec;
  layout.long_t0 = -long_half_window_sec;
  layout.long_t1 = long_half_window_sec;
  layout.short_pair_pos = [spec_short_pos(1), rms_short_pos(2), spec_short_pos(3), spec_short_pos(2) + spec_short_pos(4) - rms_short_pos(2)];
  layout.long_pair_pos = [spec_long_pos(1), rms_long_pos(2), spec_long_pos(3), spec_long_pos(2) + spec_long_pos(4) - rms_long_pos(2)];
  delete(cleanup);
  safe_close_local_v2(fig);
end


function compose_sync_test_video_ffmpeg_local_v2(ffmpeg_path, video_path, cam1_clip, cam2_clip, cam1_sub, cam2_sub, bottom_png, clip_dur, fps_out, bottom_layout)
  cam1_in = choose_existing_or_color_frame_input_local_v2(cam1_clip, clip_dur, 700, 392, 'cam1', fps_out);
  cam2_in = choose_existing_or_color_frame_input_local_v2(cam2_clip, clip_dur, 700, 392, 'cam2', fps_out);

  x_clip_left = axis_left_px_local_v2(bottom_layout.trace_pos, bottom_layout.image_width);
  x_clip_right = axis_right_px_local_v2(bottom_layout.trace_pos, bottom_layout.image_width);
  y_clip_top = axis_top_px_local_v2(bottom_layout.trace_pos, bottom_layout.image_height);
  y_clip_bottom = axis_bottom_px_local_v2(bottom_layout.trace_pos, bottom_layout.image_height);

  x_short_left = axis_left_px_local_v2(bottom_layout.short_pair_pos, bottom_layout.image_width);
  x_short_right = axis_right_px_local_v2(bottom_layout.short_pair_pos, bottom_layout.image_width);
  y_short_top = axis_top_px_local_v2(bottom_layout.short_pair_pos, bottom_layout.image_height);
  y_short_bottom = axis_bottom_px_local_v2(bottom_layout.short_pair_pos, bottom_layout.image_height);

  x_long_left = axis_left_px_local_v2(bottom_layout.long_pair_pos, bottom_layout.image_width);
  x_long_right = axis_right_px_local_v2(bottom_layout.long_pair_pos, bottom_layout.image_width);
  y_long_top = axis_top_px_local_v2(bottom_layout.long_pair_pos, bottom_layout.image_height);
  y_long_bottom = axis_bottom_px_local_v2(bottom_layout.long_pair_pos, bottom_layout.image_height);

  bar_w = 3;
  h_clip = max(1, y_clip_bottom - y_clip_top);
  h_short = max(1, y_short_bottom - y_short_top);
  h_long = max(1, y_long_bottom - y_long_top);

  clip_denom = max(bottom_layout.short_t1 - bottom_layout.short_t0, eps);
  long_denom = max(bottom_layout.long_t1 - bottom_layout.long_t0, eps);
  x_clip_expr = sprintf('%0.6f + (%0.6f - %0.6f) * (t / %0.6f)', x_clip_left, x_clip_right, x_clip_left, clip_dur);
  x_short_expr = sprintf('%0.6f + (%0.6f - %0.6f) * ((%0.6f + t - %0.6f) / %0.6f)', x_short_left, x_short_right, x_short_left, bottom_layout.short_t0, bottom_layout.short_t0, clip_denom);
  x_long_expr = sprintf('%0.6f + (%0.6f - %0.6f) * ((%0.6f + t - %0.6f) / %0.6f)', x_long_left, x_long_right, x_long_left, bottom_layout.short_t0, bottom_layout.long_t0, long_denom);

  cam_filter_1 = camera_filter_stage_local_v2(0, cam1_clip, 'cam1', fps_out, 700, 392);
  cam_filter_2 = camera_filter_stage_local_v2(1, cam2_clip, 'cam2', fps_out, 700, 392);

  filter_complex = sprintf(['%s%s' ...
    '[0:v]fps=%d,setsar=1,setspts=PTS-STARTPTS,subtitles=%s[cam1_s];' ...
    '[1:v]fps=%d,setsar=1,setspts=PTS-STARTPTS,subtitles=%s[cam2_s];' ...
    '[2:v]fps=%d,setsar=1[bottom0];' ...
    '%s' ...
    '%s' ...
    '[bottom0]drawbox=x=%s:y=%0.6f:w=%d:h=%d:color=red@1:t=fill[bottom1];' ...
    '[bottom1]drawbox=x=%s:y=%0.6f:w=%d:h=%d:color=red@1:t=fill[bottom2];' ...
    '[bottom2]drawbox=x=%s:y=%0.6f:w=%d:h=%d:color=red@1:t=fill[bottom3];' ...
    '[cam1_s][cam2_s]hstack=inputs=2[top];' ...
    '[top][bottom3]vstack=inputs=2[out]'], ...
    cam_filter_1, cam_filter_2, ...
    fps_out, shell_quote_local_v2(cam1_sub), fps_out, shell_quote_local_v2(cam2_sub), fps_out, ...
    x_clip_expr, y_clip_top, bar_w, h_clip, ...
    x_short_expr, y_short_top, bar_w, h_short, ...
    x_long_expr, y_long_top, bar_w, h_long);

  cmd = sprintf(['%s -y ' ...
    '%s ' ...
    '%s ' ...
    '-loop 1 -i %s ' ...
    '-filter_complex %s ' ...
    '-map "[out]" -r %d -t %.6f -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p -movflags +faststart -shortest %s'], ...
    shell_quote_local_v2(ffmpeg_path), cam1_in, cam2_in, ...
    shell_quote_local_v2(bottom_png), shell_quote_local_v2(filter_complex), fps_out, clip_dur, shell_quote_local_v2(video_path));

  [status, outtxt] = system(cmd);
  assert(status == 0, 'ffmpeg compose failed:\n%s', outtxt);
end


function out = build_camera_clip_spec_local_v2(path_in, onset_sec, frame_idx, clip_range)
  out = struct('path', string(path_in), 'has_frames', false, 'start_frame0', 0, 'end_frame0', 0, ...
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
  out.has_frames = true;
  out.start_frame0 = max(0, round(sel_frame(1) - 1));
  out.end_frame0 = max(out.start_frame0, round(sel_frame(end) - 1));
  out.start_pad_sec = max(0, sel_onset(1) - clip_range(1));
  out.stop_pad_sec = max(0, clip_range(2) - sel_onset(end));
end


function input_arg = choose_existing_or_color_frame_input_local_v2(clip_spec, clip_dur, width_px, height_px, tag, fps_out)
  if clip_spec.has_frames && clip_spec.path ~= "" && exist(clip_spec.path, 'file') == 2
    input_arg = sprintf('-i %s', shell_quote_local_v2(clip_spec.path));
  else
    input_arg = sprintf('-f lavfi -t %.6f -i color=c=black:s=%dx%d:r=%d', clip_dur, width_px, height_px, fps_out);
    fprintf('  %s missing; using black filler input\n', tag);
  end
end


function out = camera_filter_stage_local_v2(input_idx0, clip_spec, label, fps_out, w_px, h_px)
  if clip_spec.has_frames
    out = sprintf(['[%d:v]select=between(n\\,%d\\,%d),' ...
      'setpts=N/(%d*TB),' ...
      'tpad=start_duration=%0.6f:stop_duration=%0.6f,' ...
      'fps=%d,scale=%d:%d:force_original_aspect_ratio=decrease,' ...
      'pad=%d:%d:(ow-iw)/2:(oh-ih)/2,setsar=1[sub%s];'], ...
      input_idx0, clip_spec.start_frame0, clip_spec.end_frame0, ...
      fps_out, clip_spec.start_pad_sec, clip_spec.stop_pad_sec, fps_out, w_px, h_px, w_px, h_px, label);
  else
    out = sprintf('[%d:v]fps=%d,scale=%d:%d,setsar=1[sub%s];', input_idx0, fps_out, w_px, h_px, label);
  end
end


function write_bottom_sequence_local_v2(outdir, bottom_png, clip_dur, fps_out, layout)
  base = imread(bottom_png);
  [hh, ww, ~] = size(base);
  n = round(clip_dur * fps_out) + 1;
  bar_w = 3;
  x_clip_left = axis_left_px_local_v2(layout.trace_pos, ww);
  x_clip_right = axis_right_px_local_v2(layout.trace_pos, ww);
  y_clip_top = axis_top_px_local_v2(layout.trace_pos, hh);
  y_clip_bottom = axis_bottom_px_local_v2(layout.trace_pos, hh);
  x_short_left = axis_left_px_local_v2(layout.short_pair_pos, ww);
  x_short_right = axis_right_px_local_v2(layout.short_pair_pos, ww);
  y_short_top = axis_top_px_local_v2(layout.short_pair_pos, hh);
  y_short_bottom = axis_bottom_px_local_v2(layout.short_pair_pos, hh);
  x_long_left = axis_left_px_local_v2(layout.long_pair_pos, ww);
  x_long_right = axis_right_px_local_v2(layout.long_pair_pos, ww);
  y_long_top = axis_top_px_local_v2(layout.long_pair_pos, hh);
  y_long_bottom = axis_bottom_px_local_v2(layout.long_pair_pos, hh);
  for ii = 1:n
    frac = (ii - 1) / max(n - 1, 1);
    rgb = base;
    t_short = layout.short_t0 + frac * (layout.short_t1 - layout.short_t0);
    x_clip = round(x_clip_left + ((t_short - layout.short_t0) / max(layout.short_t1 - layout.short_t0, eps)) * (x_clip_right - x_clip_left));
    rgb = paint_vertical_bar_local_v2(rgb, x_clip, [y_clip_top y_clip_bottom], bar_w, [220 0 0]);
    x_short = round(x_short_left + ((t_short - layout.short_t0) / max(layout.short_t1 - layout.short_t0, eps)) * (x_short_right - x_short_left));
    rgb = paint_vertical_bar_local_v2(rgb, x_short, [y_short_top y_short_bottom], bar_w, [220 0 0]);
    x_long = round(x_long_left + ((t_short - layout.long_t0) / max(layout.long_t1 - layout.long_t0, eps)) * (x_long_right - x_long_left));
    rgb = paint_vertical_bar_local_v2(rgb, x_long, [y_long_top y_long_bottom], bar_w, [220 0 0]);
    imwrite(rgb, fullfile(outdir, sprintf('frame_%06d.png', ii)));
    if ii == 1 || ii == n || mod(ii, 10) == 0
      fprintf('  bottom frame %d / %d\n', ii, n);
    end
  end
end


function write_subtitle_file_local_v2(path_out, cam_label, block_start_epoch, sel, fps_out)
  fid = fopen(path_out, 'w');
  assert(fid >= 0, 'Could not open subtitle file for writing: %s', path_out);
  cleaner = onCleanup(@() fclose(fid));
  n = numel(sel.target_time_sec);
  for ii = 1:n
    t0 = (ii - 1) / fps_out;
    t1 = ii / fps_out;
    line_txt = sprintf('%s | tgt %s EDT | sel %s EDT | d %+0.1f ms', ...
      cam_label, ...
      format_wallclock_local_v2(block_start_epoch + sel.target_time_sec(ii)), ...
      format_wallclock_local_v2(block_start_epoch + sel.frame_time_sec(ii)), ...
      1000 * sel.delta_sec(ii));
    fprintf(fid, '%d\n%s --> %s\n%s\n\n', ii, format_srt_time_local_v2(t0), format_srt_time_local_v2(t1), line_txt);
  end
  delete(cleaner);
end


function map = map_camera_frames_local_v2(onset_sec, avi_frame_idx, frame_counter, t_abs)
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


function [frames, tmpdir_out] = read_needed_frames_local_v2(video_path, frame_idx, tag)
  frame_idx = round(frame_idx(:));
  min_idx = min(frame_idx);
  max_idx = max(frame_idx);
  ffmpeg_path = strtrim(system_capture_local_v2('which ffmpeg'));
  tmpdir_out = fullfile(tempdir, ['codex_sync_' tag '_' char(java.util.UUID.randomUUID)]);
  mkdir(tmpdir_out);
  outpat = fullfile(tmpdir_out, 'frame_%06d.png');
  select_expr = sprintf('select=between(n\\,%d\\,%d)', min_idx - 1, max_idx - 1);
  cmd = sprintf('%s -y -i %s -vf %s -vsync 0 %s', ...
    shell_quote_local_v2(ffmpeg_path), shell_quote_local_v2(video_path), shell_quote_local_v2(select_expr), shell_quote_local_v2(outpat));
  [status, outtxt] = system(cmd);
  assert(status == 0, 'ffmpeg frame extract failed:\n%s', outtxt);

  frames = cell(numel(unique(frame_idx, 'stable')), 1);
  uniq_frame = unique(frame_idx, 'stable');
  for ii = 1:numel(uniq_frame)
    rel = uniq_frame(ii) - min_idx + 1;
    frames{ii} = imread(fullfile(tmpdir_out, sprintf('frame_%06d.png', rel)));
  end
end


function [trace_x, trace_y, offsets, ylims] = build_trace_display_local_v2(raw_clip, raw_fs, clip_range, channel_labels)
  n_chan = size(raw_clip, 1);
  n_samp = size(raw_clip, 2);
  t_abs = clip_range(1) + (0:n_samp-1) ./ raw_fs;
  t_rel = t_abs - mean(clip_range);
  max_points = 5000;
  stride = max(1, ceil(numel(t_rel) / max_points));
  idx = 1:stride:numel(t_rel);
  trace_x = t_rel(idx);
  disp_sig = double(raw_clip(:, idx));
  clip_scale = prctile(abs(disp_sig(:)), 99);
  if ~isfinite(clip_scale) || clip_scale <= 0
    clip_scale = max(abs(disp_sig(:)));
  end
  if ~isfinite(clip_scale) || clip_scale <= 0
    clip_scale = 1;
  end
  disp_sig = max(min(disp_sig, clip_scale), -clip_scale);
  spacing = 2.4 * clip_scale;
  offsets = ((n_chan:-1:1) - mean(1:n_chan)) * spacing;
  trace_y = zeros(numel(idx), n_chan);
  for cc = 1:n_chan
    trace_y(:, cc) = disp_sig(cc, :).'+ offsets(cc);
  end
  ylims = [min(trace_y(:)) - 0.6 * spacing, max(trace_y(:)) + 0.6 * spacing];
end


function out = build_clip_spectrogram_panel_local_v2(raw_clip, raw_fs, clip_range, channel_labels, chan_label)
  cc = find(channel_labels == chan_label, 1, 'first');
  if isempty(cc)
    cc = 1;
  end
  sig = raw_clip(cc, :);
  out = build_signal_spectrogram_panel_local_v2(sig, raw_fs, clip_range);
end


function out = build_signal_spectrogram_panel_local_v2(sig, fs, clip_range)
  [sig_small, fs_small] = reduce_for_fullrecord_spectrogram_local_v2(sig, fs, 128);
  sig_small = double(sig_small(:));
  sig_small = sig_small - median(sig_small, 'omitnan');
  nwin = max(256, round(8 * fs_small));
  nover = round(0.875 * nwin);
  nfft = max(512, 2^nextpow2(nwin));
  pad_n = ceil(nwin / 2);
  if numel(sig_small) >= 2
    left_pad = flipud(sig_small(1:min(end, pad_n)));
    right_pad = flipud(sig_small(max(1, end - pad_n + 1):end));
  else
    left_pad = repmat(sig_small(1), pad_n, 1);
    right_pad = repmat(sig_small(end), pad_n, 1);
  end
  if numel(left_pad) < pad_n
    left_pad(end + 1:pad_n, 1) = left_pad(end);
  end
  if numel(right_pad) < pad_n
    right_pad(end + 1:pad_n, 1) = right_pad(end);
  end
  sig_pad = [left_pad; sig_small; right_pad];
  [S, F, T] = spectrogram(sig_pad, nwin, nover, nfft, fs_small, 'yaxis');
  keep = F > 0 & F <= 80;
  t_abs = T(:) - pad_n / fs_small + clip_range(1);
  t_keep = t_abs >= clip_range(1) & t_abs <= clip_range(2);
  spec_db = 10 * log10(abs(S(keep, t_keep)) .^ 2 + eps);
  vv = spec_db(isfinite(spec_db));
  out = struct();
  out.ff_hz = F(keep);
  out.tt_rel_sec = t_abs(t_keep) - mean(clip_range);
  out.spec_db = spec_db;
  if isempty(vv)
    out.clim = [-80 -20];
  else
    out.clim = [prctile(vv, 10), prctile(vv, 98)];
    if ~all(isfinite(out.clim)) || out.clim(1) == out.clim(2)
      out.clim = [-80 -20];
    end
  end
end


function out = build_rms_minus_baseline_panel_local_v2(fig4, raw_store)
  tt = double(fig4.raw_rms_tt_sec(:));
  y = double(fig4.raw_rms(:));
  y_30 = gaussian_smooth_timecourse_local_v2(y, tt, 30);
  y_60 = gaussian_smooth_timecourse_local_v2(y, tt, 60);
  y_5m = gaussian_smooth_timecourse_local_v2(y, tt, 300);
  out = struct();
  out.tt_hours = tt / 3600;
  out.y_raw = y - y_5m;
  out.y_30 = y_30 - y_5m;
  out.y_60 = y_60 - y_5m;
  out.duration_hours = double(fig4.duration_sec) / 3600;
  out.raw_store = raw_store;
end


function out = build_clip_rms_minus_baseline_panel_local_v2(fig4, raw_store, clip_range)
  tt = double(fig4.raw_rms_tt_sec(:));
  y = double(fig4.raw_rms(:));
  y_30 = gaussian_smooth_timecourse_local_v2(y, tt, 30);
  y_60 = gaussian_smooth_timecourse_local_v2(y, tt, 60);
  y_5m = gaussian_smooth_timecourse_local_v2(y, tt, 300);
  y_raw = y - y_5m;
  y_30 = y_30 - y_5m;
  y_60 = y_60 - y_5m;
  keep = tt >= clip_range(1) & tt <= clip_range(2);
  if ~any(keep)
    [~, mid_idx] = min(abs(tt - mean(clip_range)));
    keep(mid_idx) = true;
  end
  out = struct();
  out.tt_rel_sec = tt(keep) - mean(clip_range);
  out.y_raw = y_raw(keep);
  out.y_30 = y_30(keep);
  out.y_60 = y_60(keep);
  out.raw_store = raw_store;
end


function apply_tight_rms_ylim_local_v2(ax, y_raw, y_30, y_60)
  yy = [y_raw(:); y_30(:); y_60(:)];
  yy = yy(isfinite(yy));
  if isempty(yy)
    return
  end
  y_lo = min(prctile(yy, 0.5), 0);
  y_hi = max(prctile(yy, 99.6), 0);
  if ~isfinite(y_lo) || ~isfinite(y_hi) || y_hi <= y_lo
    return
  end
  pad = 0.05 * (y_hi - y_lo);
  ylim(ax, [y_lo - pad, y_hi + pad]);
end


function [sig_small, fs_small] = reduce_for_fullrecord_spectrogram_local_v2(sig, fs, target_fs)
  stride = max(1, round(fs / target_fs));
  sig_small = sig(:, 1:stride:end);
  fs_small = fs / stride;
end


function px = axis_left_px_local_v2(pos, image_width)
  px = round(pos(1) * image_width);
end


function px = axis_right_px_local_v2(pos, image_width)
  px = round((pos(1) + pos(3)) * image_width);
end


function px = axis_top_px_local_v2(pos, image_height)
  px = round((1 - (pos(2) + pos(4))) * image_height);
end


function px = axis_bottom_px_local_v2(pos, image_height)
  px = round((1 - pos(2)) * image_height);
end


function rgb = paint_vertical_bar_local_v2(rgb, x, y_range, bar_w, color_rgb)
  [hh, ww, ~] = size(rgb);
  x0 = max(1, min(ww, x - floor(bar_w / 2)));
  x1 = max(1, min(ww, x0 + bar_w - 1));
  y0 = max(1, min(hh, y_range(1)));
  y1 = max(1, min(hh, y_range(2)));
  if y1 < y0
    tmp = y0;
    y0 = y1;
    y1 = tmp;
  end
  rgb(y0:y1, x0:x1, 1) = color_rgb(1);
  rgb(y0:y1, x0:x1, 2) = color_rgb(2);
  rgb(y0:y1, x0:x1, 3) = color_rgb(3);
end


function y_sm = gaussian_smooth_timecourse_local_v2(y, tt, sigma_sec)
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


function accel = compute_time_acceleration_local_v2(y, tt)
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


function y_rms = moving_rms_timecourse_local_v2(y, tt, window_sec)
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


function [peak_locs_tt, peak_vals] = detect_threshold_segment_peaks_local_v2(envelope_y, accel_y, tt)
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


function out = format_wallclock_local_v2(epoch_sec)
  dt = datetime(epoch_sec, 'ConvertFrom', 'posixtime', 'TimeZone', 'America/New_York');
  out = char(string(dt, 'yyyy-MM-dd HH:mm:ss.SSS'));
end


function out = format_srt_time_local_v2(sec_in)
  sec_in = max(0, double(sec_in));
  hh = floor(sec_in / 3600);
  mm = floor((sec_in - 3600 * hh) / 60);
  ss = floor(sec_in - 3600 * hh - 60 * mm);
  msec = round(1000 * (sec_in - floor(sec_in)));
  if msec >= 1000
    msec = msec - 1000;
    ss = ss + 1;
  end
  if ss >= 60
    ss = ss - 60;
    mm = mm + 1;
  end
  if mm >= 60
    mm = mm - 60;
    hh = hh + 1;
  end
  out = sprintf('%02d:%02d:%02d,%03d', hh, mm, ss, msec);
end


function cleanup_temp_dirs_local_v2(dir_list)
  for ii = 1:numel(dir_list)
    d = dir_list{ii};
    if ~isempty(d) && exist(d, 'dir') == 7
      files = dir(fullfile(d, '*'));
      for jj = 1:numel(files)
        if ~files(jj).isdir
          delete(fullfile(d, files(jj).name));
        end
      end
      subdirs = dir(d);
      for jj = 1:numel(subdirs)
        if subdirs(jj).isdir && ~ismember(subdirs(jj).name, {'.','..'})
          cleanup_temp_dirs_local_v2({fullfile(d, subdirs(jj).name)});
        end
      end
      rmdir(d);
    end
  end
end


function safe_close_local_v2(fig)
  if ~isempty(fig) && isvalid(fig)
    close(fig);
  end
end


function out = shell_quote_local_v2(txt)
  txt = char(string(txt));
  out = ['''' strrep(txt, '''', '''"''"''') ''''];
end


function out = ffmpeg_filter_quote_local_v2(txt)
  txt = char(string(txt));
  txt = strrep(txt, '\', '\\');
  txt = strrep(txt, ':', '\:');
  txt = strrep(txt, '''', '\\''');
  out = ['''' txt ''''];
end


function out = ffmpeg_filter_path_local_v2(txt)
  txt = char(string(txt));
  txt = strrep(txt, '\', '\\');
  txt = strrep(txt, ':', '\:');
  txt = strrep(txt, ',', '\,');
  txt = strrep(txt, ';', '\;');
  out = txt;
end


function out = system_capture_local_v2(cmd)
  [status, out] = system(cmd);
  assert(status == 0, 'Command failed: %s', cmd);
  out = strtrim(out);
end
