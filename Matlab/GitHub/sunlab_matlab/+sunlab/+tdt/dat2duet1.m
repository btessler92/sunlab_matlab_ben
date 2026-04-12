function dat = dat2duet1(tdtdat, bank)
%% DAT2DUET.m
%   dat = dat2duet1(tdtdat, bank)
% Separate a tdtdat struct into two seprate structs for dual-animal
% recordings. Stores for animal 1 for suffixed by 'A' and for animal 2
% suffixed by 'B'. All other data are shared and duplicated.

dat = tdtdat;

% Rename: attempt to reinterpret block name
[mouse1, blkB] = strtok(tdtdat.info.blockname,'-');
[mouse2, r] = strtok(blkB,'-');

if mouse1(end) == bank
  dat.info.mouse = mouse1(1:end-1);
elseif mouse2(end) == bank
  dat.info.mouse = mouse2(1:end-1);
else
  dat.info.mouse = [];
end
dat.info.bank      = bank;
dat.info.blockname = [dat.info.mouse, bank, r];

% datA.info.bank  = mouse1(end);
% datB.info.bank  = mouse2(end);
% datA.info.mouse = mouse1(1:end-1);
% datB.info.mouse = mouse2(1:end-1);
% datA.info.blockname = [mouse1, r];
% datB.info.blockname = [mouse2, r];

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
    
    sA = cellfun(@(x) isBank(x,'A'), stores);
    sB = cellfun(@(x) isBank(x,'B'), stores);
    

    switch bank
      case 'A'
        dat.(subfield) = rmfield(dat.(subfield), stores(sB));
      case 'B'
        dat.(subfield) = rmfield(dat.(subfield), stores(sA));
    end
        
%     datA.(subfield) = rmfield(datA.(subfield), stores(sB));
%     datB.(subfield) = rmfield(datB.(subfield), stores(sA));    
    
  end

  function yes = isBank(store, bank)
    banknum = char(bank - 'A' + '0' + 1);
    yes     = store(end)   == bank     || ...
              store(end)   == banknum  || ...
              store(end-1) == banknum;
  end



end