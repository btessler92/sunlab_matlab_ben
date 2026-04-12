function yes = isblankstr(str)
%   yes = isblankstr(str)
% Test to see if str is empty, missing or "".

yes = isempty(str) || ismissing(str) || str == "";
