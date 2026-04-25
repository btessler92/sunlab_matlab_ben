function report = compare_v4_camera_selection_oracle_2024a(block_name, pair_name, channel_index, peak_index, short_window_sec, long_window_sec, blkdir_override, max_output_frames, report_json_path)
% Compare v4 camera selection against the original exact camera logic.
% The oracle logic uses nearest Cam*.onset row with Cam*.data as AVI frame index.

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
    short_window_sec = "+120/-120";
  end
  if nargin < 6 || isempty(long_window_sec)
    long_window_sec = "+1800/-1800";
  end
  if nargin < 7
    blkdir_override = [];
  end
  if nargin < 8
    max_output_frames = 10;
  end
  if nargin < 9
    report_json_path = [];
  end

  outputs = export_peak_sync_test_v4_2024a(block_name, pair_name, channel_index, peak_index, short_window_sec, long_window_sec, blkdir_override, max_output_frames);
  meta = jsondecode(fileread(char(outputs.meta_json_path)));
  cam1_v4 = normalize_meta_camera_selection_local_compare(meta.camera_selection, 'cam1');
  cam2_v4 = normalize_meta_camera_selection_local_compare(meta.camera_selection, 'cam2');

  block_name = string(block_name);
  pair_name = string(pair_name);
  raw_store = "Raw" + pair_name;
  repo_root = configure_headless_2024a();
  if ~isempty(blkdir_override)
    blkdir = char(string(blkdir_override));
  else
    blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  end
  assert(max(abs(cam1_v4.target_time_sec - cam2_v4.target_time_sec), [], 'omitnan') <= 1e-9, ...
    'Cam1 and Cam2 target EEG times differ in the v4 metadata.');
  t_abs = cam1_v4.target_time_sec;

  thead = sunlab.tdt.tdtsplit(blkdir, Inf);
  [~, cam_dat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {'Cam1','Cam2'});
  cam1_oracle = map_oracle_camera_local_compare(cam_dat.epocs.Cam1.onset(:), cam_dat.epocs.Cam1.data(:), t_abs);
  cam2_oracle = map_oracle_camera_local_compare(cam_dat.epocs.Cam2.onset(:), cam_dat.epocs.Cam2.data(:), t_abs);

  report = struct();
  report.block_name = char(block_name);
  report.raw_store = char(raw_store);
  report.meta_json_path = char(outputs.meta_json_path);
  report.video_path = char(outputs.video_path);
  report.frame_count = numel(t_abs);
  report.cam1 = compare_camera_selection_local_compare(cam1_v4, cam1_oracle);
  report.cam2 = compare_camera_selection_local_compare(cam2_v4, cam2_oracle);
  report.matches_all = report.cam1.matches_all && report.cam2.matches_all;

  if ~isempty(report_json_path)
    fid = fopen(char(report_json_path), 'w');
    assert(fid >= 0, 'Could not open oracle comparison report for writing: %s', char(report_json_path));
    cleaner = onCleanup(@() fclose(fid));
    fprintf(fid, '%s', jsonencode(report));
    delete(cleaner);
  end

  assert(report.cam1.matches_all, 'Cam1 v4/oracle mismatch: %s', report.cam1.summary);
  assert(report.cam2.matches_all, 'Cam2 v4/oracle mismatch: %s', report.cam2.summary);
end


function out = normalize_meta_camera_selection_local_compare(sel, prefix)
  out = struct();
  out.event_row_1based = reshape(double(sel.([prefix '_event_row_1based'])), [], 1);
  out.frame_idx = reshape(double(sel.([prefix '_frame_idx'])), [], 1);
  out.frame_time_sec = reshape(double(sel.([prefix '_frame_time_sec'])), [], 1);
  out.target_time_sec = reshape(double(sel.([prefix '_target_time_sec'])), [], 1);
  out.delta_sec = reshape(double(sel.([prefix '_delta_sec'])), [], 1);
end


function out = map_oracle_camera_local_compare(onset_sec, avi_frame_idx, t_abs)
  onset_sec = double(onset_sec(:));
  avi_frame_idx = double(avi_frame_idx(:));
  n = numel(t_abs);
  row_idx = nan(n, 1);
  frame_idx = nan(n, 1);
  frame_time_sec = nan(n, 1);
  for ii = 1:n
    [~, jj] = min(abs(onset_sec - t_abs(ii)));
    row_idx(ii) = jj;
    frame_idx(ii) = avi_frame_idx(jj);
    frame_time_sec(ii) = onset_sec(jj);
  end
  out = struct();
  out.event_row_1based = row_idx;
  out.frame_idx = frame_idx;
  out.frame_time_sec = frame_time_sec;
  out.target_time_sec = t_abs(:);
  out.delta_sec = frame_time_sec - t_abs(:);
end


function out = compare_camera_selection_local_compare(v4_sel, oracle_sel)
  same_rows = isequal(v4_sel.event_row_1based, oracle_sel.event_row_1based);
  same_frames = isequal(v4_sel.frame_idx, oracle_sel.frame_idx);
  same_frame_times = max(abs(v4_sel.frame_time_sec - oracle_sel.frame_time_sec), [], 'omitnan') <= 1e-9;
  same_target_times = max(abs(v4_sel.target_time_sec - oracle_sel.target_time_sec), [], 'omitnan') <= 1e-9;
  same_deltas = max(abs(v4_sel.delta_sec - oracle_sel.delta_sec), [], 'omitnan') <= 1e-9;

  out = struct();
  out.matches_rows = same_rows;
  out.matches_frames = same_frames;
  out.matches_frame_times = same_frame_times;
  out.matches_target_times = same_target_times;
  out.matches_deltas = same_deltas;
  out.matches_all = same_rows && same_frames && same_frame_times && same_target_times && same_deltas;
  out.summary = sprintf('rows=%d frames=%d frame_times=%d target_times=%d deltas=%d', ...
    same_rows, same_frames, same_frame_times, same_target_times, same_deltas);
end
