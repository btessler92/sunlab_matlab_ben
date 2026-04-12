function S2 = extractStructFields(S, FF)
% EXTRACTSTRUCtFIELDS.m
%   S2 = extractStructFields(S, fieldnames)
% Extract values from fieldnames in input struct S.

FF = intersect(FF, fieldnames(S), 'stable');

S2 = struct();
for ff = 1:numel(FF)
  S2.(FF{ff}) = S.(FF{ff});
end