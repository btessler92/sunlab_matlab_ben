function [modestr, S] = getExpProtocol(mat)

  S = [];
  modestr = mat.info.Experiment;
  if ~isfield(mat,'epocs') || ~isfield(mat.epocs,'Brst') || ~isfield(mat.epocs,'Pls_')
    if contains(modestr,'SKA')
      modestr = 'SKA';
    elseif contains(modestr,'KA')
      if startsWith(mat.info.mouse,'SU')
        modestr = 'SU';
      else
        modestr = 'KA';
      end
    end
    return;
  elseif contains(modestr,{'StepOpto','StepPhOpto'})
    modestr = 'PowerStep';
    return;
  end

  S = struct();
  S.burststart  = round(mat.epocs.Brst.onset(1));
  S.nbursts     = numel(mat.epocs.Brst.offset);  % completed bursts
  S.burstdur    = mat.epocs.Brst.offset(1:numel(mat.epocs.Brst.onset)) - mat.epocs.Brst.onset;
  S.burstdur    = median(round(S.burstdur));
  S.burstperiod = median(round(diff(mat.epocs.Brst.onset)));
  S.pulsedur    = mat.epocs.Pls_.offset(1:numel(mat.epocs.Pls_.onset)) - mat.epocs.Pls_.onset;
  S.pulsedur    = median(round(1000*S.pulsedur));
  S.pulsefreq   = median(round(1./diff(mat.epocs.Pls_.onset)));

  if contains(modestr,{'Kindling'})
    modestr = sprintf('Kindling-F%d',S.pulsefreq);
  else
    modestr = sprintf('B%d_P%dF%d_I%d', ...
      S.burstdur, S.pulsedur, S.pulsefreq, S.burstperiod);
  end

  if endsWith(mat.info.Experiment,{'_DC'})
    modestr = [modestr,'_dc'];
  end
  
end