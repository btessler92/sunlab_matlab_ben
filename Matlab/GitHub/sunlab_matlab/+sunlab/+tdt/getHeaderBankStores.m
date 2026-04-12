function stores = getHeaderBankStores(thead, bank)
%% Extract stores from TDT Header from specific recording bank
%   stores = getHeaderStreamStores(thead, bank)
% Extract stores from TDT Header 'thead' belonging to specified recording 
% 'bank' ('A','B','C','D') for ensemble mice recodings. 

COMMON_STORES = {'Wav1','Cam1','Cam2','PM01'};

bank = bank(1);
if ~any(bank(1) == 'ABCD')
  error(['Invalid bank ID: ', bank]);
end

% Filter by recording bank
allstores = fieldnames(thead.stores);
smask1 = ismember(allstores,COMMON_STORES);
smask2 = cellfun(@(x) isBank(x,bank), allstores);
stores = allstores(smask1 | smask2);

% Deal with 'Fi1r' 'Fi2r' 'Fi1i', 'Fi2i'
FIBPHO1 = {'Isb1','GCa1','RCa1', ...
           'Is1A','GC1A','RC1A', ...
           'IGa1','GCa1','IRa1','RCa1', ...
           'IG1A','IR1A'};
FIBPHO2 = {'Isb2','GCa2','RCa2', ...
           'Is2A','GC2A','RC2A', ...
           'IGa2','GCa2','IRa2','RCa2', ...
           'IG2A','IR2A'};
FIBOUT1 = {'Fi1i';'F11r'};
FIBOUT2 = {'Fi2i';'F12r'};
if any(ismember(stores,FIBPHO1))
  stores = [stores; FIBOUT1(ismember(FIBOUT1, allstores))];
end
if any(ismember(stores,FIBPHO2))
  stores = [stores; FIBOUT2(ismember(FIBOUT2, allstores))];
end

% % Put EEG at the front
% eegF   = cellfun(@(x) startsWith(x,'EEG'), stores);
% stores = [stores(eegF); stores(~eegF)];


  function yes = isBank(store, bank)
    banknum = char(bank - 'A' + '0' + 1);
    yes     = any(store(end) == [bank, banknum]);
  end

end