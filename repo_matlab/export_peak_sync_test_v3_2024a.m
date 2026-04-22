function outputs = export_peak_sync_test_v3_2024a(block_name, pair_name, channel_index, peak_index, short_window_sec, long_window_sec, blkdir_override, max_output_frames)
% Faster sync-test exporter (v3):
% - MATLAB computes timing and renders one static bottom panel.
% - MATLAB writes subtitle text for each output frame.
% - ffmpeg trims/aligns camera clips, composites frames, and draws moving bars.
% Inputs:
% - short_window_sec: scalar seconds (symmetric), or "+post/-pre" string (e.g. "+4/-1"), or numeric [post, pre].
% - long_window_sec: same format as short_window_sec.
%   If omitted, long window defaults to +30/-30 minutes as in previous v3 behavior.
% - max_output_frames: optional positive integer output frame count for preview rendering.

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
  if nargin < 5 || isempty(short_window_sec)
    short_window_sec = 10;
  end
  if nargin < 6
    long_window_sec = [];
  end
  if nargin < 7
    blkdir_override = [];
  end
  if nargin < 8
    max_output_frames = [];
  end

  if nargin >= 6
    if ~isempty(long_window_sec) && (ischar(long_window_sec) || isstring(long_window_sec))
      candidate = char(long_window_sec);
      if isfolder(candidate)
        blkdir_override = candidate;
        long_window_sec = [];
      end
    end
  end
  if nargin >= 8 && ~isempty(max_output_frames)
    if ischar(max_output_frames) || isstring(max_output_frames)
      max_output_frames = str2double(char(max_output_frames));
    end
    if isfinite(max_output_frames)
      max_output_frames = max(1, floor(double(max_output_frames)));
    else
      max_output_frames = [];
    end
  end

  block_name = string(block_name);
  pair_name = string(pair_name);
  channel_index = double(channel_index);
  peak_index = double(peak_index);

  [short_pre_sec, short_post_sec] = parse_time_window_local_v2(short_window_sec, 10);
  [long_pre_sec, long_post_sec] = parse_time_window_local_v2(long_window_sec, 30 * 60);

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
  fig4 = load(figure4_mat, 'raw_rms_tt_sec', 'raw_rms', 'duration_sec');

  peak_times_sec = detect_30s_peak_times_local_v2(fig4.raw_rms_tt_sec, fig4.raw_rms);
  assert(~isempty(peak_times_sec), 'No 30 s peaks found.');
  assert(peak_index >= 1 && peak_index <= numel(peak_times_sec), 'peak_index out of range.');
  peak_sec = peak_times_sec(peak_index);

  thead = sunlab.tdt.tdtsplit(blkdir, Inf);
  duration_sec = double(thead.stopTime - thead.startTime);
  clip_range = [max(0, peak_sec - short_pre_sec), min(duration_sec, peak_sec + short_post_sec)];

  camera_info = load_camera_info_local_v2(blkdir, thead);

  t_stage = tic;
  [raw_clip, raw_fs] = load_store_window_all_channels_local_v2(blkdir, thead, char(raw_store), clip_range);
  raw_load_sec = toc(t_stage);

  t_stage = tic;
  short_window = struct('pre_sec', short_pre_sec, 'post_sec', short_post_sec);
  long_window = struct('pre_sec', long_pre_sec, 'post_sec', long_post_sec);

  outputs = render_sync_test_video_local_v2(block_name, pair_name, raw_store, eeg_store, chan_label, organized_dir, raw_clip, raw_fs, ...
    clip_range, peak_sec, camera_info, channel_labels, peak_index, short_window, long_window, thead.startTime, fig4, blkdir, thead, channel_index, max_output_frames);
  outputs.raw_load_sec = raw_load_sec;
  outputs.render_sec = toc(t_stage);

  fprintf('Rendered sync test clip v3:\n- %s\n', outputs.video_path);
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


function [pre_sec, post_sec] = parse_time_window_local_v2(spec, default_sec)
  if nargin < 2 || isempty(default_sec)
    default_sec = 10;
  end
  if nargin < 1 || isempty(spec)
    pre_sec = max(0, double(default_sec));
    post_sec = pre_sec;
    return;
  end

  if ischar(spec) || isstring(spec)
    s = strtrim(char(spec));
    if isempty(s)
      pre_sec = max(0, double(default_sec));
      post_sec = pre_sec;
      return;
    end

    parts = {};
    if contains(s, '/')
      parts = strsplit(s, '/');
    elseif contains(s, ',')
      parts = strsplit(s, ',');
    end
    if numel(parts) >= 2
      vals = str2double(parts(1:2));
      if all(isfinite(vals))
        post_sec = abs(vals(1));
        pre_sec = abs(vals(2));
        return;
      end
      error('Invalid time window string: %s', s);
    end

    v = str2double(s);
    if isfinite(v)
      pre_sec = abs(v);
      post_sec = pre_sec;
      return;
    end

    error('Invalid time window spec: %s', s);
  end

  if isnumeric(spec)
    if isscalar(spec)
      v = abs(double(spec));
      pre_sec = v;
      post_sec = v;
      return;
    elseif numel(spec) >= 2
      v = abs(double(spec(:)));
      post_sec = v(1);
      pre_sec = v(2);
      return;
    end
  end

  if isstruct(spec) && isfield(spec, 'pre_sec') && isfield(spec, 'post_sec')
    pre_sec = abs(double(spec.pre_sec));
    post_sec = abs(double(spec.post_sec));
    return;
  end

  error('Unsupported time window spec type.');
end


function info = load_camera_info_local_v2(blkdir, thead)
  [~, cam_dat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {'Cam1','Cam2'});
  info = struct();
  info.camera_truth_source = 'frame_map_csv';
  info.cam1_path = resolve_camera_path_local_v2(blkdir, 'Cam1');
  info.cam2_path = resolve_camera_path_local_v2(blkdir, 'Cam2');
  [info.cam1_sub_path, info.cam1_frame_map_csv] = camera_artifact_paths_local_v2(info.cam1_path);
  [info.cam2_sub_path, info.cam2_frame_map_csv] = camera_artifact_paths_local_v2(info.cam2_path);
  info.cam1_map = ensure_camera_frame_map_local_v2('Cam1', info.cam1_path, info.cam1_sub_path, info.cam1_frame_map_csv, cam_dat.epocs.Cam1.onset(:), cam_dat.epocs.Cam1.data(:), thead.stores);
  info.cam2_map = ensure_camera_frame_map_local_v2('Cam2', info.cam2_path, info.cam2_sub_path, info.cam2_frame_map_csv, cam_dat.epocs.Cam2.onset(:), cam_dat.epocs.Cam2.data(:), thead.stores);
  info.cam1_onset_sec = info.cam1_map.tdt_time_sec;
  info.cam2_onset_sec = info.cam2_map.tdt_time_sec;
  info.cam1_frame_idx = info.cam1_map.avi_frame_idx;
  info.cam2_frame_idx = info.cam2_map.avi_frame_idx;
  info.cam1_frame_counter = info.cam1_map.avi_frame_idx;
  info.cam2_frame_counter = info.cam2_map.avi_frame_idx;
  info.cam1_avi_frame_idx = info.cam1_map.avi_frame_idx;
  info.cam2_avi_frame_idx = info.cam2_map.avi_frame_idx;
end


function path_out = resolve_camera_path_local_v2(blkdir, cam_name)
  listing = dir(fullfile(blkdir, ['*_' cam_name '.avi']));
  assert(~isempty(listing), 'Camera AVI not found for %s', cam_name);
  path_out = fullfile(blkdir, listing(1).name);
end


function [sub_path, frame_map_csv] = camera_artifact_paths_local_v2(avi_path)
  [avi_dir, avi_name] = fileparts(avi_path);
  sub_path = fullfile(avi_dir, [avi_name '.sub']);
  frame_map_csv = fullfile(avi_dir, [avi_name '_frame_map.csv']);
end


