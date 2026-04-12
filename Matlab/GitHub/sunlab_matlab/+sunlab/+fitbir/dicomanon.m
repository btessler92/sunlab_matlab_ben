function dicomanon(folder)
%%
%   dicomanon()
% Removes PatientBirthDate from meta for all DCM and ZIP files from UI
% selected folder.
%
%   dicomanon(folder)
% Removes PatientBirthDate from meta for all DCM and ZIP files in folder.

  if ~exist('folder','var')
    folder = uigetdir('.','Select DICOM folder');
    if folder(1) == 0, return; end
  end
  
  %% Process folder for dcm files
  dcmfiles = dir(fullfile(folder,'*.dcm'));
  for ii = 1:numel(dcmfiles)
    fname = fullfile(dcmfiles(ii).folder,dcmfiles(ii).name);
    fprintf('Processing %s ...\n', fname);
    sunlab.fitbir.dicomanon1(fname, fname);
  end
  
  
  %% Process folder for zip files
  zipfiles = dir(fullfile(folder,'*.zip'));
  for zz = 1:numel(zipfiles)
    zname = fullfile(zipfiles(zz).folder,zipfiles(zz).name);
    sunlab.fitbir.dicomanon_zip(zname, zname);
  end


end


