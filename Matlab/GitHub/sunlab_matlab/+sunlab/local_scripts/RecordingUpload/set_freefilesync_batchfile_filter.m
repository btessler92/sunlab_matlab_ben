function outxml = set_freefilesync_batchfile_filter(batchfile, outfile, filtdirs)

  % Load batchfile
  batchxml = readstruct(batchfile,'FileType','xml');
  
  % Identify dirs to add to filter
  rootdir  = batchxml.FolderPairs.Pair.Left;
  dirmask  = startsWith(filtdirs,rootdir);
  filtds_  = filtdirs(dirmask);
  filtds_  = string(extractAfter(filtds_,rootdir)) + "\";

  % Add filters to xml struct
  batchxml.Filter.Exclude.Item = ...
    [batchxml.Filter.Exclude.Item, filtds_(:)'];
  outxml = batchxml;
  
  % Write to file
  warning off
  writestruct(outxml, outfile, ...
    'FileType','xml','StructNodeName','FreeFileSync');
  warning on
end