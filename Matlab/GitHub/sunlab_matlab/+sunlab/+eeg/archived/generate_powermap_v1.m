function generate_powermap(blockpaths)

persistent lastdir;

%% Ask for data path
if isempty(lastdir)
  lastdir = '.';
end
if ~exist('blockpaths', 'var')
  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir);
  if isempty(blockpaths)
    disp('genPowerMap: Cancelled by user.');
    return;
  end
elseif ischar(blockpaths)
  blockpaths = {blockpaths};
end

%% Looad StepOpto file
for bb = 1:numel(blockpaths)
  genMap(blockpaths{bb});
end
  
  function genMap(blkpath)
    datadir = dir(fullfile(blkpath,'matlab_eeggo_*'));
    if isempty(datadir)
      error('No EEGGO folder found. StepOpto processing needs to be done first.');
    elseif numel(datadir) > 1
      error('Only expecting 1x EEGGO folder, but multiples were found.');
    end

    datfile = fullfile(blkpath,datadir.name,'power_step.mat');
    if ~exist(datfile,'file')
      error('No power_step MAT file found. StepOpto processing needs to be done first.');
    end

    stepdat = load(datfile);
    pmap.srcdat     = stepdat.cfg.blockname;
    blkname         = split(stepdat.cfg.blockname,'-');    
    pmap.lightsrc   = blkname{startsWith(blkname,'Lx')};
    pmap.drv        = blkname{startsWith(blkname,'Drv')};
    pmap.powrange   = stepdat.cfg.MaxPower__mA;
    if isfield(stepdat,'pulse__ms')
      pmap.pulsewidth = stepdat.pulse__ms;
    else
      val = inputdlg('Pulse width (ms):','Missing data.',1,{'5'});
      pmap.pulsewidth = str2double(val);
    end      
    mapfile = sprintf('PowerMap_%s-%s-%dmA-P%dms', pmap.lightsrc, pmap.drv, pmap.powrange, round(pmap.pulsewidth));

    %% Fit data

    pmap.drvV = stepdat.summary.power__V;
    pmap.PM01 = double(stepdat.summary.PM01_maxabs__V);
    pmap.PM01 = pmap.PM01 / max(pmap.PM01);

    % Fit model to data.
    [pmap.fit, pmap.gof] = fit(pmap.drvV, pmap.PM01, 'linearinterp');
    fig = figure;
    plot(0:0.1:10,pmap.fit(0:0.1:10),'LineWidth',1);
    hold on
    plot(pmap.drvV, pmap.PM01,'.');
    xlabel('Driver Voltage (V)');
    ylabel('PM01 (V)');
    title({pmap.srcdat,mapfile}, 'interpreter', 'none');

    
    %% Save map
    mappath  = mfilename('fullpath');
    mappath  = fullfile(fileparts(mappath),'powermaps');
    if ~exist(mappath,'dir')
      mkdir(mappath);
    end

    save(fullfile(mappath,mapfile),'-struct','pmap');
    fprintf('Map saved: "%s.mat"\n', mapfile);
    
    print(fig, fullfile(mappath,[mapfile,'.jpg']), '-djpeg');
  end

end