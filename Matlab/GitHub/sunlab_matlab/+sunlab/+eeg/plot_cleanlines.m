function fig = plot_cleanlines(data_raw, data_filt, cfg)


    fig = figure; 
    nCh   = size(data_filt.data,1);
    tiles = tiledlayout(nCh,1);
    tt1 = 0:size(data_raw.data,2)-1;
    tt1 = tt1 / data_raw.fs;
    tt2 = 0:size(data_filt.data,2)-1;
    tt2 = tt2 / data_filt.fs;
    for ii = 1:size(data_filt.data,1)
      nexttile
      plot(tt1, 1e6*data_raw.data(ii,:));
      hold on
      plot(tt2, 1e6*data_filt.data(ii,:));
      hold off
      ylabel('uV');
      if ii == 1
        legend('Raw EEG','Cleaned EEG');
      end
      if ii == nCh
        xlabel('time (s)');
      end
      if isfield(data_filt,'cfg_cleanline')
        title(sprintf('Ch%d (iter=%d)',ii, data_filt.cfg_cleanline.enditer(ii)));
      else
        title(sprintf('Ch%d (iter=%d)',ii));
      end
    end

    title(tiles,sprintf('%s: Line Noise Cleaning', cfg.expid), 'interpreter', 'none');
    pos = fig.Position;
    pos(3) = 2*pos(3);
    pos(2) = pos(2) - pos(4) * 0.25*(nCh-1);
    pos(4) = pos(4) * (1 + 0.25*(nCh-1));
    fig.Position = pos;
    
    
end