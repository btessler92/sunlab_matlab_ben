function generate_powermap(blockpaths)

persistent lastdir;

VERSION = 'v2.0, 2021.6.17';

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
    pmap.powrange   = stepdat.cfg.expcfg.MaxPower__mA;
    mapfile = sprintf('PowerMap_%s-%s-%dmA-P%dms', pmap.lightsrc, pmap.drv, pmap.powrange);

    %% Fit data

    pmap.drv__V = stepdat.summary.power__V;
    tmask = stepdat.ts__ms > 0;
    pmap.ts__ms = stepdat.ts__ms(tmask);
    pmap.PM01 = double(stepdat.summary.mean_PM01_snip__V(:,tmask));
    pmap.PM01_ref2 = pmap.PM01(:,pmap.ts__ms >= 2 & pmap.ts__ms <= 3);
    pmap.PM01_ref2 = mean(pmap.PM01_ref2,2);    
    pmap.PM01 = pmap.PM01 / max(pmap.PM01_ref2);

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