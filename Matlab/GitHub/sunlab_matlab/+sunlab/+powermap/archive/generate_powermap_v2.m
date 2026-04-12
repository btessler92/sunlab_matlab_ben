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
  if ~contains(blockpaths{bb},'Pulse')
    warning('Expecting "Pulse-LxNNN-DrvX" block prefix: %s', blockpaths{bb});
    continue;
  end
  
  pmap = struct();
  broot = fileparts(blockpaths{bb});
  toks = split(blockpaths{bb},'-');
  calibpath = sprintf('Calib-%s-%s*',toks{2},toks{3});
  calibpath = dir(fullfile(broot,calibpath));
  if ~isempty(calibpath)
    if numel(calibpath) > 1
      expdate    = sunlab.tdt.getBlockDateTime({calibpath.name});
      [~,maxidx] = max(expdate);
      calibpath  = calibpath(maxidx);
    end
    pmap.calibpath = fullfile(calibpath.folder,calibpath.name);
    genCalib(pmap.calibpath);
  else
    pmap.calibpath = '';
  end
    
  genMap(blockpaths{bb});
end
  
  function genCalib(calibpath)
    fprintf('Processing %s ...\n', calibpath);
    
    datadir = dir(fullfile(calibpath,'matlab_eeggo_*'));
    if isempty(datadir)
      warning('No EEGGO folder found. StepOpto processing needs to be done first.');
      return;
    elseif numel(datadir) > 1
      warning('Only expecting 1x EEGGO folder, but multiples were found.');
      return;
    end

    datfile = fullfile(calibpath,datadir.name,'power_step.mat');
    if ~exist(datfile,'file')
      warning('No power_step MAT file found. StepOpto processing needs to be done first.');
      return;
    end
    
    stepdat = load(datfile);
    pmap.calibdat = stepdat.cfg.blockname;
    pmap.calibpow = stepdat.cfg.expcfg.MaxPower__mA;
    
    t2   = stepdat.ts__ms >= 2 & stepdat.ts__ms <= 3;
    tmax = stepdat.ts__ms >= stepdat.pulse__ms-100 & stepdat.ts__ms <= stepdat.pulse__ms;
    pmap.calib__ts  = stepdat.ts__ms;
    pmap.PM01_calib = stepdat.summary.mean_PM01_snip__V;
    pmap.calib_ref2 = mean(stepdat.summary.mean_PM01_snip__V(t2));
    pmap.calib_max  = mean(stepdat.summary.mean_PM01_snip__V(tmax));
    pmap.calib_adj  = double(pmap.calib_ref2) / double(pmap.calib_max);
    
  end

  function genMap(blkpath)
    fprintf('Processing %s ...\n', blkpath);
    
    datadir = dir(fullfile(blkpath,'matlab_eeggo_*'));
    if isempty(datadir)
      warning('No EEGGO folder found. StepOpto processing needs to be done first.');
      return;
    elseif numel(datadir) > 1
      warning('Only expecting 1x EEGGO folder, but multiples were found.');
      return;
    end

    datfile = fullfile(blkpath,datadir.name,'power_step.mat');
    if ~exist(datfile,'file')
      warning('No power_step MAT file found. StepOpto processing needs to be done first.');
      return;
    end

    stepdat = load(datfile);
    pmap.srcdat     = stepdat.cfg.blockname;
    blkname         = split(stepdat.cfg.blockname,'-');    
    pmap.lightsrc   = blkname{startsWith(blkname,'Lx')};
    pmap.drv        = blkname{startsWith(blkname,'Drv')};
    pmap.powrange   = stepdat.cfg.expcfg.MaxPower__mA;
    mapfile = sprintf('PowerMap_%s-%s-%dmA', pmap.lightsrc, pmap.drv, pmap.powrange);
    
    
    %% Fit data

    pmap.drv__V = stepdat.summary.power__V;
    tmask = stepdat.ts__ms > 0;
    pmap.ts__ms = stepdat.ts__ms(tmask);
    pmap.PM01 = double(stepdat.summary.mean_PM01_snip__V(:,tmask));
    pmap.PM01_ref2 = pmap.PM01(:,pmap.ts__ms >= 2 & pmap.ts__ms <= 3);
    pmap.PM01_ref2 = mean(pmap.PM01_ref2,2);    
    pmap.PM01 = double(pmap.PM01) / max(pmap.PM01_ref2);

    if ~isempty(pmap.calibpath)
      pmap.PM01 = pmap.PM01 * pmap.calib_adj;
    end
    
    % Fit model to data.
    [xData, yData, zData] = prepareSurfaceData(pmap.ts__ms, pmap.drv__V, pmap.PM01);
    [pmap.fit, pmap.gof] = fit( [xData, yData], zData, 'linearinterp');
    
    %% Plot results
    fig = figure;
    T = tiledlayout(2,2);
    title(T, {pmap.srcdat,mapfile}, 'interpreter', 'none');
    
    nexttile([2 1])
    plot(pmap.fit);
    xlabel('Time (ms)');
    ylabel('Driver Voltage (V)');
    zlabel('PM01 (V)');
    
    nexttile;
    ref2   = mean(pmap.PM01(:,pmap.ts__ms >= 2   & pmap.ts__ms <= 3),  2);
    ref5   = mean(pmap.PM01(:,pmap.ts__ms >= 5   & pmap.ts__ms <= 6),  2);
    ref10  = mean(pmap.PM01(:,pmap.ts__ms >= 10  & pmap.ts__ms <= 11), 2);
    ref100 = mean(pmap.PM01(:,pmap.ts__ms >= 100 & pmap.ts__ms <= 101),2);
    plot(pmap.drv__V, [ref2, ref5, ref10, ref100]);
    hold on
    vmask = diff(ceil(pmap.drv__V));
    vmask = vmask > 0;
    vmask(end+1) = true;
    plot(pmap.drv__V(vmask), [ref2(vmask), ref5(vmask), ref10(vmask), ref100(vmask)],'.');
    colororder(lines(4));
    ylabel('Power Output (normalized)');
    xlabel('Driver Voltage (V)');
    legend({'@ 2ms','@ 5ms','@ 10ms','@ 100ms'},...
      'Location','SouthEast','FontSize',6);

    nexttile;
    plot(pmap.calib__ts, pmap.PM01_calib/pmap.calib_max, 'LineWidth', 2);
    xlabel('Time (ms)');
    ylabel('Power Output (normalized)');
   
    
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