function map = ensure_camera_frame_map_local_v2(cam_name, avi_path, sub_path, frame_map_csv, onset_sec, avi_frame_idx, store_struct)
  onset_sec = double(onset_sec(:));
  avi_frame_idx = double(avi_frame_idx(:));
  diag_path = strrep(frame_map_csv, '.csv', '_diagnostic.txt');

  if exist(sub_path, 'file') ~= 2
    fprintf('  generating missing %s subtitle artifact: %s\n', cam_name, sub_path);
    sunlab.tdt.tdtmat2sub(store_struct, cam_name, sub_path);
  end

  sub_info = read_camera_subtitle_file_local_v2(sub_path);
  n_rows = numel(onset_sec);
  if numel(avi_frame_idx) ~= n_rows
    fail_camera_frame_map_local_v2(cam_name, diag_path, sprintf('%s count mismatch: Cam.data=%d, Cam.onset=%d. Cannot build frame map.', ...
      cam_name, numel(avi_frame_idx), n_rows));
  end
  if numel(sub_info.tdt_time_sec) ~= n_rows
    fail_camera_frame_map_local_v2(cam_name, diag_path, sprintf(['%s subtitle/frame-map row mismatch: .sub lines=%d, Cam.onset=%d, Cam.data=%d. ' ...
      'Regenerate the block-level camera artifacts before rendering.'], ...
      cam_name, numel(sub_info.tdt_time_sec), n_rows, numel(avi_frame_idx)));
  end
  if any(~isfinite(avi_frame_idx)) || any(avi_frame_idx < 1) || any(abs(avi_frame_idx - round(avi_frame_idx)) > 0)
    bad_idx = find(~isfinite(avi_frame_idx) | avi_frame_idx < 1 | abs(avi_frame_idx - round(avi_frame_idx)) > 0, 1, 'first');
    fail_camera_frame_map_local_v2(cam_name, diag_path, sprintf('%s contains invalid AVI frame index at row %d: %g', ...
      cam_name, bad_idx, avi_frame_idx(bad_idx)));
  end
  if any(diff(onset_sec) < 0)
    bad_idx = find(diff(onset_sec) < 0, 1, 'first');
    fail_camera_frame_map_local_v2(cam_name, diag_path, sprintf('%s TDT times are not nondecreasing at rows %d-%d.', ...
      cam_name, bad_idx, bad_idx + 1));
  end
  if any(sub_info.sub_frame_0based ~= (0:(n_rows - 1)).')
    bad_idx = find(sub_info.sub_frame_0based ~= (0:(n_rows - 1)).', 1, 'first');
    fail_camera_frame_map_local_v2(cam_name, diag_path, sprintf('%s subtitle ordinals are not sequential at row %d.', ...
      cam_name, bad_idx));
  end

  rounded_onset = round(onset_sec, 4);
  if any(abs(sub_info.tdt_time_sec - rounded_onset) > 5e-4)
    bad_idx = find(abs(sub_info.tdt_time_sec - rounded_onset) > 5e-4, 1, 'first');
    fail_camera_frame_map_local_v2(cam_name, diag_path, sprintf(['%s subtitle time mismatch at row %d: .sub=%0.4f, onset=%0.6f. ' ...
      'Regenerate the block-level camera artifacts before rendering.'], ...
      cam_name, bad_idx, sub_info.tdt_time_sec(bad_idx), onset_sec(bad_idx)));
  end

  map = struct();
  map.cam_name = char(cam_name);
  map.avi_path = char(avi_path);
  map.sub_path = char(sub_path);
  map.frame_map_csv = char(frame_map_csv);
  map.event_row_1based = (1:n_rows).';
  map.sub_frame_0based = sub_info.sub_frame_0based;
  map.avi_frame_idx = round(avi_frame_idx);
  map.tdt_time_sec = onset_sec;

  write_camera_frame_map_csv_local_v2(frame_map_csv, map);
  if exist(diag_path, 'file') == 2
    delete(diag_path);
  end
  fprintf('  %s frame map ready: %d rows\n', cam_name, n_rows);
end


function sub_info = read_camera_subtitle_file_local_v2(sub_path)
  lines = readlines(sub_path);
  lines = string(lines(:));
  lines = strtrim(lines);
  lines = lines(strlength(lines) > 0);
  n = numel(lines);
  sub_frame_0based = nan(n, 1);
  one_based = nan(n, 1);
  tdt_time_sec = nan(n, 1);
  for ii = 1:n
    tokens = regexp(char(lines(ii)), '^\{(\d+)\}\{(\d+)\}(?:\{[^}]*\})*([-+]?(?:\d*\.?\d+))$', 'tokens', 'once');
    if isempty(tokens)
      error('Could not parse subtitle line %d in %s: %s', ii, sub_path, char(lines(ii)));
    end
    sub_frame_0based(ii) = str2double(tokens{1});
    one_based(ii) = str2double(tokens{2});
    tdt_time_sec(ii) = str2double(tokens{3});
  end
  sub_info = struct();
  sub_info.sub_frame_0based = sub_frame_0based;
  sub_info.one_based = one_based;
  sub_info.tdt_time_sec = tdt_time_sec;
end


function write_camera_frame_map_csv_local_v2(path_out, map)
  fid = fopen(path_out, 'w');
  assert(fid >= 0, 'Could not open frame map CSV for writing: %s', path_out);
  cleaner = onCleanup(@() fclose(fid));
  fprintf(fid, 'event_row_1based,sub_frame_0based,avi_frame_idx,tdt_time_sec\n');
  for ii = 1:numel(map.event_row_1based)
    fprintf(fid, '%d,%d,%d,%.6f\n', ...
      map.event_row_1based(ii), ...
      map.sub_frame_0based(ii), ...
      map.avi_frame_idx(ii), ...
      map.tdt_time_sec(ii));
  end
  delete(cleaner);
end


function fail_camera_frame_map_local_v2(cam_name, diag_path, msg)
  fid = fopen(diag_path, 'w');
  if fid >= 0
    cleaner = onCleanup(@() fclose(fid));
    fprintf(fid, '%s\n', msg);
    delete(cleaner);
  end
  error('Camera frame-map validation failed for %s: %s', cam_name, msg);
end


function [sig, fs] = load_store_window_all_channels_local_v2(blkdir, thead, store_name, clip_range)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {store_name}, 'T1', double(clip_range(1)), 'T2', double(clip_range(2)));
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  sig = single(tdat.streams.(store_name).data);
  fs = double(tdat.streams.(store_name).fs);
end


function [sig, fs] = load_store_window_channel_local_v2(blkdir, thead, store_name, clip_range, channel_index)
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {store_name}, 'T1', double(clip_range(1)), 'T2', double(clip_range(2)));
  tdat = sunlab.tdt.getstreamdata(tdat, {store_name});
  sig = single(tdat.streams.(store_name).data(channel_index, :));
  fs = double(tdat.streams.(store_name).fs);
end


