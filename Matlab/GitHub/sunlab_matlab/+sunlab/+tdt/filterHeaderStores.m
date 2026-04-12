function [keepstores, extrastores] = filterHeaderStores(thead, bank, experiment)
%% Extract stores from TDT Header from specific recording bank
%   filtstores = filterHeaderStores(thead, bank)
% Filter stores from TDT Header 'thead' belonging to specified recording 
% 'bank' ('A','B','C','D') for ensemble mice recodings. 

VERSION = 'v1.3, 2023.12.4';

COMMON_STORES = {'Wav1','Cam1','Cam2','Stp1','PM01'};
FIBPHO1 = {'Isb1','GCa1','RCa1', ...
           'Is1A','GC1A','RC1A', ...
           'IGa1','GCa1','IRa1','RCa1', ...
           'IG1A','IR1A'};
FIBPHO2 = {'Isb2','GCa2','RCa2', ...
           'Is2A','GC2A','RC2A', ...
           'IGa2','GCa2','IRa2','RCa2', ...
           'IG2A','IR2A'};
FIBOUT1 = {'Fi1i';'Fi1r'};
FIBOUT2 = {'Fi2i';'Fi2r'};

bank = bank(1);
if ~any(bank(1) == 'ABCD')
  error(['Invalid bank ID: ', bank]);
end

% Filter by recording bank
% allstores = fieldnames(thead.stores);
allstores = structfun(@(x) x.name, thead.stores, 'UniformOutput', false);
allstores = struct2cell(allstores);

smask0 = ~endsWith(allstores, {'1','2','3','4','A','B','C','D','Fi1r','Fi1i','Fi2r','Fi2i'});
smask1 = ismember(allstores,COMMON_STORES);
smask2 = cellfun(@(x) isBank(x,bank), allstores);

% Experiment specific modifieds
if exist('experiment','var')
  if contains(experiment,["_solo_plus2","_solo_plus1"])
    if bank == 'A'       % add FIBPHO2
      smask2 = smask2 | ismember(allstores,FIBPHO2);    
    elseif bank == 'B'   % remove FIBPHO2
      smask2(ismember(allstores,FIBPHO2)) = false;
    end
  end
end

% Deal with 'Fi1r' 'Fi2r' 'Fi1i', 'Fi2i'
smask3  = false(size(smask2));
stores2 = allstores(smask2);
if any(ismember(stores2,FIBPHO1))
  smask3 = smask3 | ismember(allstores, FIBOUT1);
end
if any(ismember(stores2,FIBPHO2))
  smask3 = smask3 | ismember(allstores, FIBOUT2);
end

extrastores  = allstores(~(smask0 | smask1 | smask2 | smask3));
keepstores   = setdiff(allstores, extrastores);

  function yes = isBank(store, bank)
    banknum = char(bank - 'A' + '0' + 1);
    yes     = any(store(end) == [bank, banknum]);
  end

end