function cfg = cfg_KA()

cfg.PROJECT    = 'KA Recording';
cfg.VERSION    = 'cfg_KA(), v3.0, 2021.3.26';

cfg.README             = struct();
cfg.README.tdt         = 'For identifying TDT data';
cfg.README.filt        = 'Configuration for fliter_eeg()';
cfg.README.band        = 'Configuration for bandpass_eeg()';
cfg.README.hfo.ripple  = 'Configuration for detect_HFO() ripples';
cfg.README.hfo.fastrip = 'Configuration for detect_HFO() fast ripples';
cfg.README.hfo.hist    = 'Configuration for count_HFO()';
cfg.README.power       = 'Configuration for compute_eegpower()';

% configuration for identifying TDT data
cfg.tdt.raweeg_stream      = 'Raw1';
cfg.tdt.filteredeeg_stream = 'EEG1';
cfg.tdt.ipsi_CA1_channel   = 1;

cfg.tdt.README = struct();
cfg.tdt.README.epocs.Cam1 = 'Camera 1 frame counter';
cfg.tdt.README.epocs.Cam2 = 'Camera 1 frame counter';
cfg.tdt.README.streams.Raw1 = 'Unfiltered EEG';
cfg.tdt.README.streams.EEG1 = 'EEG filter between 3 to 300 or 1000 Hz';
cfg.tdt.README.streams.Beta = 'EEG filtered in the Beta band';

% eeg.filter_eeg()
% cfg.filt               = struct();
% cfg.filt.highpass__hz  = 3;
% cfg.filt.lineF0__hz    = 60;
% cfg.filt.lineBw0__hz   = 0.4;
% cfg.filt.lineFiltOrder = 4;
% cfg.filt.lineHarmonics = 8;
% cfg.filt.compressSDthresh = 10;
% cfg.filt.compressRatio    = 1/10;
% cfg.filt.compressMinSD__V = 0.0002;
% cfg.filt.hampelwin__ms    = 0; %10;

% eeg.filter_eeg_v4()
cfg.filt                     = struct();
cfg.filt.highpass.cutoff__hz = 10;
cfg.filt.line.f0__hz         = 60;
cfg.filt.line.bw0__hz        = 0.4;
cfg.filt.line.harmonics      = 8;
cfg.filt.compress.sdthresh   = 10;
cfg.filt.compress.ratio      = 1/10;
cfg.filt.compress.minsd__V   = 0.00002;
cfg.filt.hampelwin__ms       = 0; %10;

% eeg.bandpass_eeg()
cfg.bands = struct();
% cfg.bands.band__hz.theta   = 8;
% cfg.bands.band__hz.beta    = [10  40];
cfg.bands.band__hz.ripple  = [80  200];
cfg.bands.band__hz.fastrip = [250 500];

% eeg.detect_HFO()
cfg.hfo = struct();
cfg.hfo.ripple = struct();
cfg.hfo.ripple.sdthresh     = 3;
cfg.hfo.ripple.minDist__ms  = 5;
cfg.hfo.ripple.maxDist__ms  = 12.5;
cfg.hfo.ripple.reftime__sec = [0 inf];
cfg.hfo.ripple.minCycles    = 4;

cfg.hfo.fastrip = struct();
cfg.hfo.fastrip.sdthresh     = 3;
cfg.hfo.fastrip.minDist__ms  = 2;
cfg.hfo.fastrip.maxDist__ms  = 4;
cfg.hfo.fastrip.reftime__sec = [0 inf];
cfg.hfo.fastrip.minCycles    = 4;

cfg.hfo.hist = struct();
cfg.hfo.hist.binsize__sec  = 0.5;
cfg.hfo.hist.binrange__sec = [0 6000];

cfg.power = struct();
cfg.power.window__sec   = 0.5;
cfg.power.normalized    = true;
cfg.power.hampelwin__ms = 0; %50;

end