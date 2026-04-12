%% Remote extract TDT files
%  Save a local copy outside +sunlab to customize content to the local PC

cd('D:\upload_recordings_log')
logfile = sprintf('%s_upload_recordings.log', datestr(now,30));
diary(logfile);

localfolder  = 'D:\RUData'
remotefolder = '\\isilon-1-asb-smb.ei.rutgers.edu\sunlab\RUData'
templatefile = 'D:\Matlab\GitHub\sunlab_matlab\+sunlab\local_scripts\RecordingUpload\update2ipsilon.ffs_batch';
ffsfile      = 'D:\update2ipsilon.ffs_batch';

%% Configure FreeFileSync
%  Ignoring any running experiments from backup
blkdirs = find_running_experiment('D:\RUData');
outxml  = set_freefilesync_batchfile_filter(templatefile, ffsfile, blkdirs);

%% Run FreeFileSync
system(['"C:\Program Files\FreeFileSync\FreeFileSync.exe" "',ffsfile,'"']);

%% Extract TDT files
remote_tdt_extract(localfolder, remotefolder)