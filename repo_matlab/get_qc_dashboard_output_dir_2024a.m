function out_dir = get_qc_dashboard_output_dir_2024a(block_name, eeg_store)
% Return the organized QC dashboard output directory.

  repo_root = configure_headless_2024a();
  out_dir = fullfile(repo_root, 'QC_Figures', char(block_name), char(eeg_store));
  if ~isfolder(out_dir)
    mkdir(out_dir);
  end
end
