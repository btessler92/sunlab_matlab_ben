function info = dicomanon1(source, dest)
%%
%   info = dicomanon(source, dest)
% Removes PatientBirthDate from meta.

info  = dicominfo(source);
image = dicomread(source);

% Remove birthdate
info.PatientBirthDate = '';
dicomwrite(image,dest,info, 'WritePrivate', true, 'CreateMode', 'copy');

end


