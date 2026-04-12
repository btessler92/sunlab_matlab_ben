%% Detect running TDT block and exclude from FreeFileSync backup
batchfile = 'D:\Matlab\GitHub\sunlab_matlab\Scripts_RecordingUpload\update2ipsilon_template.ffs_batch';
outfile   = 'D:\update2ipsilon.ffs_batch';

blkdirs = sunlab.tdt.find_running_experiment('D:\RUData');

outxml = sunlab.set_freefilesync_batchfile_filter( ...
  batchfile, outfile, blkdirs);