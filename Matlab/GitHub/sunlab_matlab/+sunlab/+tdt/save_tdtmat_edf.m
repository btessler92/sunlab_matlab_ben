function save_tdtmat_edf(tdtmat, cfg_)
%% Export TDT mat data to EDF
%   save_tdtmat_edf(tdtmat, savedir)
%   save_tdtmat_edf(tdtmat, savedir, cfg)

  cfg = struct();
  cfg.recname          = [];
  cfg.savedir          = [];
  cfg.export_raweeg    = false;
  cfg.export_filteeg   = true;
  cfg.export_demodphtm = true;
  cfg.export_rawphtm   = false;
  cfg.export_allother  = true;
  if exist('cfg_','var')
    FF = fieldnames(cfg_);
    for ff = 1:numel(FF), cfg.(FF{ff}) = cfg_.(FF{ff}); end
  end

  if ischar(tdtmat) || isstring(tdtmat)
    matfile = tdtmat;
    tdtmat  = load(matfile);
    [cfg.savedir, cfg.recname] = fileparts(matfile);
  else
    cfg.recname = tdtmat.info.blockname;

  end

  %% Organize content
  
  % SaveEDF is taking too long to process epocs into annotations
  tdtmat.epocs  = [];  

  StreamStores  = struct();
  StreamStores.all        = fieldnames(tdtmat.streams);
  StreamStores.raweeg     = StreamStores.all(startsWith(StreamStores.all,'Raw'));
  StreamStores.filteeg    = StreamStores.all(startsWith(StreamStores.all,'EEG'));
  StreamStores.rawphtm    = StreamStores.all(startsWith(StreamStores.all,'Fi'));
  StreamStores.demodphtm  = StreamStores.all(startsWith(StreamStores.all,{'iG','iR','GCa','RCa'}));
  StreamStores.other      = setdiff(StreamStores.all, [StreamStores.raweeg; StreamStores.filteeg; StreamStores.rawphtm; StreamStores.demodphtm]);

  RemoveStores = {};
  if ~cfg.export_raweeg
    RemoveStores = [RemoveStores; StreamStores.raweeg];
  end
  if ~cfg.export_filteeg
    RemoveStores = [RemoveStores; StreamStores.filteeg];
  end
  if ~cfg.export_rawphtm
    RemoveStores = [RemoveStores; StreamStores.rawphtm];
  end
  if ~cfg.export_demodphtm
    RemoveStores = [RemoveStores; StreamStores.demodphtm];
  end
  if ~cfg.export_allother
    RemoveStores = [RemoveStores; StreamStores.other];
  end  
  tdtmat.streams = rmfield(tdtmat.streams, RemoveStores);

  % Re-arrange to put EEG first so that it's the first item when opening LabChart
  Stores   = fieldnames(tdtmat.streams);
  eegF     = startsWith(Stores,'EEG');
  Stores   = [Stores(eegF); Stores(~eegF)];
  tdtmat.streams = orderfields(tdtmat.streams, Stores);
  
  % Get any deferred extraction data
  tdtmat = sunlab.tdt.getstreamdata(tdtmat, Stores);
  

  %% Save organized tdt mat
  edffile = fullfile(cfg.savedir,[cfg.recname,'.edf']);
  sunlab.tdt.tdtmat2edf(tdtmat, edffile);
  
end