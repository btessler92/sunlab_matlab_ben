function dat = dat2quartet1(tdtdat, bank)
%% dat2quartet1.m
%   dat = dat2quartet1(tdtdat, bank)
% Separate a tdtdat struct into two seprate structs for dual-animal
% recordings. Stores for animal 1 for suffixed by 'A' and for animal 2
% suffixed by 'B'. All other data are shared and duplicated.

dat = tdtdat;

if bank == tdtdat.info.blockname(4)
  dat.info.mouse = tdtdat.info.blockname(1:3);
elseif bank == tdtdat.info.blockname(8)
  dat.info.mouse = tdtdat.info.blockname(5:7);
elseif bank == tdtdat.info.blockname(12)
  dat.info.mouse = tdtdat.info.blockname(9:11);
elseif bank == tdtdat.info.blockname(16)
  dat.info.mouse = tdtdat.info.blockname(13:15);
else
  dat.info.mouse = [];
end
dat.info.bank  = bank;

% expdate = tdtdat.info.blockname(17:end);
[~,expdate] = strtok(tdtdat.info.blockname,'-');
dat.info.blockname = [dat.info.mouse, bank, expdate];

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
    sC = cellfun(@(x) isBank(x,'C'), stores);
    sD = cellfun(@(x) isBank(x,'D'), stores);
    
    switch bank
      case 'A'
        dat.(subfield) = rmfield(dat.(subfield), stores(sB|sC|sD));
      case 'B'
        dat.(subfield) = rmfield(dat.(subfield), stores(sA|sC|sD));
      case 'C'
        dat.(subfield) = rmfield(dat.(subfield), stores(sA|sB|sD));
      case 'D'
        dat.(subfield) = rmfield(dat.(subfield), stores(sA|sB|sC));
    end
    
  end

  function yes = isBank(store, bank)
    banknum = char(bank - 'A' + '0' + 1);
    yes     = store(end) == bank       || ...
              store(end)   == banknum  || ...
              store(end-1) == banknum;
  end


end