function outputs = render_sync_test_video_local_v2(block_name, pair_name, raw_store, eeg_store, chan_label, organized_dir, raw_clip, raw_fs, clip_range, peak_sec, camera_info, channel_labels, peak_index, short_window, long_window, block_start_epoch, fig4, blkdir, thead, channel_index, max_output_frames)
  fps_out = 10;
  clip_dur = clip_range(2) - clip_range(1);
  t_rel = (0:(1 / fps_out):clip_dur).';
  n_t_rel = numel(t_rel);
  is_preview = false;
  if isempty(t_rel) || t_rel(end) < clip_dur
    t_rel(end + 1, 1) = clip_dur;
  end
  if nargin < 19 || isempty(max_output_frames)
    max_output_frames = numel(t_rel);
  else
    max_output_frames = max(1, min(n_t_rel, floor(max_output_frames)));
    if max_output_frames < n_t_rel
      is_preview = true;
      sample_idx = round(linspace(1, n_t_rel, max_output_frames));
      sample_idx = unique(sample_idx);
      t_rel = t_rel(sample_idx);
    end
  end
  t_abs = clip_range(1) + t_rel;
  if ~isfinite(clip_dur) || clip_dur < 0
    clip_dur = 0;
  end

  ffmpeg_path = strtrim(system_capture_local_v2('which ffmpeg'));
  outdir = fullfile(organized_dir, sprintf('figure_4_peak_sync_test_v3_%s', lower(regexprep(char(chan_label), '[^A-Za-z0-9]+', ''))));
  if ~isfolder(outdir)
    mkdir(outdir);
  end
  short_window_label = sprintf('+%0.0fs-%0.0fs', short_window.post_sec, short_window.pre_sec);
  long_window_label = sprintf('+%0.0fs-%0.0fs', long_window.post_sec, long_window.pre_sec);
  preview_suffix = '';
  if is_preview
    preview_suffix = sprintf('_preview_%04dframes', numel(t_rel));
  end
  video_path = fullfile(outdir, sprintf('peak_%02d_%0.4gh_top_%s_bottom_%s_sync_test_v3%s.mp4', ...
    peak_index, peak_sec / 3600, short_window_label, long_window_label, preview_suffix));
  video_path = strrep(video_path, '.', 'p');
  video_path = regexprep(video_path, 'mp4$', '.mp4');

  workdir = fullfile(tempdir, ['codex_sync_v3_' char(java.util.UUID.randomUUID)]);
  mkdir(workdir);
  cleanup_work = onCleanup(@() cleanup_temp_dirs_local_v2({workdir}));
  cam1_sub = fullfile(workdir, 'cam1_sub.srt');
  cam2_sub = fullfile(workdir, 'cam2_sub.srt');
  bottom_png = fullfile(workdir, 'bottom_panel.png');

  cam1_sel = map_camera_frames_local_v2(camera_info.cam1_map, t_abs);
  cam2_sel = map_camera_frames_local_v2(camera_info.cam2_map, t_abs);
  fprintf('  camera mapping prepared: %d output frames\n', numel(t_rel));
  fprintf('    Cam1 frame map: %s\n', camera_info.cam1_frame_map_csv);
  fprintf('    Cam2 frame map: %s\n', camera_info.cam2_frame_map_csv);
  fprintf('    Cam1 delta sec (med/p95/max): %0.6f / %0.6f / %0.6f\n', ...
    median(abs(cam1_sel.delta_sec), 'omitnan'), prctile(abs(cam1_sel.delta_sec), 95), max(abs(cam1_sel.delta_sec), [], 'omitnan'));
  fprintf('    Cam2 delta sec (med/p95/max): %0.6f / %0.6f / %0.6f\n', ...
    median(abs(cam2_sel.delta_sec), 'omitnan'), prctile(abs(cam2_sel.delta_sec), 95), max(abs(cam2_sel.delta_sec), [], 'omitnan'));

  write_subtitle_file_local_v2(cam1_sub, 'Cam1', block_start_epoch, cam1_sel, fps_out);
  write_subtitle_file_local_v2(cam2_sub, 'Cam2', block_start_epoch, cam2_sel, fps_out);

  t_stage = tic;
  long_half_window_sec = long_window.pre_sec + long_window.post_sec;
  if long_half_window_sec <= 0
    long_half_window_sec = 1;
  end
  long_clip_range = [max(0, peak_sec - long_window.pre_sec), min(double(fig4.duration_sec), peak_sec + long_window.post_sec)];
  raw_load_stage = tic;
  [raw_long, raw_long_fs] = load_store_window_channel_local_v2(blkdir, thead, char(raw_store), long_clip_range, channel_index);
  raw_load_sec = toc(raw_load_stage);
  short_window.total_sec = short_window.pre_sec + short_window.post_sec;
  long_window.total_sec = long_half_window_sec;
  bottom_layout = render_static_bottom_panel_local_v2(bottom_png, raw_clip, raw_fs, clip_range, peak_sec, channel_labels, raw_store, short_window, fig4, chan_label, ...
    raw_long, raw_long_fs, long_clip_range, long_window);
  fprintf('  rendered static bottom panel in %.3f s\n', toc(t_stage));

  t_stage = tic;
  cam1_input = build_exact_camera_input_local_v2(ffmpeg_path, camera_info.cam1_path, cam1_sel, workdir, 'cam1', fps_out, clip_dur);
  cam2_input = build_exact_camera_input_local_v2(ffmpeg_path, camera_info.cam2_path, cam2_sel, workdir, 'cam2', fps_out, clip_dur);
  compose_sync_test_video_ffmpeg_local_v2(ffmpeg_path, video_path, cam1_input, cam2_input, cam1_sub, cam2_sub, bottom_png, clip_dur, fps_out, numel(t_rel), bottom_layout);
  render_sec = toc(t_stage);
  fprintf('  ffmpeg compose in %.3f s\n', render_sec);

  [video_dir, video_name, video_ext] = fileparts(video_path);
  meta_out = fullfile(video_dir, [video_name video_ext '_sync_meta.json']);
  t_rel_local = t_rel;
  sync_meta = build_sync_meta_local_v2(video_path, block_name, raw_store, eeg_store, chan_label, ...
    short_window, long_window, peak_index, peak_sec, clip_range, t_rel_local, clip_dur, ...
    fps_out, numel(t_rel), bottom_layout, camera_info, cam1_sel, cam2_sel);
  write_sync_meta_local_v2(meta_out, sync_meta);

  delete(cleanup_work);

  outputs = struct();
  outputs.video_path = string(video_path);
  outputs.peak_time_sec = peak_sec;
  outputs.clip_range_sec = clip_range;
  outputs.meta_json_path = string(meta_out);
  outputs.raw_load_sec = raw_load_sec;
  outputs.render_sec = render_sec;

  troubleshoot_meta = getenv('V3_SYNC_TROUBLESHOOT_JSON');
  if ~isempty(troubleshoot_meta)
    trouble_payload = struct();
    trouble_payload.video_path = char(outputs.video_path);
    trouble_payload.meta_json_path = char(outputs.meta_json_path);
    trouble_payload.block_name = char(block_name);
    trouble_payload.pair_name = char(pair_name);
    trouble_payload.channel_index = channel_index;
    trouble_payload.peak_index = peak_index;
    trouble_payload.short_window_sec = double([short_window.pre_sec, short_window.post_sec]);
    trouble_payload.long_window_sec = double([long_window.pre_sec, long_window.post_sec]);
    trouble_payload.raw_load_sec = outputs.raw_load_sec;
    trouble_payload.render_sec = outputs.render_sec;
    write_json_file_local_v2(troubleshoot_meta, trouble_payload);
  end
end


