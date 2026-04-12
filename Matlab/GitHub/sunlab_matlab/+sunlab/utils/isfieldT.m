function TF = isfieldT(S,FIELDNAMES)
%% isfieldT.m
% Drop-in for Matlab inbuilt isfield() to also work with Tables
%   TF = isfieldT(S,FIELDNAMES)

if isstruct(S)
  TF = isfield(S,FIELDNAMES);
elseif istable(S)
  TF = ismember(FIELDNAMES, S.Properties.VariableNames);
end

end

