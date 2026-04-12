function S = copyStruct(S, S2, FF)
% COPYSTRUCT.m
%   S = copyStruct(S, S2)
% Copy and overwrite values from all fields of S2 to S.%
%
%   S = copyStruct(S, S2, fieldnames)
% Copy and overwrite values from specified fieldnames of S2 to S.

if exist('FF','var')
  FF = intersect(FF, fieldnames(S2), 'stable');
else
  FF = fieldnames(S2);
end

if istable(S)   % Hack for a table input
  for ff = 1:numel(FF)
    if isnumeric(S2.(FF{ff}))
      S.(FF{ff}) = S2.(FF{ff});
    else
      S.(FF{ff}){1} = S2.(FF{ff});
    end
  end  
else
  for ff = 1:numel(FF)
    S.(FF{ff}) = S2.(FF{ff});
  end  
end