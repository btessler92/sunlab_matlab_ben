function cfg = cfg_ca1_chr2()

cfg.PROJECT    = 'CA1 Glut ChR2 Optogenetics Recording';
cfg.VERSION    = 'cfg_ca1_chr2(), v4.6, 2021.2.16';

cfg.README             = struct();
cfg.README.tdt         = 'For identifying TDT data';
cfg.README.rmstimresp  = 'Configuration for remove_stimartefact()';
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
cfg.tdt.stim_wave          = 'Wav1';
cfg.tdt.stim_train         = 'Brst';
cfg.tdt.stim_pulse         = 'Pls_';
cfg.tdt.stim_on__sec       = 1800;
cfg.tdt.stim_on__sec       = 1800 + 1800;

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

% FIXME: call respective functions to gain default cfg and README??

% eeg.cleanline()
cfg.cleanline.smoothtau      = 100;
cfg.cleanline.psig           = 0.01;
cfg.cleanline.line__hz       = 60 * (1:8);
cfg.cleanline.fscanbw__hz    = 5;
cfg.cleanline.movingwin__sec = 2.4 * [1 1/3];
cfg.cleanline.fftpad         = 2;
cfg.cleanline.iter           = 5;
cfg.cleanline.stimoffset__ms = 6;

% eeg.remove_stimartefact()
cfg.rmstimresp = struct();
cfg.rmstimresp.snipsamples__ms = 60;
cfg.rmstimresp.idxoffset__ms   = -2;
cfg.rmstimresp.tukeywinR   = 0.2;
cfg.rmstimresp.dpthresh    = 1.5;
cfg.rmstimresp.psig        = 1e-6;
cfg.rmstimresp.Fthresh     = 2;
cfg.rmstimresp.Fscale      = 1/4;
% cfg.rmstimresp.smoothout_3052hz = 0.33;

% eeg.filter_eeg()
cfg.filt               = struct();
cfg.filt.highpass__hz  = 3;
% cfg.filt.lineF0__hz    = 60;
% cfg.filt.lineBw0__hz   = 0.4;
% cfg.filt.lineFiltOrder = 4;
% cfg.filt.lineHarmonics = 0;
cfg.filt.compressSDthresh = 10;
cfg.filt.compressRatio    = 1/10;
cfg.filt.compressMinSD__V = 0.0002;
cfg.filt.hampelwin__ms    = 0; %10;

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
cfg.hfo.ripple.reftime__sec = [0 cfg.tdt.stim_on__sec];
cfg.hfo.ripple.minCycles    = 4;

cfg.hfo.fastrip = struct();
cfg.hfo.fastrip.sdthresh     = 3;
cfg.hfo.fastrip.minDist__ms  = 2;
cfg.hfo.fastrip.maxDist__ms  = 4;
cfg.hfo.fastrip.reftime__sec = [0 cfg.tdt.stim_on__sec];
cfg.hfo.fastrip.minCycles    = 4;

cfg.hfo.hist = struct();
cfg.hfo.hist.binsize__sec  = 0.5;
cfg.hfo.hist.binrange__sec = [0 6000];

% cfg.power = struct();
% cfg.power.window__sec   = 0.5;
% cfg.power.normalized    = true;
% cfg.power.hampelwin__ms = 0; %50;

end