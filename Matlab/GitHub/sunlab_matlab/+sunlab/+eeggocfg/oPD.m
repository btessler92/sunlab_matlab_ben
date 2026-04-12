function cfg = cfg_ca1_chr2()

cfg.PROJECT    = 'Optostim Population Response';
cfg.VERSION    = 'v1.0, 2021.7.15';

cfg.README     = struct();
cfg.README.tdt = 'For identifying TDT data';

% configuration for identifying TDT data
cfg.tdt.raweeg_stream      = 'Raw1';
cfg.tdt.filteredeeg_stream = 'EEG1';
cfg.tdt.ipsi_CA1_channel   = 1;
cfg.tdt.stim_wave          = 'Wav1';
cfg.tdt.stim_train         = 'Brst';
cfg.tdt.stim_pulse         = 'Pls_';
cfg.tdt.stim_on__sec       = 1800;
cfg.tdt.stim_on__sec       = 1800 + 1800;

cfg.pulsetime__ms = [-10 60];
cfg.traintime__ms = [-2000 45000];

cfg.tdt.README = struct();
cfg.tdt.README.epocs.Cam1 = 'Camera 1 frame counter';
cfg.tdt.README.epocs.Cam2 = 'Camera 1 frame counter';
cfg.tdt.README.epocs.Pls_ = 'Stim pulse events';
cfg.tdt.README.epocs.Brst = 'Stim train events (each train have multiple pulses)';
cfg.tdt.README.streams.Raw1 = 'Unfiltered EEG';
cfg.tdt.README.streams.EEG1 = 'EEG filter between 3 to 300 or 1000 Hz';
cfg.tdt.README.streams.Beta = 'EEG filtered in the Beta band';
cfg.tdt.README.streams.Wav1 = 'Stim pulse output';
cfg.tdt.README.Power_StimOn = 'Mean signal power during stimulus train delivery from identify_maxRespCh()';
cfg.tdt.README.Power_StimOn = 'Mean signal power outside stimulus train delivery from identify_maxRespCh()';



end