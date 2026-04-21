function outputs = render_qc_dashboard_v2b_2024a(block_name, qc_mat_path, window_index, pair_names)
% Render QC dashboard Figure 2b as a standalone transient RMS figure.

  if nargin < 1
    block_name = "";
  end
  if nargin < 2
    qc_mat_path = "";
  end
  if nargin < 3
    window_index = [];
  end
  if nargin < 4
    pair_names = [];
  end

  outputs = render_qc_dashboard_v2_2024a(block_name, qc_mat_path, window_index, pair_names, "transient2b");
end
