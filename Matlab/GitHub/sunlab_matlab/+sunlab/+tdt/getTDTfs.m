function [fs, n] = getTDTfs(fs)
%% getTDTfs.m
%   fs = getTDTfs(fs)
% Obtain the actual fs from TDT systems from the estimate.

F50k = 1/0.00002048;
n    = round(F50k / fs);
fs   = F50k / n;
