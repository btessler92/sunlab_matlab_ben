function dicomanon_zip(zipsrc, zipdest)
%%
%   dicomanon_zip(zipfile)
% Remove PatientBirthDate from DICOM files inside zipfile

% Unzip file
[fpath,fname,~] = fileparts(zipsrc);
zipfolder = fullfile(fpath,fname);
fprintf('Unzipping %s ...\n', zipsrc);
unzip(zipsrc, zipfolder);

% Process DICOM files
sunlab.fitbir.dicomanon(zipfolder);

% rezip folder
fprintf('Rezipping to %s ...\n', zipdest);
zip(zipdest, '*.*', zipfolder)

% removing unzip folder
rmdir(zipfolder,'s');


end