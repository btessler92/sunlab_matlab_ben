function cfg = PowerStep()

cfg.PROJECT    = 'Optogenetics PowerStepping Recording';
cfg.VERSION    = 'v4.0, 2021.11.18';

cfg.README             = struct();
cfg.README.tdt         = 'For identifying TDT data';

% Experiment configuration
cfg.expcfg.Recording    = '';
cfg.expcfg.Mouse        = '';
cfg.expcfg.LightSource  = {'Lx465','Lx590','Lx615','Dx465','Dx595',''};
cfg.expcfg.DriverPort   = 1;
cfg.expcfg.MaxPower__mA = 1000;
cfg.expcfg.MeasuredPower__percent         = 100;
cfg.expcfg.MeasuredPower_as_displayed__mW = 0;
cfg.expcfg.PowerMode                 = {'Continuous','Pulsed','Pulsed'};
cfg.expcfg.PulsePeriod__ms           = 10;
cfg.expcfg.PulseDutyCycle__percent   = 50;

% processing directives
cfg.eegsnip__ms    = [-10   50];
cfg.photomsnip__ms = [-100 700];

% configuration for identifying TDT data
cfg.tdt.raweeg_stream      = 'Raw1';
cfg.tdt.filteredeeg_stream = 'EEG1';
cfg.tdt.ipsi_CA1_channel   = 1;
cfg.tdt.stim_wave          = 'Wav1';
cfg.tdt.stim_train         = 'Brst';
cfg.tdt.stim_pulse         = 'Pls_';
cfg.tdt.stim_on__sec       = 1800;

cfg.tdt.README = struct();
cfg.tdt.README.epocs.Cam1 = 'Camera 1 frame counter';
cfg.tdt.README.epocs.Cam2 = 'Camera 1 frame counter';
cfg.tdt.README.epocs.Pls_ = 'Stim pulse events';
cfg.tdt.README.streams.Raw1 = 'Unfiltered EEG';
cfg.tdt.README.streams.EEG1 = 'EEG filter between 3 to 300 or 1000 Hz';
cfg.tdt.README.streams.Beta = 'EEG filtered in the Beta band';
cfg.tdt.README.streams.Wav1 = 'Stim pulse output';
cfg.tdt.README.Power_StimOn = 'Mean signal power during stimulus train delivery from identify_maxRespCh()';

end