function fig = plot_eegbands(figtitle, eegtitles, eeg, cfg)
%% plot_eegbands.m
%   fig = plot_eegbands(figtitle, eeg_raw, egg_filt, cfg)
% Plot EEG bands output
%
% Input:
%   figtitle - title of figure
%   eeg_raw  - EEG bandpass on raw eeg data
%   eeg_filt - EEG bandpass on filtered eeg data
%   cfg      - Config output from bandpass_eeg()

  if ~iscell(eeg)
    eeg = {eeg};
  end

  winsize = 2^16;
  Fmax    = 700;
  fs      = cfg.fs__hz;
  nEEG    = numel(eeg);
  
  fig = figure;
  tiles = tiledlayout(3,nEEG,'TileIndexing','columnmajor');  

  for ii = 1:nEEG
  
    [Peeg, ff] = pwelch(double(eeg{ii}.base),winsize,[],[],fs);
    fmask = ff <= Fmax;
    ax(ii,1) = nexttile;
    semilogy(ff(fmask), 1e6*sqrt(Peeg(fmask)));
    if ii == 1
      title([eegtitles{ii},': Bandpass 3-300Hz']);
    else
      title(eegtitles{ii});
    end
    
    Pripp = pwelch(eeg{ii}.ripple,winsize,[],[],fs);
    ax(ii,2) = nexttile;
    semilogy(ff(fmask), 1e6*sqrt(Pripp(fmask)));
    if ii == 1
      title('Bandpass 80-200Hz (Ripples)');
    end   
    
    Pfrip = pwelch(eeg{ii}.fastrip,winsize,[],[],fs);
    ax(ii,3) = nexttile;
    semilogy(ff(fmask), 1e6*sqrt(Pfrip(fmask)));
    if ii == 1
      ylabel('uV')
      xlabel('Hz');
      title('Bandpass 250-500Hz (Fast Ripples)');
    end
    
% %     Peeg  = pwelch(eeg_filt.base,winsize,[],[],fs);
% %     Pripp = pwelch(eeg_filt.ripple,winsize,[],[],fs);
% %     Pfrip = pwelch(eeg_filt.fastrip,winsize,[],[],fs);
% % 
% %     ax = [];
% %     ax(1,1) = nexttile(1);
% %     semilogy(ff(fmask), 1e6*sqrt(Peeg1(fmask)));
% %     title('Original EEG: Bandpass 3-300Hz');
% %     ax(2,1) = nexttile(3);
% %     semilogy(ff(fmask), 1e6*sqrt(Pripp1(fmask)));
% %     title('Bandpass 80-200Hz (Ripples)');
% %     ax(3,1) = nexttile(5);
% %     semilogy(ff(fmask), 1e6*sqrt(Pfrip1(fmask)));
% %     ylabel('uV')
% %     xlabel('Hz');
% %     title('Bandpass 250-500Hz (Fast Ripples)');
% % 
% %     ax(1,2) = nexttile(2);
% %     semilogy(ff(fmask), 1e6*sqrt(Peeg(fmask)));
% %     title({'Filtered EEG','(Stim resp removed, Line-noise filtered)'});
% %     ax(2,2) = nexttile(4);
% %     semilogy(ff(fmask), 1e6*sqrt(Pripp(fmask)));
% %     ax(3,2) = nexttile(6);
% %     semilogy(ff(fmask), 1e6*sqrt(Pfrip(fmask)));
    
  end

  linkaxes(ax,'x');
  xlim([0 Fmax]);
  
  title(tiles, figtitle, 'interpreter', 'none');
  pos = get(fig,'Position');
  pos(3) = 2*pos(3);
  set(fig,'Position',pos)  
end