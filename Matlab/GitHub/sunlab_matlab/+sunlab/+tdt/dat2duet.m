function [datA, datB] = dat2duet(tdtdat)
%% DAT2DUET.m
%   [datA, datB] = dat2duet(tdtdat)
% Separate a tdtdat struct into two seprate structs for dual-animal
% recordings. Stores for animal 1 for suffixed by 'A' and for animal 2
% suffixed by 'B'. All other data are shared and duplicated.

datA = tdtdat;
datB = datA;

% Rename: attempt to reinterpret block name
[mouseA, blkB] = strtok(tdtdat.info.blockname,'-');
[mouseB, r] = strtok(blkB,'-');

datA.info.bank  = mouseA(end);
datB.info.bank  = mouseB(end);
datA.info.mouse = mouseA(1:end-1);
datB.info.mouse = mouseB(1:end-1);
datA.info.blockname = [mouseA, r];
datB.info.blockname = [mouseB, r];

processSubfield('epocs');
processSubfield('scalars');
processSubfield('snips');
processSubfield('streams');

  function processSubfield(subfield)
    
    if isempty(tdtdat.(subfield))
      return;
    end
    
    stores = fieldnames(tdtdat.(subfield));
    stores(ismember(stores,{'Wav1','Cam1','Cam2'})) = [];  
      % keep Wav1, Cam1, Cam2 in all banks
    
    sA = cellfun(@(x) isBank(x,datA.info.bank), stores);
    sB = cellfun(@(x) isBank(x,datB.info.bank), stores);
    
    datA.(subfield) = rmfield(datA.(subfield), stores(sB));
    datB.(subfield) = rmfield(datB.(subfield), stores(sA));    
    
  end

  function yes = isBank(store, bank)
    banknum = char(bank - 'A' + '0' + 1);
    yes     = store(end)   == bank     || ...
              store(end)   == banknum  || ...
              store(end-1) == banknum;
  end



end