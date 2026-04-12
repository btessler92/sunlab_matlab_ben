function compare_dicom(srcfolder, destfolder, mode)
%%
%   compare_dicom(srcfolder, destfolder)
% Compares all DICOM files between source and destination folders

if ~exist('mode','var')
  mode = "";
end

%% Process folder for dcm files
dcmfiles_src  = dir(fullfile(srcfolder,'*.dcm'));
dcmfiles_dest = dir(fullfile(destfolder,'*.dcm'));

dcmfiles_src  = struct2table(dcmfiles_src);
dcmfiles_dest = struct2table(dcmfiles_dest);

dcmfiles = outerjoin(dcmfiles_src,dcmfiles_dest,'Keys',{'name'},'Type','Left','MergeKeys',true);
dcmfiles.folder_dcmfiles_src  = string(dcmfiles.folder_dcmfiles_src);
dcmfiles.folder_dcmfiles_dest = string(dcmfiles.folder_dcmfiles_dest);
dcmfiles.name = string(dcmfiles.name);

for ii = 1:height(dcmfiles)
  fname_src  = fullfile(dcmfiles.folder_dcmfiles_src(ii), dcmfiles.name(ii));
  fname_dest = fullfile(dcmfiles.folder_dcmfiles_dest(ii),dcmfiles.name(ii));
  sunlab.fitbir.compare_dicom1(fname_src, fname_dest, mode);
end


%% Process folder for zip files
zipfiles_src  = dir(fullfile(srcfolder,'*.zip'));
zipfiles_dest = dir(fullfile(destfolder,'*.zip'));

zipfiles_src  = struct2table(zipfiles_src);
zipfiles_dest = struct2table(zipfiles_dest);

zipfiles = outerjoin(zipfiles_src,zipfiles_dest,'Keys',{'name'},'Type','Left','MergeKeys',true);
zipfiles.folder_zipfiles_src  = string(zipfiles.folder_zipfiles_src);
zipfiles.folder_zipfiles_dest = string(zipfiles.folder_zipfiles_dest);
zipfiles.name = string(zipfiles.name);

for zz = 1:height(zipfiles)
  fname_src  = fullfile(zipfiles.folder_zipfiles_src(zz), zipfiles.name(zz));
  fname_dest = fullfile(zipfiles.folder_zipfiles_dest(zz),zipfiles.name(zz));

  if exist('tmpzip1','dir')
    rmdir('tmpzip1','s')
  end
  if exist('tmpzip2','dir')
    rmdir('tmpzip2','s')
  end  

  unzip(fname_src, 'tmpzip1');
  unzip(fname_dest,'tmpzip2');

  fprintf('Processing %s ...\n', fname_src);
  sunlab.fitbir.compare_dicom('tmpzip1', 'tmpzip2', mode);

  rmdir('tmpzip1','s')
  rmdir('tmpzip2','s')
end