function generate_powermap_v3(blockpaths)

persistent lastdir;

VERSION = 'v3.4, 2024.8.29';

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
  cwpath = sprintf('ContW-%s-%s*',toks{2},toks{3});
  cwpath = dir(fullfile(broot,cwpath));
  if ~isempty(cwpath)
    if numel(cwpath) > 1
      expdate    = sunlab.tdt.getBlockDateTime({cwpath.name});
      [~,maxidx] = max(expdate);
      cwpath  = cwpath(maxidx);
    end
    pmap.contwpath = fullfile(cwpath.folder,cwpath.name);
    genContW(pmap.contwpath);
  else
    pmap.contwpath = '';
  end
    
  genMap(blockpaths{bb});
end
  
  function genContW(cwpath)
    fprintf('Processing %s ...\n', cwpath);
    
    datadir = dir(fullfile(cwpath,'matlab_eeggo_*'));
    if isempty(datadir)
      runPowerStep(blkpath, 'No EEGGO folder found. Running PowerStep first ...');
      datadir = dir(fullfile(blkpath,'matlab_eeggo_*'));

    elseif numel(datadir) > 1
      warning('Only expecting 1x EEGGO folder, but multiples were found.');
      return;
    end

    datfile = fullfile(cwpath,datadir.name,'power_step.mat');
    if ~exist(datfile,'file')
      runPowerStep(blkpath, 'No power_step MAT file found. Running PowerStep first ...');
    end
    
    stepdat = load(datfile);
    pmap.contw.dat = stepdat.cfg.blockname;
    pmap.contw.pow = stepdat.cfg.expcfg.MaxPower__mA * stepdat.summary.power__V/10;
    pmap.contw.drv__V = stepdat.summary.power__V;
    
    t2   = stepdat.ts__ms.PM01 >= 2 & stepdat.ts__ms.PM01 <= 3;
    tmax = stepdat.ts__ms.PM01 >= stepdat.pulse__ms-100 & stepdat.ts__ms.PM01 <= stepdat.pulse__ms;
    pmap.contw.ts__ms = stepdat.ts__ms.PM01;
    pmap.contw.PM01   = stepdat.summary.mean_PM01_snip__V;
    pmap.contw.ref2   = mean(stepdat.summary.mean_PM01_snip__V(:,t2),2);
    pmap.contw.end100 = double(mean(stepdat.summary.mean_PM01_snip__V(:,tmax),2));
    pmap.contw.adj    = pmap.contw.end100(end);
    pmap.contw.PM01n  = pmap.contw.PM01 / pmap.contw.adj;
    xx = [0; pmap.contw.drv__V];
    yy = [0; pmap.contw.end100 / pmap.contw.adj];
    [pmap.contw.fit,  pmap.contw.gof] = fit(xx, yy, 'cubicinterp');
  end

  function genMap(blkpath)
    fprintf('Processing %s ...\n', blkpath);
    
    datadir = dir(fullfile(blkpath,'matlab_eeggo_*'));
    if isempty(datadir)
      runPowerStep(blkpath, 'No EEGGO folder found. Running PowerStep first ...');
      datadir = dir(fullfile(blkpath,'matlab_eeggo_*'));

    elseif numel(datadir) > 1
      warning('Only expecting 1x EEGGO folder, but multiples were found.');
      return;
    end

    datfile = fullfile(blkpath,datadir.name,'power_step.mat');
    if ~exist(datfile,'file')
      runPowerStep(blkpath, 'No power_step MAT file found. Running PowerStep first ...');
    end

    stepdat = load(datfile);
    pmap.srcdat     = stepdat.cfg.blockname;
    blkname         = split(stepdat.cfg.blockname,'-');    
    pmap.lightsrc   = blkname{startsWith(blkname,{'Lx','Dx','Lg','M'})};
    pmap.drv        = blkname{startsWith(blkname,'Drv')};
    pmap.powrange   = stepdat.cfg.expcfg.MaxPower__mA;
    mapfile = sprintf('PowerMap_%s-%s-%dmA', pmap.lightsrc, pmap.drv, pmap.powrange);
    
    
    %% Fit data

    pmap.pulse.drv__V = stepdat.summary.power__V;
    tmask = stepdat.ts__ms.PM01 > 0;
    pmap.pulse.ts__ms = stepdat.ts__ms.PM01(tmask);
    pmap.pulse.PM01   = double(stepdat.summary.mean_PM01_snip__V(:,tmask));
    % Adjust time axis to the start of PM01 response
    sdPM01 = std(pmap.pulse.PM01,[],1);
    [~,maxi] = max(diff(sdPM01));
    [~,mini] = min(diff(sdPM01));
    pmap.pulse.ts__ms = pmap.pulse.ts__ms - pmap.pulse.ts__ms(maxi);

    % Normalized power curve
    if ~isempty(pmap.contwpath)
      pmap.pulse.PM01n = pmap.pulse.PM01 / mean(pmap.contw.adj);
    else
      pmap.pulse.PM01n = pmap.pulse.PM01 / max(pmap.pulse.PM01(:));
    end    
    
    pmap.pulse.PM01n(:,1:maxi) = 0;    
    pmap.pulse.PM01n(:,(mini+1):end) = 0;
    
    % Cumulative normalized power curve
    pmap.pulse.PM01nc = cumsum(pmap.pulse.PM01n,2);
    idx = 1:numel(pmap.pulse.ts__ms);
    idx = idx - maxi;
    pmap.pulse.PM01nc = pmap.pulse.PM01nc ./ idx;
    pmap.pulse.PM01nc(:,1:maxi) = 0;    
    pmap.pulse.PM01nc(:,(mini+1):end) = 0;
        
    % Fit model to data.
    [xData, yData, zData] = prepareSurfaceData(pmap.pulse.ts__ms, pmap.pulse.drv__V, pmap.pulse.PM01nc);
    [pmap.pulse.fit, pmap.pulse.gof] = fit( [xData, yData], zData, 'linearinterp');
    
    
    %% Plot results
    fig = figure;
    T = tiledlayout(2,2);
    title(T, {pmap.srcdat,mapfile}, 'interpreter', 'none');
    
    nexttile([2 1])
    plot(pmap.pulse.fit);
    xlabel('Time (ms)');
    ylabel('Driver Voltage (V)');
    zlabel('normalized PM01 (V)');
    
    nexttile;
    ref1   = mean(pmap.pulse.PM01nc(:,pmap.pulse.ts__ms >= 0   & pmap.pulse.ts__ms <= 1),   2);
    ref5   = mean(pmap.pulse.PM01nc(:,pmap.pulse.ts__ms >= 4   & pmap.pulse.ts__ms <= 5),   2);
    ref10  = mean(pmap.pulse.PM01nc(:,pmap.pulse.ts__ms >= 9   & pmap.pulse.ts__ms <= 10),  2);
    ref100 = mean(pmap.pulse.PM01nc(:,pmap.pulse.ts__ms >= 99  & pmap.pulse.ts__ms <= 100), 2);
    hold on
    plot(pmap.pulse.drv__V, [ref1, ref5, ref10, ref100]);
    if isfield(pmap,'contw')
      xx = 0:.1:max(pmap.contw.drv__V(end));
      plot(xx, pmap.contw.fit(xx), '-');
    end
    vmask = diff(ceil(pmap.pulse.drv__V));
    vmask = vmask > 0;
    vmask(end+1) = true;
    plot(pmap.pulse.drv__V(vmask), [ref1(vmask), ref5(vmask), ref10(vmask), ref100(vmask)],'.');
    if isfield(pmap,'contw')
      plot(pmap.contw.drv__V, pmap.contw.end100/pmap.contw.adj, '.');
    end
    ylabel('Power Output (normalized)');
    xlabel('Driver Voltage (V)');
    if isfield(pmap,'contw')
      colororder(gca, lines(5));
      legend({'@ 1ms','@ 5ms','@ 10ms','@ 100ms', 'Continuous'},...
        'Location','SouthEast','FontSize',6);
    else
      colororder(gca, lines(4));
      legend({'@ 1ms','@ 5ms','@ 10ms','@ 100ms'},...
        'Location','SouthEast','FontSize',6);
    end

    if isfield(pmap,'contw')   
      nexttile;
      plot(pmap.contw.ts__ms, pmap.contw.PM01n, 'LineWidth', 2);
      colororder(gca, copper(size(pmap.contw.PM01n,1)));
      xlabel('Time (ms)');
      ylabel('Power Output (normalized)');
    end
    
    %% Save map
    mappath  = mfilename('fullpath');
    mappath  = fullfile(fileparts(mappath),'powermaps','PowerMap20210831');
    if ~exist(mappath,'dir')
      mkdir(mappath);
    end

    save(fullfile(mappath,mapfile),'-struct','pmap');
    fprintf('Map saved: "%s.mat"\n', mapfile);
    
    print(fig, fullfile(mappath,[mapfile,'.jpg']), '-djpeg');
  end


  function runPowerStep(blkpath, warnmsg)

    % Look for TDT mat file
    [~,matname] = fileparts(blkpath);
    matfile     = fullfile(blkpath,[matname,'.mat']);
    if ~exist(matfile,'file')
      warning('TDT MAT file not found. Attempt to extract ...');
    end

    % Run Powerstep
    warning(warnmsg);      
    sunlab.eeggo.PowerStep(matfile);

  end

end