function labels = get_display_channel_labels_2024a(n_chan)
% Return canonical display labels for the 12-channel implant layout.

  if nargin < 1 || isempty(n_chan)
    n_chan = 12;
  end

  base_labels = [
    "CA1-L"
    "CA1-R"
    "DG-L"
    "DG-R"
    "Ent-L"
    "Ent-R"
    "CG-L"
    "CG-R"
    "ANT-L"
    "ANT-R"
    "Sub-L"
    "Sub-R"
  ];

  if n_chan <= numel(base_labels)
    labels = base_labels(1:n_chan);
  else
    extra = compose('Ch-%02d', (numel(base_labels) + 1):n_chan).';
    labels = [base_labels; extra];
  end
end