function meta = build_sync_meta_local_v2(video_path, block_name, raw_store, eeg_store, chan_label, ...
  short_window, long_window, peak_index, peak_sec, clip_range, t_rel, clip_dur, fps_out, n_frames, bottom_layout, camera_info, cam1_sel, cam2_sel)
  top_width = 1400;
  scale_x = top_width / double(bottom_layout.image_width);
  bottom_scaled_width = top_width;
  bottom_scaled_height = 2 * floor((double(bottom_layout.image_height) * scale_x) / 2);
  scale_y = bottom_scaled_height / double(bottom_layout.image_height);

  if isfield(bottom_layout, 'trace_plot_pos') && numel(bottom_layout.trace_plot_pos) >= 4
    trace_plot_pos = bottom_layout.trace_plot_pos;
    trace_pos = bottom_layout.trace_pos;
    trace_region_used = "plot_region";
  elseif isfield(bottom_layout, 'trace_pos') && numel(bottom_layout.trace_pos) >= 4
    trace_plot_pos = bottom_layout.trace_pos;
    trace_pos = bottom_layout.trace_pos;
    trace_region_used = "axis_position";
  else
    trace_plot_pos = bottom_layout.trace_pos;
    trace_pos = bottom_layout.trace_pos;
    trace_region_used = "axis_position";
  end
  if isfield(bottom_layout, 'short_pair_plot_pos') && numel(bottom_layout.short_pair_plot_pos) >= 4
    short_pair_plot_pos = bottom_layout.short_pair_plot_pos;
    short_pair_pos = bottom_layout.short_pair_pos;
    short_pair_region_used = "plot_region";
  elseif isfield(bottom_layout, 'short_pair_pos') && numel(bottom_layout.short_pair_pos) >= 4
    short_pair_plot_pos = bottom_layout.short_pair_pos;
    short_pair_pos = bottom_layout.short_pair_pos;
    short_pair_region_used = "axis_position";
  else
    short_pair_plot_pos = bottom_layout.short_pair_pos;
    short_pair_pos = bottom_layout.short_pair_pos;
    short_pair_region_used = "axis_position";
  end
  if isfield(bottom_layout, 'long_pair_plot_pos') && numel(bottom_layout.long_pair_plot_pos) >= 4
    long_pair_plot_pos = bottom_layout.long_pair_plot_pos;
    long_pair_pos = bottom_layout.long_pair_pos;
    long_pair_region_used = "plot_region";
  elseif isfield(bottom_layout, 'long_pair_pos') && numel(bottom_layout.long_pair_pos) >= 4
    long_pair_plot_pos = bottom_layout.long_pair_pos;
    long_pair_pos = bottom_layout.long_pair_pos;
    long_pair_region_used = "axis_position";
  else
    long_pair_plot_pos = bottom_layout.long_pair_pos;
    long_pair_pos = bottom_layout.long_pair_pos;
    long_pair_region_used = "axis_position";
  end

  % Use shared short-window x-span for the raw and short bars so the top row stays aligned.
  x_clip_left = axis_left_px_local_v2(trace_pos, bottom_layout.image_width) * scale_x;
  x_clip_right = axis_right_px_local_v2(trace_pos, bottom_layout.image_width) * scale_x;
  y_clip_top = axis_top_px_local_v2(trace_plot_pos, bottom_layout.image_height) * scale_y;
  y_clip_bottom = axis_bottom_px_local_v2(trace_plot_pos, bottom_layout.image_height) * scale_y;

  x_short_left = axis_left_px_local_v2(short_pair_pos, bottom_layout.image_width) * scale_x;
  x_short_right = axis_right_px_local_v2(short_pair_pos, bottom_layout.image_width) * scale_x;
  y_short_top = axis_top_px_local_v2(short_pair_plot_pos, bottom_layout.image_height) * scale_y;
  y_short_bottom = axis_bottom_px_local_v2(short_pair_plot_pos, bottom_layout.image_height) * scale_y;

  x_long_left = axis_left_px_local_v2(long_pair_pos, bottom_layout.image_width) * scale_x;
  x_long_right = axis_right_px_local_v2(long_pair_pos, bottom_layout.image_width) * scale_x;
  y_long_top = axis_top_px_local_v2(long_pair_plot_pos, bottom_layout.image_height) * scale_y;
  y_long_bottom = axis_bottom_px_local_v2(long_pair_plot_pos, bottom_layout.image_height) * scale_y;

  if isempty(t_rel)
    t_rel = 0;
  end
  t_rel = t_rel(:);
  if numel(t_rel) > 0
    t_rel = t_rel - t_rel(1);
  end
  n_frames = max(1, min(floor(n_frames), numel(t_rel)));
  if n_frames < numel(t_rel)
    idx = round(linspace(1, numel(t_rel), n_frames));
    idx = unique(idx);
    t_rel = t_rel(idx);
    n_frames = numel(t_rel);
  end

  expected_t = t_rel;
  if numel(expected_t) > 1
    clip_denom = max(expected_t(end) - expected_t(1), eps);
  else
    clip_denom = max(clip_dur, eps);
  end
  short_denom = max(bottom_layout.short_t1 - bottom_layout.short_t0, eps);
  long_denom = max(bottom_layout.long_t1 - bottom_layout.long_t0, eps);

  frac_clip = min(max(expected_t / clip_denom, 0), 1);
  % Track-to-frame mapping:
  % output frames are generated from t_rel = [0, clip_dur] where t_rel=0 aligns with clip_range(1).
  % clip_range is the short-window window, so short track starts at short_t0.
  % long track is shown on the same short clip timeline by shifting from short_t0 to long_t0.
  short_clip_t0 = bottom_layout.short_t0;
  % Keep both short and long cursors anchored to the short-window playback timeline.
  long_clip_t0 = bottom_layout.short_t0;
  frac_short = min(max((expected_t + short_clip_t0 - bottom_layout.short_t0) / short_denom, 0), 1);
  frac_long = min(max((expected_t + long_clip_t0 - bottom_layout.long_t0) / long_denom, 0), 1);

  meta = struct();
  meta.generator = 'export_peak_sync_test_v3_2024a';
  meta.created_utc = char(datetime('now', 'TimeZone', 'UTC', 'Format', 'yyyy-MM-dd''T''HH:mm:ss''Z'''));
  meta.video_path = char(string(video_path));
  meta.block_name = char(block_name);
  meta.raw_store = char(raw_store);
  meta.eeg_store = char(eeg_store);
  meta.chan_label = char(chan_label);
  meta.peak_index = peak_index;
  meta.peak_time_sec = peak_sec;
  meta.clip_range_sec = double(clip_range);
  meta.fps = fps_out;
  meta.frame_count = n_frames;
  meta.frame_t_rel_sec = t_rel;
  meta.short_window_sec = [short_window.pre_sec, short_window.post_sec];
  meta.long_window_sec = [long_window.pre_sec, long_window.post_sec];
  meta.bar_w_px = 1;
  meta.camera_truth_source = char(camera_info.camera_truth_source);
  meta.camera_frame_map_paths = struct( ...
    'cam1', char(camera_info.cam1_frame_map_csv), ...
    'cam2', char(camera_info.cam2_frame_map_csv));
  meta.layout = struct( ...
    'image_width', bottom_layout.image_width, ...
    'image_height', bottom_layout.image_height, ...
    'trace_pos', double(bottom_layout.trace_pos), ...
    'short_pair_pos', double(bottom_layout.short_pair_pos), ...
    'long_pair_pos', double(bottom_layout.long_pair_pos), ...
    'trace_plot_pos', safe_pos_to_double_local_v2(bottom_layout, 'trace_plot_pos'), ...
    'short_pair_plot_pos', safe_pos_to_double_local_v2(bottom_layout, 'short_pair_plot_pos'), ...
    'long_pair_plot_pos', safe_pos_to_double_local_v2(bottom_layout, 'long_pair_plot_pos'), ...
    'layout_choice', struct( ...
      'trace', char(trace_region_used), ...
      'short_pair', char(short_pair_region_used), ...
      'long_pair', char(long_pair_region_used)), ...
    'top_cursor_region', char(short_pair_region_used), ...
    'short_t0', bottom_layout.short_t0, ...
    'short_t1', bottom_layout.short_t1, ...
    'long_t0', bottom_layout.long_t0, ...
    'long_t1', bottom_layout.long_t1, ...
    'scale_x', scale_x, ...
    'scale_y', scale_y);
  meta.bars = struct();
  meta.bars.clip = struct( ...
    'name', 'clip', ...
    'x_px', x_clip_left + (x_clip_right - x_clip_left) * frac_clip, ...
    'y_px', [y_clip_top, y_clip_bottom], ...
    't_rel_sec', expected_t, ...
    'track_t0', 0, ...
    'track_t1', clip_dur, ...
    'track_type', 'full_clip');
  meta.bars.short = struct( ...
    'name', 'short', ...
    'x_px', x_short_left + (x_short_right - x_short_left) * frac_short, ...
    'y_px', [y_short_top, y_short_bottom], ...
    't_rel_sec', expected_t, ...
    'track_t0', bottom_layout.short_t0, ...
    'track_t1', bottom_layout.short_t1, ...
    'track_type', 'short_window');
  meta.bars.long = struct( ...
    'name', 'long', ...
    'x_px', x_long_left + (x_long_right - x_long_left) * frac_long, ...
    'y_px', [y_long_top, y_long_bottom], ...
    't_rel_sec', expected_t, ...
    'track_t0', bottom_layout.long_t0, ...
    'track_type', 'long_window', ...
    'track_t1', bottom_layout.long_t1);
  meta.camera_clips = struct( ...
    'render_mode', 'exact_frame_sequence', ...
    'cam1_path', char(camera_info.cam1_path), ...
    'cam2_path', char(camera_info.cam2_path));
  meta.camera_selection = struct( ...
    'cam1_event_row_1based', safe_numeric_row_local_v2(cam1_sel, 'event_row_1based'), ...
    'cam2_event_row_1based', safe_numeric_row_local_v2(cam2_sel, 'event_row_1based'), ...
    'cam1_sub_frame_0based', safe_numeric_row_local_v2(cam1_sel, 'sub_frame_0based'), ...
    'cam2_sub_frame_0based', safe_numeric_row_local_v2(cam2_sel, 'sub_frame_0based'), ...
    'cam1_frame_idx', safe_numeric_row_local_v2(cam1_sel, 'selected_frame_idx'), ...
    'cam2_frame_idx', safe_numeric_row_local_v2(cam2_sel, 'selected_frame_idx'), ...
    'cam1_store_frame_idx', safe_numeric_row_local_v2(cam1_sel, 'selected_store_frame_idx'), ...
    'cam2_store_frame_idx', safe_numeric_row_local_v2(cam2_sel, 'selected_store_frame_idx'), ...
    'cam1_frame_time_sec', safe_numeric_row_local_v2(cam1_sel, 'frame_time_sec'), ...
    'cam2_frame_time_sec', safe_numeric_row_local_v2(cam2_sel, 'frame_time_sec'), ...
    'cam1_target_time_sec', safe_numeric_row_local_v2(cam1_sel, 'target_time_sec'), ...
    'cam2_target_time_sec', safe_numeric_row_local_v2(cam2_sel, 'target_time_sec'), ...
    'cam1_delta_sec', safe_numeric_row_local_v2(cam1_sel, 'delta_sec'), ...
    'cam2_delta_sec', safe_numeric_row_local_v2(cam2_sel, 'delta_sec'));
end


function write_sync_meta_local_v2(meta_path, meta)
  txt = jsonencode(meta);
  fid = fopen(meta_path, 'w');
  assert(fid >= 0, 'Could not open sync metadata file for writing: %s', meta_path);
  cleaner = onCleanup(@() fclose(fid));
  fprintf(fid, '%s', txt);
  delete(cleaner);
end


function write_json_file_local_v2(path_out, payload)
  txt = jsonencode(payload);
  fid = fopen(path_out, 'w');
  assert(fid >= 0, 'Could not open JSON file for writing: %s', path_out);
  cleaner = onCleanup(@() fclose(fid));
  fprintf(fid, '%s', txt);
  delete(cleaner);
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


