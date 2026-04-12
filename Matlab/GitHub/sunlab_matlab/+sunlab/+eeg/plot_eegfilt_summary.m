function fig = plot_eegfilt_summary(figtitle, dattitles, data, cfg)
%% plot_eegfilt_summary.m
%   fig = plot_eegfilt_summary(figtitle, data_raw, data_filt, cfg)
% Plot overall EEG fitering result.
%
% Input:
%   figtitle    - title of figure
%   data_raw    - Stream data before artefact removal
%   data_rmstim - Stream data after artegact removal
%   cfg         - Config output from filter_eeg()

  winsize = 2^16;
  Fmax    = 700;
  fs      = cfg.fs__hz;
  
  if ~iscell(data)
    data = {data};
  end

  ndat = numel(data); 
  
  fig = figure;
  tiles = tiledlayout(ndat,3);

  ax = [];
  for dd = 1:numel(data)
    [Pdat, ff] = pwelch(double(data{dd}'),winsize,[],[],fs);
    Pdat = 1e6*sqrt(Pdat);
    
    ax(dd,1) = nexttile(1 + 3*(dd-1));
    semilogy(ff,Pdat);
    ylabel('uV');
    title(dattitles{dd});   
    
    ax(dd,2) = nexttile(2 + 3*(dd-1));
    semilogy(ff,Pdat);
    ax(dd,3) = nexttile(3 + 3*(dd-1));
    semilogy(ff,Pdat);
  end
  xlabel('Hz');
  
  linkaxes(ax(:,1),'x');
  linkaxes(ax(:,2),'x');
  linkaxes(ax(:,3),'x');
  xlim(ax(1,1),[0 80]);
  xlim(ax(1,2),[80 200]);
  xlim(ax(1,3),[250 500]);
end
