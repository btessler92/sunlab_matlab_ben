function fig = plot_linefilter(figtitle, data_raw, data_filt, cfg)
%% plot_linefilter.m
%   fig = plot_linefilter(figtitle, data_raw, data_filt, cfg)
% Plot EEG line-filtering results.
%
% Input:
%   figtitle  - title of figure
%   data_raw  - Stream data before line noise filtering
%   data_filt - Stream data after line noise filtering
%   cfg       - Config output from filter_eeg()

  import sunlab.eeg.powerDb;

  fs = cfg.fs__hz;
  for cc = 1:size(data_raw,1)
    [Praw(cc,:), ff] = pwelch(double(data_raw(cc,:)), 2^16,[],[],fs);
     Pfilt(cc,:)     = pwelch(double(data_filt(cc,:)),2^16,[],[],fs);
  end

  fig = figure;
  tiles = tiledlayout(2, cfg.lineHarmonics);

  for ii = 1:cfg.lineHarmonics
    ax = [];
    ax(1) = nexttile(ii);
    plot(ff, powerDb(Praw));
    ax(2) = nexttile(ii+cfg.lineHarmonics);
    plot(ff, powerDb(Pfilt));

    linkaxes(ax,'x');
    xlim(ii*cfg.lineF0__hz + [-1 1]);
    
    if ii == 1
      xlabel(ax(2), 'Hz');
      title(ax(1), 'Unfiltered data');
      title(ax(2), 'Line-filtered data');
    end    
  end

  title(tiles, figtitle);
  pos = get(fig,'Position');
  pos(3) = 2*pos(3);
  set(fig,'Position',pos)
  
end