function layout = render_static_bottom_panel_local_v2(outpath, raw_clip, raw_fs, clip_range, peak_sec, channel_labels, raw_store, short_window, fig4, chan_label, ...
  raw_long, raw_long_fs, long_clip_range, long_window)
  [trace_x, trace_y, trace_offsets, trace_ylim] = build_trace_display_local_v2(raw_clip, raw_fs, clip_range, peak_sec, channel_labels);
  spec_short = build_clip_spectrogram_panel_local_v2(raw_clip, raw_fs, clip_range, peak_sec, channel_labels, chan_label);
  rms_short = build_clip_rms_minus_baseline_panel_local_v2(fig4, raw_store, clip_range, peak_sec);
  spec_long = build_signal_spectrogram_panel_local_v2(raw_long, raw_long_fs, long_clip_range, peak_sec);
  rms_long = build_clip_rms_minus_baseline_panel_local_v2(fig4, raw_store, long_clip_range, peak_sec);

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
  xlim(ax1, [-short_window.pre_sec, short_window.post_sec]);
  ylim(ax1, trace_ylim);
  [offsets_sorted, sort_idx] = sort(trace_offsets, 'ascend');
  yticks(ax1, offsets_sorted);
  yticklabels(ax1, channel_labels(sort_idx));
  xticks(ax1, linspace(-short_window.pre_sec, short_window.post_sec, 5));
  xtickangle(ax1, 0);
  ylabel(ax1, 'Channel');
  xlabel(ax1, 'Time relative to peak (s)');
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
  title(ax_spec_short, sprintf('%s %s spectrogram | local clip | +%.0f/-%.0f s', raw_store, chan_label, short_window.post_sec, short_window.pre_sec), 'Interpreter', 'none');
  xticks(ax_spec_short, linspace(-short_window.pre_sec, short_window.post_sec, 5));
  xtickangle(ax_spec_short, 0);
  xlabel(ax_spec_short, 'Time relative to peak (s)');
  ylabel(ax_spec_short, 'Hz');
  xlim(ax_spec_short, [-short_window.pre_sec, short_window.post_sec]);
  ylim(ax_spec_short, [0, max(spec_short.ff_hz)]);

  ax_rms_short = axes(fig, 'Position', rms_short_pos);
  hold(ax_rms_short, 'on');
  plot(ax_rms_short, rms_short.tt_rel_sec, rms_short.y_raw, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 0.8);
  plot(ax_rms_short, rms_short.tt_rel_sec, rms_short.y_30, '-', 'Color', [0.1 0.25 0.85], 'LineWidth', 1.5);
  plot(ax_rms_short, rms_short.tt_rel_sec, rms_short.y_60, '-', 'Color', [0.85 0.25 0.15], 'LineWidth', 1.5);
  yline(ax_rms_short, 0, ':', 'Color', [0.3 0.3 0.3], 'HandleVisibility', 'off');
  xline(ax_rms_short, 0, ':', 'Color', [0.7 0 0], 'LineWidth', 1.2, 'HandleVisibility', 'off');
  hold(ax_rms_short, 'off');
  title(ax_rms_short, sprintf('Raw RMS minus 5 min baseline | local clip | +%.0f/-%.0f s', short_window.post_sec, short_window.pre_sec), 'Interpreter', 'none');
  xticks(ax_rms_short, linspace(-short_window.pre_sec, short_window.post_sec, 5));
  xtickangle(ax_rms_short, 0);
  xlabel(ax_rms_short, 'Time relative to peak (s)');
  ylabel(ax_rms_short, 'RMS-5m');
  xlim(ax_rms_short, [-short_window.pre_sec, short_window.post_sec]);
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
  title(ax_spec_long, sprintf('%s %s spectrogram | local context | +%.0f/-%.0f s', raw_store, chan_label, long_window.post_sec, long_window.pre_sec), 'Interpreter', 'none');
  xticks(ax_spec_long, linspace(-long_window.pre_sec, long_window.post_sec, 5));
  xtickangle(ax_spec_long, 0);
  xlabel(ax_spec_long, 'Time relative to peak (s)');
  ylabel(ax_spec_long, 'Hz');
  xlim(ax_spec_long, [-long_window.pre_sec, long_window.post_sec]);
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
  title(ax_rms_long, sprintf('Raw RMS minus 5 min baseline | local context | +%.0f/-%.0f s', long_window.post_sec, long_window.pre_sec), 'Interpreter', 'none');
  xlabel(ax_rms_long, 'Time relative to peak (s)');
  ylabel(ax_rms_long, 'RMS-5m');
  xlim(ax_rms_long, [-long_window.pre_sec, long_window.post_sec]);
  xticks(ax_rms_long, linspace(-long_window.pre_sec, long_window.post_sec, 5));
  xtickangle(ax_rms_long, 0);
  apply_tight_rms_ylim_local_v2(ax_rms_long, rms_long.y_raw, rms_long.y_30, rms_long.y_60);
  grid(ax_rms_long, 'on');
  legend(ax_rms_long, 'Location', 'east', 'Box', 'off');

  exportgraphics(fig, outpath, 'Resolution', 96);
  png_info = imfinfo(outpath);
  layout = struct();
  layout.image_width = png_info.Width;
  layout.image_height = png_info.Height;
  drawnow limitrate nocallbacks;
  trace_plot_pos = axis_plot_region_pos_local_v2(ax1);
  spec_short_plot_pos = axis_plot_region_pos_local_v2(ax_spec_short);
  rms_short_plot_pos = axis_plot_region_pos_local_v2(ax_rms_short);
  spec_long_plot_pos = axis_plot_region_pos_local_v2(ax_spec_long);
  rms_long_plot_pos = axis_plot_region_pos_local_v2(ax_rms_long);
  layout.trace_plot_pos = trace_plot_pos;
  layout.short_t0 = clip_range(1) - peak_sec;
  layout.short_t1 = clip_range(2) - peak_sec;
  layout.long_t0 = long_clip_range(1) - peak_sec;
  layout.long_t1 = long_clip_range(2) - peak_sec;

  % Keep x-alignment based on fixed row geometry and y-extents based on rendered plot regions.
  layout.trace_pos = trace_pos;
  layout.short_pair_pos = [min([spec_short_pos(1), rms_short_pos(1)]), ...
    min([spec_short_pos(2), rms_short_pos(2)]), ...
    max([spec_short_pos(1) + spec_short_pos(3), rms_short_pos(1) + rms_short_pos(3)]) - min([spec_short_pos(1), rms_short_pos(1)]), ...
    max([spec_short_pos(2) + spec_short_pos(4), rms_short_pos(2) + rms_short_pos(4)]) - min([spec_short_pos(2), rms_short_pos(2)])];
  layout.long_pair_pos = [min([spec_long_pos(1), rms_long_pos(1)]), ...
    min([spec_long_pos(2), rms_long_pos(2)]), ...
    max([spec_long_pos(1) + spec_long_pos(3), rms_long_pos(1) + rms_long_pos(3)]) - min([spec_long_pos(1), rms_long_pos(1)]), ...
    max([spec_long_pos(2) + spec_long_pos(4), rms_long_pos(2) + rms_long_pos(4)]) - min([spec_long_pos(2), rms_long_pos(2)])];
  layout.short_pair_plot_pos = axis_union_bbox_local_v2(spec_short_plot_pos, rms_short_plot_pos);
  layout.long_pair_plot_pos = axis_union_bbox_local_v2(spec_long_plot_pos, rms_long_plot_pos);
  delete(cleanup);
  safe_close_local_v2(fig);
end


