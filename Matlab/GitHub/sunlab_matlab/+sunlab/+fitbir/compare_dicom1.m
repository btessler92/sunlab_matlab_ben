function compare_dicom1(src_dcm, dest_dcm, mode)
%%
%   compare_dicom1(src_dcm, dest_dcm)
% Compare PatientBirthDate and Image data content

if ~exist('mode','var')
  mode = "";
end

%% Load data
fprintf('Comparing %s ...\n', src_dcm);

info_src  = dicominfo(src_dcm);
img_src   = dicomread(src_dcm);
info_dest = dicominfo(dest_dcm);
img_dest  = dicomread(dest_dcm);

%% Compare
cmp_dob = isfield(info_src,'PatientBirthDate') && isfield(info_dest,'PatientBirthDate');
if cmp_dob
  cmp_dob = strcmp(info_src.PatientBirthDate,info_dest.PatientBirthDate);
end
cmp_img = all(size(img_src) == size(img_dest));
if cmp_img  
  dimg = img_src - img_dest;
  cmp_img = sum(abs(dimg(:))) == 0;
end

%% Print out
if string(mode) == "verbose" || cmp_dob
  fprintf('  (%d) PatientBirthDate: %s -> %s\n', cmp_dob, info_src.PatientBirthDate,info_dest.PatientBirthDate);
end

if string(mode) == "verbose" || ~cmp_img
  fprintf('  (%d) Image: %d -> %d\n', cmp_img, sum(img_src(:)) , sum(img_dest(:)));
end







