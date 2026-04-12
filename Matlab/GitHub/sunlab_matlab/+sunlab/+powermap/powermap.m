  function [adjpow,optoinfo] = powermap(optoinfo, pulse__ms, power__V)
  %%
  % adjpow = powermap(optoinfo)
  % [adjpow,optoinfo] = powermap(optoinfo, pulse__ms, power__V)
  %
  % optoinfo struct:
  %   LightSource
  %   DriverPort
  %   MaxPower__mA
  %   MeasuredPower__percent
  %   MeasuredPower__mW
  %   PowerMode
  %   PulsePeriod__ms
  %   PulseDutyCycle__percent
  
    POWERMAP = 'powermaps\PowerMap20210831';

%     optoinfo
%     pulse__ms
%     power__V
    
    % user intput
    adjpow = [];
    if isempty(optoinfo)      
      LIGHTSRC_FIELDS = {'LightSource','DriverPort','MaxPower__mA','MeasuredPower__percent','MeasuredPower__mW',...
        'PowerMode (Continuous/Pulsed)','PulsePeriod__ms','PulseDutyCycle__percent'};
      resp = inputdlg(LIGHTSRC_FIELDS,'Light source info',1,{'Lx465','1','1000','100','1.0','Pulsed','10','50'});
      if isempty(resp), return; end
      resp([2 3 4 5 7 8]) = cellfun(@str2double,resp([2 3 4 5 7 8]),'UniformOutput',false);
      optoinfo = cell2struct(resp,strtok(LIGHTSRC_FIELDS));
    end      

    mapfile = sprintf('PowerMap_%s-Drv%d-%dmA.mat', ...
      optoinfo.LightSource, optoinfo.DriverPort, optoinfo.MaxPower__mA);
    
    mappath = fullfile(fileparts(mfilename('fullpath')),POWERMAP);
    if exist(fullfile(mappath,mapfile),'file')
      fprintf('Loading "%s" ...\n', mapfile);
      pmap    = load(fullfile(mappath,mapfile));
      measuredV = optoinfo.MeasuredPower__percent/10;
      switch optoinfo.PowerMode
        case {'Pulsed'}
          powref  = pmap.pulse.fit(optoinfo.PulsePeriod__ms/2,measuredV);
          pow100  = 100 / optoinfo.PulseDutyCycle__percent / powref;          
        otherwise
          pow100  = 1 / pmap.contw.fit(measuredV);
      end
      [TT,VV] = meshgrid(double(pulse__ms), double(power__V));
      adjpow  = optoinfo.MeasuredPower__mW * pmap.pulse.fit(TT,VV) .* pow100;
      adjpow(adjpow < 0) = 0;

    else
      adjpow = NaN(size(power__V));
    end
    
  end