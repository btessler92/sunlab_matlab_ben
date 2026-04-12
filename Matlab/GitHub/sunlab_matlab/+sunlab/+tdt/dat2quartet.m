function [datA, datB, datC, datD] = dat2quartet(tdtdat)
%% DAT2DUET.m
%   [datA, datB, datC, datD] = dat2quartet(tdtdat)
% Separate a tdtdat struct into two seprate structs for dual-animal
% recordings. Stores for animal 1 for suffixed by 'A' and for animal 2
% suffixed by 'B'. All other data are shared and duplicated.

datA = tdtdat;
datB = datA;
datC = datA;
datD = datA;

% Rename: attempt to reinterpret block name
mouseA = tdtdat.info.blockname(1:4);
mouseB = tdtdat.info.blockname(5:8);
mouseC = tdtdat.info.blockname(9:12);
mouseD = tdtdat.info.blockname(13:16);

datA.info.bank  = mouseA(end);
datB.info.bank  = mouseB(end);
datC.info.bank  = mouseC(end);
datD.info.bank  = mouseD(end);

datA.info.mouse = mouseA(1:end-1);
datB.info.mouse = mouseB(1:end-1);
datC.info.mouse = mouseC(1:end-1);
datD.info.mouse = mouseD(1:end-1);

expdate = tdtdat.info.blockname(17:end);
datA.info.blockname = [mouseA, expdate];
datB.info.blockname = [mouseB, expdate];
datC.info.blockname = [mouseC, expdate];
datD.info.blockname = [mouseD, expdate];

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
    sC = cellfun(@(x) isBank(x,datC.info.bank), stores);
    sD = cellfun(@(x) isBank(x,datD.info.bank), stores);
    
    datA.(subfield) = rmfield(datA.(subfield), stores(sB|sC|sD));
    datB.(subfield) = rmfield(datB.(subfield), stores(sA|sC|sD));    
    datC.(subfield) = rmfield(datC.(subfield), stores(sA|sB|sD));
    datD.(subfield) = rmfield(datD.(subfield), stores(sA|sB|sC));    
    
  end

  function yes = isBank(store, bank)
    banknum = char(bank - 'A' + '0' + 1);
    yes     = store(end) == bank       || ...
              store(end)   == banknum  || ...
              store(end-1) == banknum;
  end


end