function S2 = extractStruct(S, FF)
% EXTRACTSTRUCT.m
%   S2 = extractStruct(S,fieldnames)
% Copy and overwrite values from specified fieldnames of S to S2.

if exist('FF','var')
  FF = intersect(FF, fieldnames(S), 'stable');
else
  FF = fieldnames(S);
end

S2 = struct();
for ff = 1:numel(FF)
  S2.(FF{ff}) = S.(FF{ff});
end  
