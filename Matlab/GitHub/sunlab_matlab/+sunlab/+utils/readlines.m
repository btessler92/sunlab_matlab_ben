function lines = readlines(filename)
%READLINES reads the lines of a text file as a cellstr array
% lines = readlines(filename)

lines  = {};
fileID = fopen(filename,'r');
if fileID
  while 1
    newline = fgetl(fileID);
    if newline == -1
      break;
    end
    lines{end+1} = newline;
  end
end
lines = lines(:);
fclose(fileID);
