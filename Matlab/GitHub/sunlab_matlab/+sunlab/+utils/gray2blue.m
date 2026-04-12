function gray2blue(files)
% GRAY2BLUE.m
%   gray2blue()
%   gray2blue(files)
% UI to convert grayscale images to blue.

% User file selection
if ~exist('files','var')
  files = uigetimagefile('MultiSelect',true);
  if isempty(files)
    disp('gray2blue: Cancelled by user.');
    return;
  end
end

% Convert
for ff = 1:numel(files)
  disp(['Loading image "',files{ff},'" ...']);
  oimg = imread(files{ff});
  if size(oimg,3) == 1
    gimg = cat(3, zeros(size(oimg)), zeros(size(oimg)), oimg);
  else
    gimg = oimg;
    gimg(:,:,[1 2]) = 0;
  end
  
  [gfilepath, gfilename, ~] = fileparts(files{ff});
  gfile = fullfile(gfilepath,[gfilename,'_BLUE.jpg']);
  disp(['Saving image "',gfile,'" ...']);
  imwrite(gimg, gfile);
  
  disp(' ');
end

end