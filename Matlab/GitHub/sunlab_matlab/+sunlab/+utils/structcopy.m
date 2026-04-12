function dst = structcopy(src, dst)
%% STRUCTCOPY
%   dst = structcopy(src, dst)
% Copy content of src struct to dst struct. Override first level fields only.

FF = fieldnames(src);
for ff = 1:numel(FF)
  dst.(FF{ff}) = src.(FF{ff});
end