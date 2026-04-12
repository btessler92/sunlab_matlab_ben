function sb2convert(dbfile, outfile)

%% Convert ScoreBoard v1 to v2
%   sb2convert(dbfile)
% Retain latest from ScoreBoard2
% FIXME:
%   - add updated format for Seizure Table
%   - Set up FoxtailChs

% TEMPLATE = "SunLabExcelDb_template.xlsx";

SB1_FIELDS = ["SeizureType", "SzEndType", "OnsetChan", "RacineScore", "OnsetPatternStart__sec", "ParoxysmalStart__sec", "BehaviorStart__sec", "EndTime__sec", "SzNotes"];
SB1_TYPE   = ["text",        "text",      "value",     "value",       "timing",                 "timing",               "timing",             "timing",       "text"];
SB2_NAME   = ["SzOnsetType", "SzEndType", "OnsetChan", "RacineScore", "DivergentPoint__sec",    "ParoxysmalStart__sec", "BehaviorStart__sec", "EndTime__sec", "SzNote"];

if ~exist('outfile','var'), outfile = dbfile; end

%% Load database
fprintf('Converting ScoreBoard --> ScoreBoard2 ... ');

sb1  = readtable(dbfile,detectImportOptions(dbfile,'Sheet','ScoreBoard', 'TextType','string'),'UseExcel',false);
szdb = readtable(dbfile,detectImportOptions(dbfile,'Sheet','Seizures',   'TextType','string'),'UseExcel',false);

% try
%   sb2 = readtable(dbfile,detectImportOptions(dbfile,'Sheet','ScoreBoard2','TextType','string'),'UseExcel',false);
% catch
%   sb2 = readtable(TEMPLATE,detectImportOptions(TEMPLATE,'Sheet','ScoreBoard2','TextType','string'),'UseExcel',false);
% end


%% Reformat sb1
sb12 = cell(height(sb1),1);
for ii = 1:height(sb1)

  szid  = szdb.SeizureID == sb1.SeizureID(ii);
  if ~any(szid), continue; end
  
  newsb = table();
  
  % Score content
  newsb.ScoreType         = SB1_TYPE(:);
  newsb.ScoreName         = SB2_NAME(:);
  newsb.ScoreValue(:)     = 0;
  newsb.ScoreTime__sec(:) = 0;
  newsb.ScoreText(:)      = "-";
  
  type_text  = SB1_TYPE == "text";
  newsb.ScoreText(type_text)      = sb1{ii,SB1_FIELDS(type_text)}';

  type_value = SB1_TYPE == "value";
  newsb.ScoreValue(type_value)    = sb1{ii,SB1_FIELDS(type_value)}';

  type_time  = SB1_TYPE == "timing";
  newsb.ScoreTime__sec(type_time) = sb1{ii,SB1_FIELDS(type_time)}';

  % Common fields
  newsb.SeizureID(:)      = sb1.SeizureID(ii);
  newsb.UserID(:)         = sb1.Tag(ii);
  newsb.ModifiedDate(:)   = sb1.ModifiedDate(ii);
    
  % _DBTABLE
  scorer = sb1.Tag(ii) == szdb.Scorer(szid);
  newsb.DBTABLE(:) = scorer;
    
  sb12{ii} = newsb;
end
sb12 = cat(1, sb12{:});

%% Tidy up and save
  
% Remove empty fields
mask1 = sb12.ScoreName == "SzOnsetType" & (ismember(sb12.ScoreText, ["string","-","","<empty>","Unclassified"]) | ismissing(sb12.ScoreText));
mask2 = sb12.ScoreName == "SzEndType"   & (ismember(sb12.ScoreText, ["string","-","","<empty>","Unclassified"]) | ismissing(sb12.ScoreText));
mask3 = sb12.ScoreName == "SzNotes"     & (ismember(sb12.ScoreText, ["string","-","","<empty>"])                | ismissing(sb12.ScoreText));
mask4 = sb12.ScoreName == "OnsetChan"   & sb12.ScoreValue == 0;

sb12(mask1 | mask2 | mask3 | mask4, :) = [];

% Save sb12
fprintf('Saving to "%s"\n', outfile);
if ~strcmp(dbfile, outfile)
  copyfile(dbfile, outfile);
end
writetable(sb12, outfile, 'Sheet', 'ScoreBoard2', "WriteMode", "overwritesheet", "UseExcel", true);


end