function compose_sync_test_video_ffmpeg_local_v2(ffmpeg_path, video_path, cam1_input, cam2_input, cam1_sub, cam2_sub, bottom_png, clip_dur, fps_out, num_frames, bottom_layout)
  cam1_in = char(cam1_input.input_arg);
  cam2_in = char(cam2_input.input_arg);

  if isfield(bottom_layout, 'trace_plot_pos') && numel(bottom_layout.trace_plot_pos) >= 4
    trace_plot_pos = bottom_layout.trace_plot_pos;
    trace_pos = bottom_layout.trace_pos;
    trace_region_used = "plot_region";
  elseif isfield(bottom_layout, 'trace_pos') && numel(bottom_layout.trace_pos) >= 4
    trace_plot_pos = bottom_layout.trace_pos;
    trace_pos = bottom_layout.trace_pos;
    trace_region_used = "axis_position";
  else
    trace_plot_pos = bottom_layout.trace_pos;
    trace_pos = bottom_layout.trace_pos;
    trace_region_used = "axis_position";
  end
  if isfield(bottom_layout, 'short_pair_plot_pos') && numel(bottom_layout.short_pair_plot_pos) >= 4
    short_pair_plot_pos = bottom_layout.short_pair_plot_pos;
    short_pair_pos = bottom_layout.short_pair_pos;
    short_pair_region_used = "plot_region";
  elseif isfield(bottom_layout, 'short_pair_pos') && numel(bottom_layout.short_pair_pos) >= 4
    short_pair_plot_pos = bottom_layout.short_pair_pos;
    short_pair_pos = bottom_layout.short_pair_pos;
    short_pair_region_used = "axis_position";
  else
    short_pair_plot_pos = bottom_layout.short_pair_pos;
    short_pair_pos = bottom_layout.short_pair_pos;
    short_pair_region_used = "axis_position";
  end
  if isfield(bottom_layout, 'long_pair_plot_pos') && numel(bottom_layout.long_pair_plot_pos) >= 4
    long_pair_plot_pos = bottom_layout.long_pair_plot_pos;
    long_pair_pos = bottom_layout.long_pair_pos;
    long_pair_region_used = "plot_region";
  elseif isfield(bottom_layout, 'long_pair_pos') && numel(bottom_layout.long_pair_pos) >= 4
    long_pair_plot_pos = bottom_layout.long_pair_pos;
    long_pair_pos = bottom_layout.long_pair_pos;
    long_pair_region_used = "axis_position";
  else
    long_pair_plot_pos = bottom_layout.long_pair_pos;
    long_pair_pos = bottom_layout.long_pair_pos;
    long_pair_region_used = "axis_position";
  end

  % Use shared short-window x-span for all top-row bars to avoid apparent x misalignment.
  x_clip_left = axis_left_px_local_v2(trace_pos, bottom_layout.image_width);
  x_clip_right = axis_right_px_local_v2(trace_pos, bottom_layout.image_width);
  y_clip_top = axis_top_px_local_v2(trace_plot_pos, bottom_layout.image_height);
  y_clip_bottom = axis_bottom_px_local_v2(trace_plot_pos, bottom_layout.image_height);

  x_short_left = axis_left_px_local_v2(short_pair_pos, bottom_layout.image_width);
  x_short_right = axis_right_px_local_v2(short_pair_pos, bottom_layout.image_width);
  y_short_top = axis_top_px_local_v2(short_pair_plot_pos, bottom_layout.image_height);
  y_short_bottom = axis_bottom_px_local_v2(short_pair_plot_pos, bottom_layout.image_height);

  x_long_left = axis_left_px_local_v2(long_pair_pos, bottom_layout.image_width);
  x_long_right = axis_right_px_local_v2(long_pair_pos, bottom_layout.image_width);
  y_long_top = axis_top_px_local_v2(long_pair_plot_pos, bottom_layout.image_height);
  y_long_bottom = axis_bottom_px_local_v2(long_pair_plot_pos, bottom_layout.image_height);

  bar_w = 1;
  h_clip = max(1, y_clip_bottom - y_clip_top);
  h_short = max(1, y_short_bottom - y_short_top);
  h_long = max(1, y_long_bottom - y_long_top);
  top_width = 1400;
  scale_x = top_width / double(bottom_layout.image_width);
  bottom_scaled_width = top_width;
  bottom_scaled_height = 2 * floor((double(bottom_layout.image_height) * scale_x) / 2);
  scale_y = bottom_scaled_height / double(bottom_layout.image_height);
  cam1_sub_path = ffmpeg_subtitle_filter_local_v2(cam1_sub);
  cam2_sub_path = ffmpeg_subtitle_filter_local_v2(cam2_sub);

  clip_denom = max(bottom_layout.short_t1 - bottom_layout.short_t0, eps);
  long_denom = max(bottom_layout.long_t1 - bottom_layout.long_t0, eps);
  x_clip_left = x_clip_left * scale_x;
  x_clip_right = x_clip_right * scale_x;
  x_short_left = x_short_left * scale_x;
  x_short_right = x_short_right * scale_x;
  x_long_left = x_long_left * scale_x;
  x_long_right = x_long_right * scale_x;
  y_clip_top = y_clip_top * scale_y;
  y_clip_bottom = y_clip_bottom * scale_y;
  y_short_top = y_short_top * scale_y;
  y_short_bottom = y_short_bottom * scale_y;
  y_long_top = y_long_top * scale_y;
  y_long_bottom = y_long_bottom * scale_y;

  if nargin >= 10 && isfinite(num_frames) && num_frames > 0
    expected_frames = max(1, floor(double(num_frames)));
  else
    expected_frames = max(1, round(clip_dur * fps_out));
  end

  h_clip = max(1, round((y_clip_bottom - y_clip_top) * scale_y));
  h_short = max(1, round((y_short_bottom - y_short_top) * scale_y));
  h_long = max(1, round((y_long_bottom - y_long_top) * scale_y));

  short_clip_t0 = bottom_layout.short_t0;
  % Keep both short and long cursors anchored to the short-window playback timeline.
  long_clip_t0 = bottom_layout.short_t0;
  clip_denom_time = max(clip_dur, eps);
  progress_denom_time = max((expected_frames - 1) / max(fps_out, eps), eps);
  progress_scale = clip_denom_time / progress_denom_time;
  if ~isfinite(progress_scale) || progress_scale <= 0
    progress_scale = 1;
  end
  x_clip_expr = sprintf('%0.6f + (%0.6f - %0.6f) * (t * %0.6f / %0.6f)', ...
    x_clip_left, x_clip_right, x_clip_left, progress_scale, clip_denom_time);
  frac_short_expr = sprintf('max(0, min(1, (%0.6f + (t * %0.6f) - %0.6f) / %0.6f))', ...
    short_clip_t0, progress_scale, bottom_layout.short_t0, clip_denom);
  frac_long_expr = sprintf('max(0, min(1, (%0.6f + (t * %0.6f) - %0.6f) / %0.6f))', ...
    long_clip_t0, progress_scale, bottom_layout.long_t0, long_denom);
  x_short_expr = sprintf('%0.6f + (%0.6f - %0.6f) * %s', x_short_left, x_short_right, x_short_left, frac_short_expr);
  x_long_expr = sprintf('%0.6f + (%0.6f - %0.6f) * %s', x_long_left, x_long_right, x_long_left, frac_long_expr);
  x_clip_expr = ffmpeg_filter_expr_local_v2(x_clip_expr);
  x_short_expr = ffmpeg_filter_expr_local_v2(x_short_expr);
  x_long_expr = ffmpeg_filter_expr_local_v2(x_long_expr);

  cam_filter_1 = camera_filter_stage_local_v2(0, cam1_input, 'cam1', fps_out, 700, 392);
  cam_filter_2 = camera_filter_stage_local_v2(1, cam2_input, 'cam2', fps_out, 700, 392);
  has_subtitles = ffmpeg_has_filter_local_v2(ffmpeg_path, 'subtitles');

  if has_subtitles
    cam_chain_1 = sprintf('[subcam1]fps=%d,setsar=1,setpts=PTS-STARTPTS,subtitles=%s[cam1_s];', fps_out, cam1_sub_path);
    cam_chain_2 = sprintf('[subcam2]fps=%d,setsar=1,setpts=PTS-STARTPTS,subtitles=%s[cam2_s];', fps_out, cam2_sub_path);
  else
    fprintf('  subtitle filter unavailable in this ffmpeg build; composing camera panels without time text.\n');
    cam_chain_1 = sprintf('[subcam1]fps=%d,setsar=1,setpts=PTS-STARTPTS[cam1_s];', fps_out);
    cam_chain_2 = sprintf('[subcam2]fps=%d,setsar=1,setpts=PTS-STARTPTS[cam2_s];', fps_out);
  end

  filter_complex = [ ...
    cam_filter_1, ...
    cam_filter_2, ...
    cam_chain_1, ...
    cam_chain_2, ...
    sprintf('[2:v]fps=%d,setpts=N/(%d*TB),scale=%d:%d,setsar=1[bottom0];', fps_out, fps_out, bottom_scaled_width, bottom_scaled_height), ...
    sprintf('color=red@1:r=%d:d=%0.6f:s=1x1[bar_src];', fps_out, clip_denom_time), ...
    '[bar_src]split=3[bar_clip][bar_short][bar_long];', ...
    sprintf('[bar_clip]fps=%d,scale=%d:%d[bar_clip_s];', fps_out, bar_w, h_clip), ...
    sprintf('[bar_short]fps=%d,scale=%d:%d[bar_short_s];', fps_out, bar_w, h_short), ...
    sprintf('[bar_long]fps=%d,scale=%d:%d[bar_long_s];', fps_out, bar_w, h_long), ...
    sprintf('[bottom0][bar_clip_s]overlay=x=%s:y=%0.6f[bottom1];', x_clip_expr, y_clip_top), ...
    sprintf('[bottom1][bar_short_s]overlay=x=%s:y=%0.6f[bottom2];', x_short_expr, y_short_top), ...
    sprintf('[bottom2][bar_long_s]overlay=x=%s:y=%0.6f[bottom3];', x_long_expr, y_long_top), ...
    '[cam1_s][cam2_s]hstack=inputs=2[top];', ...
    '[top][bottom3]vstack=inputs=2[out]' ...
    ];

  frame_limit_arg = sprintf('-frames:v %d ', expected_frames);
  cmd = sprintf(['%s -y -loglevel info -stats ' ...
    '%s ' ...
    '%s ' ...
    '-loop 1 -i %s ' ...
    '-filter_complex %s ' ...
    '-map "[out]" -r %d %s-c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p -movflags +faststart -shortest %s'], ...
    shell_quote_local_v2(ffmpeg_path), cam1_in, cam2_in, ...
    shell_quote_local_v2(bottom_png), shell_quote_local_v2(filter_complex), fps_out, frame_limit_arg, shell_quote_local_v2(video_path));
  fprintf('  ffmpeg cmd:\n    %s\n', cmd);

  fprintf('  bar x spans (scaled): clip=%0.2f..%0.2f  short=%0.2f..%0.2f  long=%0.2f..%0.2f\n', ...
    x_clip_left, x_clip_right, x_short_left, x_short_right, x_long_left, x_long_right);
  fprintf('  bar y spans: clip=%0.2f..%0.2f  short=%0.2f..%0.2f  long=%0.2f..%0.2f\n', ...
    y_clip_top, y_clip_bottom, y_short_top, y_short_bottom, y_long_top, y_long_bottom);
  fprintf('  bar start x at t=0: clip=%0.2f short=%0.2f long=%0.2f\n', ...
    x_clip_left + (x_clip_right - x_clip_left) * (0 / max(bottom_layout.short_t1 - bottom_layout.short_t0, eps)), ...
    x_short_left + (x_short_right - x_short_left) * (0 / max(bottom_layout.short_t1 - bottom_layout.short_t0, eps)), ...
    x_long_left + (x_long_right - x_long_left) * ((0 + bottom_layout.short_t0 - bottom_layout.long_t0) / max(bottom_layout.long_t1 - bottom_layout.long_t0, eps)));
  fprintf('  ffmpeg compose target frames: %d\n', expected_frames);
  [status, outtxt] = run_ffmpeg_with_progress_and_log_local_v2(cmd, expected_frames);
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


