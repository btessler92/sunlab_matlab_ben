%% Remote extract TDT files
cd('D:\remote_extract_log')

%% 
batchfile = 'D:\Matlab\GitHub\sunlab_matlab\Scripts_RecordingUpload\update2ipsilon_template.ffs_batch';
outfile   = 'D:\update2ipsilon.ffs_batch';

blkdirs = sunlab.tdt.find_running_experiment('D:\RUData');

outxml = sunlab.set_freefilesync_batchfile_filter( ...
  batchfile, outfile, blkdirs);



logfile = sprintf('%s_remote_extract.log', datestr(now,30))
diary(logfile);
localfolder  = 'D:\RUData'
remotefolder = '\\isilon-1-asb-smb.ei.rutgers.edu\sunlab\RUData'
sunlab.remote_tdt_extract(localfolder, remotefolder)