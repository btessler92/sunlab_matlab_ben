function dt = getBlockDateTime(blkname)
% dt = getBlockDateTime(blkname)
  if ~iscell(blkname)
    blkname = {blkname};
  end
  dt = datetime(zeros(size(blkname)),'ConvertFrom','datenum');
  for bb = 1:numel(blkname)
    toks = split(blkname{bb},'-');
    dt(bb) = datetime([toks{end-1},'-',toks{end}], ...
      'InputFormat', 'yyMMdd-HHmmss');
  end
end