function out = camera_filter_stage_local_v2(input_idx0, input_spec, label, fps_out, w_px, h_px)
  if isfield(input_spec, 'kind') && string(input_spec.kind) == "sequence"
    out = sprintf(['[%d:v]fps=%d,setpts=PTS-STARTPTS,' ...
      'scale=%d:%d:force_original_aspect_ratio=decrease,' ...
      'pad=%d:%d:(ow-iw)/2:(oh-ih)/2,setsar=1[sub%s];'], ...
      input_idx0, fps_out, w_px, h_px, w_px, h_px, label);
  else
    out = sprintf('[%d:v]fps=%d,scale=%d:%d,setsar=1[sub%s];', input_idx0, fps_out, w_px, h_px, label);
  end
end


function write_bottom_sequence_local_v2(outdir, bottom_png, clip_dur, fps_out, layout)
  base = imread(bottom_png);
  [hh, ww, ~] = size(base);
  n = round(clip_dur * fps_out) + 1;
  bar_w = 1;
  if isfield(layout, 'trace_plot_pos') && numel(layout.trace_plot_pos) >= 4
    trace_plot_pos = layout.trace_plot_pos;
    trace_pos = layout.trace_pos;
    trace_region_used = "plot_region";
  elseif isfield(layout, 'trace_pos') && numel(layout.trace_pos) >= 4
    trace_plot_pos = layout.trace_pos;
    trace_pos = layout.trace_pos;
    trace_region_used = "axis_position";
  else
    trace_plot_pos = layout.trace_pos;
    trace_pos = layout.trace_pos;
    trace_region_used = "axis_position";
  end
  if isfield(layout, 'short_pair_plot_pos') && numel(layout.short_pair_plot_pos) >= 4
    short_pair_plot_pos = layout.short_pair_plot_pos;
    short_pair_pos = layout.short_pair_pos;
    short_pair_region_used = "plot_region";
  elseif isfield(layout, 'short_pair_pos') && numel(layout.short_pair_pos) >= 4
    short_pair_plot_pos = layout.short_pair_pos;
    short_pair_pos = layout.short_pair_pos;
    short_pair_region_used = "axis_position";
  else
    short_pair_plot_pos = layout.short_pair_pos;
    short_pair_pos = layout.short_pair_pos;
    short_pair_region_used = "axis_position";
  end
  if isfield(layout, 'long_pair_plot_pos') && numel(layout.long_pair_plot_pos) >= 4
    long_pair_plot_pos = layout.long_pair_plot_pos;
    long_pair_pos = layout.long_pair_pos;
    long_pair_region_used = "plot_region";
  elseif isfield(layout, 'long_pair_pos') && numel(layout.long_pair_pos) >= 4
    long_pair_plot_pos = layout.long_pair_pos;
    long_pair_pos = layout.long_pair_pos;
    long_pair_region_used = "axis_position";
  else
    long_pair_plot_pos = layout.long_pair_pos;
    long_pair_pos = layout.long_pair_pos;
    long_pair_region_used = "axis_position";
  end

  % Use shared short-window x-span for preview rendering of top-row bars.
  x_clip_left = axis_left_px_local_v2(trace_pos, ww);
  x_clip_right = axis_right_px_local_v2(trace_pos, ww);
  y_clip_top = axis_top_px_local_v2(trace_plot_pos, hh);
  y_clip_bottom = axis_bottom_px_local_v2(trace_plot_pos, hh);
  x_short_left = axis_left_px_local_v2(short_pair_pos, ww);
  x_short_right = axis_right_px_local_v2(short_pair_pos, ww);
  y_short_top = axis_top_px_local_v2(short_pair_plot_pos, hh);
  y_short_bottom = axis_bottom_px_local_v2(short_pair_plot_pos, hh);
  x_long_left = axis_left_px_local_v2(long_pair_pos, ww);
  x_long_right = axis_right_px_local_v2(long_pair_pos, ww);
  y_long_top = axis_top_px_local_v2(long_pair_plot_pos, hh);
  y_long_bottom = axis_bottom_px_local_v2(long_pair_plot_pos, hh);
  for ii = 1:n
    frac = (ii - 1) / max(n - 1, 1);
    rgb = base;
    t_abs = layout.short_t0 + frac * (layout.short_t1 - layout.short_t0);
    clip_pos_frac = max(0, min(1, (t_abs - layout.short_t0) / max(layout.short_t1 - layout.short_t0, eps)));
    short_pos_frac = max(0, min(1, (t_abs - layout.short_t0) / max(layout.short_t1 - layout.short_t0, eps)));
    long_pos_frac = max(0, min(1, (t_abs - layout.long_t0) / max(layout.long_t1 - layout.long_t0, eps)));
    x_clip = round(x_clip_left + clip_pos_frac * (x_clip_right - x_clip_left));
    x_short = round(x_short_left + short_pos_frac * (x_short_right - x_short_left));
    rgb = paint_vertical_bar_local_v2(rgb, x_clip, [y_clip_top y_clip_bottom], bar_w, [220 0 0]);
    x_long = round(x_long_left + long_pos_frac * (x_long_right - x_long_left));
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


function map = map_camera_frames_local_v2(frame_map, t_abs)
  onset_sec = frame_map.tdt_time_sec(:);
  avi_frame_idx = frame_map.avi_frame_idx(:);
  event_row_1based = frame_map.event_row_1based(:);
  sub_frame_0based = frame_map.sub_frame_0based(:);
  n = numel(t_abs);
  sel_frame = nan(n,1);
  sel_time = nan(n,1);
  sel_row = nan(n,1);
  sel_sub = nan(n,1);
  sel_store_frame = nan(n,1);
  for ii = 1:n
    [~, jj] = min(abs(onset_sec - t_abs(ii)));
    % Decode the AVI using camera-event row order, which matches the old
    % exact exporter and the visually correct v2 behavior for this block.
    sel_frame(ii) = event_row_1based(jj);
    sel_time(ii) = onset_sec(jj);
    sel_row(ii) = event_row_1based(jj);
    sel_sub(ii) = sub_frame_0based(jj);
    sel_store_frame(ii) = avi_frame_idx(jj);
  end
  [uniq_frame, ~, local_idx] = unique(sel_frame, 'stable');
  map = struct();
  map.frame_idx = uniq_frame;
  map.local_idx = local_idx;
  map.frame_time_sec = sel_time;
  map.row_idx = sel_row;
  map.event_row_1based = sel_row;
  map.sub_frame_0based = sel_sub;
  map.store_frame_idx = sel_store_frame;
  map.target_time_sec = t_abs(:);
  map.delta_sec = sel_time - t_abs(:);
  map.selected_frame_idx = sel_frame;
  map.selected_store_frame_idx = sel_store_frame;
end


function spec = build_exact_camera_input_local_v2(ffmpeg_path, video_path, sel, workdir, tag, fps_out, clip_dur)
  spec = struct( ...
    'kind', "color", ...
    'input_arg', sprintf('-f lavfi -t %.6f -i color=c=black:s=%dx%d:r=%d', clip_dur, 700, 392, fps_out), ...
    'sequence_dir', "", ...
    'extract_dir', "", ...
    'frame_pattern', "", ...
    'frame_count', max(1, numel(sel.target_time_sec)));

  if string(video_path) == "" || exist(video_path, 'file') ~= 2 || ~isfield(sel, 'selected_frame_idx') || isempty(sel.selected_frame_idx)
    fprintf('  %s missing exact camera source; using black filler input\n', tag);
    return;
  end

  seq_dir = fullfile(workdir, [tag '_sequence']);
  extract_dir = fullfile(workdir, [tag '_extract']);
  mkdir(seq_dir);
  mkdir(extract_dir);

  extract_needed_camera_frames_local_v2(ffmpeg_path, video_path, sel.selected_frame_idx, extract_dir, tag);
  materialize_exact_camera_sequence_local_v2(sel, extract_dir, seq_dir, tag);

  spec.kind = "sequence";
  spec.sequence_dir = string(seq_dir);
  spec.extract_dir = string(extract_dir);
  spec.frame_pattern = string(fullfile(seq_dir, 'frame_%06d.png'));
  spec.input_arg = sprintf('-framerate %d -i %s', fps_out, shell_quote_local_v2(char(spec.frame_pattern)));
