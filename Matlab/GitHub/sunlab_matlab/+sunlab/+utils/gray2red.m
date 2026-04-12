function gray2red(files)
% GRAY2RED.m
%   gray2red()
%   gray2red(files)
% UI to convert grayscale images to red.

% User file selection
if ~exist('files','var')
  files = uigetimagefile('MultiSelect',true);
  if isempty(files)
    disp('gray2red: Cancelled by user.');
    return;
  end
end

% Convert
for ff = 1:numel(files)
  disp(['Loading image "',files{ff},'" ...']);
  oimg = imread(files{ff});
  if size(oimg,3) == 1
    gimg = cat(3, oimg, zeros(size(oimg)), zeros(size(oimg)));
  else
    gimg = oimg;
    gimg(:,:,[2 3]) = 0;
  end
  
  [gfilepath, gfilename, ~] = fileparts(files{ff});
  gfile = fullfile(gfilepath,[gfilename,'_RED.jpg']);
  disp(['Saving image "',gfile,'" ...']);
  imwrite(gimg, gfile);
  
  disp(' ');
end

end