function cfg = PowerStep()

cfg.PROJECT    = 'Optogenetics PowerStepping Recording';
cfg.VERSION    = 'v3.0, 2021.9.27';

cfg.README     = struct();
cfg.README.tdt = 'For identifying TDT data';
cfg.LIGHT_SRC  = {'Lx465','Lx590','Lx615','Lg473','Lg589','Dx465','Dx595','M470','M595','M617','M625','Lx560'};
cfg.POWER_MODE = {'Continuous','Pulsed'};

% Experiment configuration
cfg.expcfg.ExpInfo.Recording    = '';
cfg.expcfg.ExpInfo.Mouse        = '';
cfg.expcfg.ExpInfo.ExpProtocol  = '';
cfg.expcfg.ExpInfo.StimProtocol = 'PowerStep';
cfg.expcfg.ExpInfo.ExpNotes     = '';

cfg.expcfg.OptostimInfo.LightSource                    = cfg.LIGHT_SRC{1};
cfg.expcfg.OptostimInfo.DriverPort                     = 1;
cfg.expcfg.OptostimInfo.MaxPower__mA                   = 1000;
cfg.expcfg.OptostimInfo.MeasuredPower__percent         = 100;
cfg.expcfg.OptostimInfo.MeasuredPower_as_displayed__mW = 0;
cfg.expcfg.OptostimInfo.PowerMode                      = cfg.POWER_MODE{2};
cfg.expcfg.OptostimInfo.PulsePeriod__ms                = 10;
cfg.expcfg.OptostimInfo.PulseDutyCycle__percent        = 50;

% processing directives
cfg.rm_commonsig      = false;
cfg.est_threshold     = false;
cfg.eegsnip__ms       = [-10   70];
cfg.photomsnip__ms    = [-100 700];
cfg.eegsmooth__ms     = 3;
cfg.photomsmooth__ms  = 100;
cfg.d2rms.win__ms     = [17 32];
cfg.d2rms.win__ms     = [17 32];
cfg.d2rms.fitquantile = 0.75;
cfg.d2rms.threshfraction = 0.25;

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