end


function extract_needed_camera_frames_local_v2(ffmpeg_path, video_path, frame_idx, outdir, tag)
  frame_idx = round(frame_idx(:));
  assert(~isempty(frame_idx), 'No camera frames requested for %s', tag);
  min_idx = min(frame_idx);
  max_idx = max(frame_idx);
  outpat = fullfile(outdir, 'src_%06d.png');
  select_expr = sprintf('select=between(n\\,%d\\,%d)', min_idx - 1, max_idx - 1);
  cmd = sprintf('%s -y -i %s -vf %s -vsync 0 %s', ...
    shell_quote_local_v2(ffmpeg_path), shell_quote_local_v2(video_path), shell_quote_local_v2(select_expr), shell_quote_local_v2(outpat));
  expected_frames = max(1, max_idx - min_idx + 1);
  fprintf('  ffmpeg exact frame extract (%s): source frames %d..%d (%d frames)\n', tag, min_idx, max_idx, expected_frames);
  [status, outtxt] = run_ffmpeg_with_progress_and_log_local_v2(cmd, expected_frames);
  assert(status == 0, 'ffmpeg camera frame extract failed for %s:\n%s', tag, outtxt);
end


function materialize_exact_camera_sequence_local_v2(sel, extract_dir, seq_dir, tag)
  selected_frame_idx = round(sel.selected_frame_idx(:));
  min_idx = min(selected_frame_idx);
  n = numel(selected_frame_idx);
  for ii = 1:n
    rel = selected_frame_idx(ii) - min_idx + 1;
    src = fullfile(extract_dir, sprintf('src_%06d.png', rel));
    dst = fullfile(seq_dir, sprintf('frame_%06d.png', ii));
    if exist(src, 'file') ~= 2
      error(['Could not decode requested %s AVI frame %d for target EEG time %0.6f s ' ...
        '(selected camera time %0.6f s).'], ...
        tag, selected_frame_idx(ii), sel.target_time_sec(ii), sel.frame_time_sec(ii));
    end
    [ok, msg] = copyfile(src, dst, 'f');
    assert(ok == 1, 'Could not materialize %s output frame %d: %s', tag, ii, msg);
    if ii == 1 || ii == n || mod(ii, 200) == 0
      fprintf('  %s exact sequence frame %d / %d\n', tag, ii, n);
    end
  end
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
  expected_frames = max(1, numel(unique(frame_idx)));
  fprintf('  ffmpeg frame extract (%s): target frames: %d\n', tag, expected_frames);
  [status, outtxt] = run_ffmpeg_with_progress_and_log_local_v2(cmd, expected_frames);
  assert(status == 0, 'ffmpeg frame extract failed:\n%s', outtxt);

  frames = cell(numel(unique(frame_idx, 'stable')), 1);
  uniq_frame = unique(frame_idx, 'stable');
  for ii = 1:numel(uniq_frame)
    rel = uniq_frame(ii) - min_idx + 1;
    frames{ii} = imread(fullfile(tmpdir_out, sprintf('frame_%06d.png', rel)));
  end
end


function [trace_x, trace_y, offsets, ylims] = build_trace_display_local_v2(raw_clip, raw_fs, clip_range, peak_sec, channel_labels)
  n_chan = size(raw_clip, 1);
  n_samp = size(raw_clip, 2);
  t_abs = clip_range(1) + (0:n_samp-1) ./ raw_fs;
  t_rel = t_abs - peak_sec;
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


function out = build_clip_spectrogram_panel_local_v2(raw_clip, raw_fs, clip_range, peak_sec, channel_labels, chan_label)
  cc = find(channel_labels == chan_label, 1, 'first');
  if isempty(cc)
    cc = 1;
  end
  sig = raw_clip(cc, :);
  out = build_signal_spectrogram_panel_local_v2(sig, raw_fs, clip_range, peak_sec);
end


function out = build_signal_spectrogram_panel_local_v2(sig, fs, clip_range, peak_sec)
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
  out.tt_rel_sec = t_abs(t_keep) - peak_sec;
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


function out = build_clip_rms_minus_baseline_panel_local_v2(fig4, raw_store, clip_range, peak_sec)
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
    [~, mid_idx] = min(abs(tt - peak_sec));
    keep(mid_idx) = true;
  end
  out = struct();
  out.tt_rel_sec = tt(keep) - peak_sec;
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


function pos = axis_plot_region_pos_local_v2(ax)
  pos = get(ax, 'Position');
  inset = get(ax, 'TightInset');
  inset = max(inset, 0);
  inner_w = pos(3) - inset(1) - inset(3);
  inner_h = pos(4) - inset(2) - inset(4);
  if any(~isfinite(inset)) || inner_w < 0.7 * pos(3) || inner_h < 0.7 * pos(4)
    inset(1) = 0;
    inset(2) = 0;
    inset(3) = 0;
    inset(4) = 0;
    inner_w = pos(3);
    inner_h = pos(4);
  end
  pos = [ ...
    pos(1) + inset(1), ...
    pos(2) + inset(2), ...
    max(0, inner_w), ...
    max(0, inner_h) ...
  ];
end


function pos = axis_union_bbox_local_v2(pos_a, pos_b)
  left = min(pos_a(1), pos_b(1));
  right = max(pos_a(1) + pos_a(3), pos_b(1) + pos_b(3));
  bottom = min(pos_a(2), pos_b(2));
  top = max(pos_a(2) + pos_a(4), pos_b(2) + pos_b(4));
  pos = [left, bottom, max(0, right - left), max(0, top - bottom)];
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


function out = safe_pos_to_double_local_v2(container, field_name)
  if isfield(container, field_name)
    val = container.(field_name);
    if numel(val) == 4 && all(isfinite(val))
      out = double(val);
      return;
    end
  end
  out = [];
end


function out = safe_numeric_row_local_v2(container, field_name)
  if isfield(container, field_name)
    val = container.(field_name);
    if ~isempty(val)
      out = double(val(:)).';
      return;
    end
  end
  out = [];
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


function out = ffmpeg_filter_expr_local_v2(txt)
  out = char(string(txt));
  out = ['''' out ''''];
end


function [status, outtxt] = run_ffmpeg_with_progress_and_log_local_v2(cmd, expected_frames)
  if nargin < 3 || isempty(expected_frames)
    expected_frames = NaN;
  end
  has_stats = contains(cmd, '-stats', 'IgnoreCase', true);
  has_progress = contains(cmd, '-progress', 'IgnoreCase', true);
  if ~has_stats && ~has_progress
    cmd = [cmd ' -stats'];
  end

  log_path = fullfile(tempdir, ['ffmpeg_v3_' char(java.util.UUID.randomUUID) '.log']);
  if isfinite(expected_frames)
    fprintf('  expecting %d frames (showing live ffmpeg progress below)\n', expected_frames);
  end

  cmd_with_log = sprintf('%s 2>&1 | tee %s', cmd, shell_quote_local_v2(log_path));
  status = system(cmd_with_log);
  if exist(log_path, 'file')
    outtxt = strtrim(fileread(log_path));
    if ~isempty(outtxt)
      % keep only the most recent summary region to avoid giant logs in asserts
      lines = regexp(outtxt, '\r\n|\r|\n', 'split');
      if numel(lines) > 200
        outtxt = strjoin(lines(end-199:end), sprintf('\\n'));
      end
    end
  else
    outtxt = '';
  end
  if status ~= 0
    fprintf('  ffmpeg command failed. full log: %s\n', log_path);
  end
end


function out = ffmpeg_filter_quote_local_v2(txt)
  txt = char(string(txt));
  txt = strrep(txt, '\', '\\');
  txt = strrep(txt, ':', '\:');
  txt = strrep(txt, '''', '\\''');
  txt = strrep(txt, ',', '\,');
  out = ['''' txt ''''];
end


function out = ffmpeg_filter_path_local_v2(txt)
  txt = char(string(txt));
  txt = strrep(txt, '\', '\\');
  txt = strrep(txt, ':', '\:');
  txt = strrep(txt, ';', '\;');
  out = txt;
end


function out = ffmpeg_subtitle_filter_local_v2(path_in)
  path_filter = ffmpeg_filter_path_local_v2(path_in);
  out = ['filename=' path_filter];
end


function has_filter = ffmpeg_has_filter_local_v2(ffmpeg_path, filter_name)
  [status, out] = system([ffmpeg_path ' -filters']);
  has_filter = false;
  if status ~= 0 || isempty(out)
    return;
  end
  token = lower(strtrim(filter_name));
  has_filter = contains(lower(out), token, 'IgnoreCase', false);
end


function out = system_capture_local_v2(cmd)
  [status, out] = system(cmd);
  assert(status == 0, 'Command failed: %s', cmd);
  out = strtrim(out);
end
