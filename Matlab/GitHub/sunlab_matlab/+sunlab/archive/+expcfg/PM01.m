function cfg = cfg_pm01()

cfg.PROJECT    = 'Optogenetics Test Recording on PM01 photometer';
cfg.VERSION    = 'cfg_pm01(), v1.0, 2021.1.14';

cfg.README             = struct();
cfg.README.tdt         = 'For identifying TDT data';

% configuration for identifying TDT data
cfg.tdt.powermeter_stream  = 'PM01';
cfg.tdt.stim_wave          = 'Wav1';
cfg.tdt.stim_train         = 'Brst';
cfg.tdt.stim_pulse         = 'Pls_';

cfg.tdt.README = struct();
cfg.tdt.README.epocs.Cam1 = 'Camera 1 frame counter';
cfg.tdt.README.epocs.Cam2 = 'Camera 2 frame counter';
cfg.tdt.README.epocs.Pls_ = 'Stim pulse events';
cfg.tdt.README.epocs.Brst = 'Stim train events (each train have multiple pulses)';
cfg.tdt.README.streams.PM01 = 'Power meter recording';
cfg.tdt.README.streams.Wav1 = 'Stim pulse output';
cfg.tdt.README.streams.Raw1 = 'No valid recording';
cfg.tdt.README.streams.EEG1 = 'No valid recording';
cfg.tdt.README.streams.Beta = 'No valid recording';

% eeg.remove_stimartefact()
cfg.stimresp = struct();
cfg.stimresp.snipsamples__ms = 40;

end