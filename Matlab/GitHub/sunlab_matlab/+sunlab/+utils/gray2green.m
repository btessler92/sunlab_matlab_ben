function gray2green(files)
% GRAY2GREEN.m
%   gray2green()
%   gray2green(files)
% UI to convert grayscale images to green.

% User file selection
if ~exist('files','var')
  files = uigetimagefile('MultiSelect',true);
  if isempty(files)
    disp('gray2green: Cancelled by user.');
    return;
  end
end

% Convert
for ff = 1:numel(files)
  disp(['Loading image "',files{ff},'" ...']);
  oimg = imread(files{ff});
  if size(oimg,3) == 1
    gimg = cat(3, zeros(size(oimg)), oimg, zeros(size(oimg)));
  else
    gimg = oimg;
    gimg(:,:,[1 3]) = 0;
  end
  
  [gfilepath, gfilename, ~] = fileparts(files{ff});
  gfile = fullfile(gfilepath,[gfilename,'_GREEN.jpg']);
  disp(['Saving image "',gfile,'" ...']);
  imwrite(gimg, gfile);
  
  disp(' ');
end

end