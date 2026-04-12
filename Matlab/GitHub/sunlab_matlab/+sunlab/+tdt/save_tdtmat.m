function save_tdtmat(data_bank, savedir, save_edf)
%%   save_tdtmat(data_bank, savedir)

  if ~exist('save_edf','var')
    save_edf = false;
  end

  % Check for v7.3 flag
  w = whos('data_bank');
  saveV73 = w.bytes / 2^30 > 2;

  % save MAT
  matfile = fullfile(savedir,[data_bank.info.blockname,'.mat']);
  if saveV73
    disp(['Saving data to "',matfile,'" ...']);
    save(matfile,'-v7.3','-struct','data_bank');
  else
    disp(['Saving data to "',matfile,'" ...']);
    save(matfile,'-struct','data_bank');
  end    

  if save_edf
    % SaveEDF is taking too long to process epocs into annotations
    data_bank.epocs  = [];  

    % Re-arrange to put EEG first so that it's the first item when opening
    % LabChart
    Stores   = fieldnames(data_bank.streams);
    eegF = startsWith(Stores,'EEG');
    Stores   = [Stores(eegF); Stores(~eegF)];
    data_bank.streams = orderfields(data_bank.streams, Stores);

    edffile = fullfile(savedir,[data_bank.info.blockname,'.edf']);
    sunlab.tdt.tdtmat2edf(data_bank, edffile);
  end
end