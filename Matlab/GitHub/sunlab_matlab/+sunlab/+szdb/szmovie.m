function szmovie(szid, dataroot)

if nargin < 2
  dataroot = '.';
  if nargin < 1
    szid = '';
  end
  [fname, dataroot] = uigetfile('*.mat', 'Seizure File', fullfile(dataroot,[szid,'.mat']));
  if fname(1) == 0
    disp('Cancelled by user');
    return;
  end
  [~,szid] = fileparts(fname);
end

%%
szcam = dir(fullfile(dataroot,[szid,'_Cam*.mp4']));
if isempty(szcam)
  disp('No camera file found.');
  return;
end

if numel(szcam) > 1
  [ch, ok] = listdlg('ListString',{szcam.name},...
    'SelectionMode','single','Name','Camera Files','ListSize',[320,60]);
  if ~ok
    disp('Cancelled by user')
    return;
  end
  szcam = szcam(ch);
end
szdat = load(fullfile(dataroot,szid));

% load tscam
if ~isfield(szcam,'TSCam1')
  subfile = fullfile(dataroot,[szid,'_Cam1.sub']);
  if exist(subfile,'file')
    fid  = fopen(subfile, 'r');
    dat = textscan(fid,'{%d}{%d}%f');
    szdat.TSCam1 = dat{3};
  end
end

if ~isfield(szcam,'TSCam2')
  subfile = fullfile(dataroot,[szid,'_Cam2.sub']);
  if exist(subfile,'file')
    fid  = fopen(subfile, 'r');
    dat = textscan(fid,'{%d}{%d}%f');
    szdat.TSCam2 = dat{3};
  end
end

try
  if contains(szcam.name,'Cam1')
    szcamTS = szdat.TSCam1;
  else
    szcamTS = szdat.TSCam2;
  end
  
%   % Check for missing frames
%   diffTS = diff(szcamTS);
%   framerate = 1 / meidan(diffTS);
%   diffTS = round(diffTS *framerate);
%   find(diffTS) > 1
  
catch 
  disp('Video frame timestamp not available.');
  return;
end

disp('Loading video file ...');
matlab.video.read.UseHardwareAcceleration('off')
szvid = VideoReader(fullfile(dataroot,szcam.name));
szframes = read(szvid);


%%

has_pulse  = isfield(szdat,'Pulse');

cmap.lines  = lines(7);
cmap.raw    = [0.9 0.9 0.9];
cmap.eeg    = cmap.lines(1,:);
cmap.rmstim = [0.2 0 0.6];
cmap.burst  = [1 0.5 0];
cmap.pulse  = [0.7 0 0.7];
cmap.beta   = cmap.lines(2,:);
cmap.theta  = cmap.lines(4,:);
cmap.ripp   = cmap.lines(3,:);
cmap.frip   = cmap.lines(6,:);
spWin   = round(szdat.EEGfs__hz/3);
spFFT   = 2^ceil(log2(spWin));
spWinOv = round(spWin * 7/8);

twin   = [-1 2]/4;
tt     = szdat.EEG_timestamp;
if has_pulse
  tt    = tt - szdat.Pulse.onset(1);
  camTS = szcamTS - szdat.Pulse.onset(1);
end
yl    = quantile(abs(1e6*szdat.EEG.EEG_filt),0.9999);
yl    = yl * [-1 1];

szlim  = [-5 szdat.EndTime__sec - szdat.Pulse.onset(1) + 5];
szmask = tt >= szlim(1) & tt <= szlim(2);

currT = camTS(1);
xl    = currT + twin;
tmask = tt > xl(1) & tt < xl(2);
t1    = tt(1);    

fig = figure('Color','w');
tiledlayout(6,2,'TileSpacing','none');

nexttile(1,[4 1]);
L.vid = image(szframes(:,:,:,1));
axis equal tight off;
title(szid,'interpreter','none','FontSize',14);

ax0 = nexttile(4,[2,1]);
hold on
%   plot(tt(tmask), 1e6*szdat.EEG.EEG_raw(tmask), 'Color',cmap.raw);
  L.cT0  = plot([currT currT], [nan nan], 'r-');
  L.eeg = plot(tt(tmask), 1e6*szdat.EEG.EEG_filt(tmask),'Color',cmap.eeg);
  if has_pulse
    L.stim = plot(nan, nan, '.', 'Color', cmap.pulse, 'MarkerSize',20);
  end
hold off
% set(get(gca,'XAxis'),'Visible','off');
set(get(gca,'YAxis'),'Visible','off');
ylim(yl);
xlim(xl);
L.cT0.YData = ylim;
set(gca,'Clipping','off');


ax1 = nexttile(9,[1,2]);
hold on
%   plot(tt(tmask), 1e6*szdat.EEG.EEG_raw(tmask), 'Color',cmap.raw);
  plot(tt(szmask), 1e6*szdat.EEG.EEG_filt(szmask),'Color',cmap.eeg);
  if has_pulse
    pp = szdat.Pulse.onset  - szdat.Pulse.onset(1);
    plot(pp, zeros(size(pp)), '.', 'Color', cmap.pulse, 'MarkerSize',10);
  end
  L.cT1  = plot([currT currT], [nan nan], 'r-', 'LineWidth', 2);
hold off
set(gca,'XTickLabel',[]);
set(get(gca,'XAxis'),'Visible','off');
ylabel('EEG (uV)');
L.ts = title(sprintf('t = %.1fs',currT),'FontSize',14);
ylim(yl);
L.cT1.YData = ylim;
set(gca,'Clipping','off');

ax2 = nexttile(11,[1 2]);
[~,F,T,P] = spectrogram(double(szdat.EEG.EEG_filt),spWin,spWinOv,spFFT,szdat.EEGfs__hz,'yaxis');
P = 10*log10(P+eps);
imagesc(T+t1, F, P);
hold on
L.cT2 = plot([currT currT], [0 1000], 'k-', 'LineWidth', 2);
hold off
axis xy
colormap(hot);
box off
ylim([0 200]);
xlabel('Time (s)');
ylabel('Frequency (Hz)');

linkaxes([ax1 ax2],'x');
xlim(szlim);

disp('Resize figure and press any key to continue ...')
pause;

% TODO: Add ability to crop, brightness, contrast adj



%%
% 10 seconds before stim to 10 seconds after end of seizure

vidout = VideoWriter(fullfile(dataroot,[szid,'_vidout']),'MPEG-4');
vidout.FrameRate = szvid.FrameRate;
open(vidout);

% vidout = vision.VideoFileWriter(fullfile(dataroot,[szid,'.avi']), ...
%   'FileFormat', 'AVI', ...
%   'FrameRate', szvid.FrameRate, ...
%   'AudioInputPort', true);

audio_samples = round(1/szvid.FrameRate * szdat.EEGfs__hz);

if has_pulse
  bon   = szdat.Burst.onset  - szdat.Pulse.onset(1);
  boff  = szdat.Burst.offset - szdat.Pulse.onset(1);
  pp    = szdat.Pulse.onset  - szdat.Pulse.onset(1);
else
  bon   = nan;
  boff  = nan;
  pp    = nan;  
end

Frange = camTS >= szlim(1) & camTS <= szlim(2);
Frange = find(Frange);

for ff = 1:numel(Frange)
  currT = camTS(Frange(ff));
  xl    = currT + twin;
  tmask = tt >= xl(1) & tt < xl(2);
  [~,astart] = min(abs(tt - currT));
  arange = astart + (1:audio_samples) - 1;
  
  camF = szframes(:,:,:,Frange(ff));
  if any(currT >= bon & currT <= boff)
    camF(end-9:end,:,2) = 0;
    L.ts.Color = [0.5 0 0.5];
  else
    L.ts.Color = [0 0 0];
  end
  L.vid.CData = camF;
  
  L.cT0.XData  = [currT currT];
  L.cT1.XData  = [currT currT];
  L.cT2.XData  = [currT currT];
   
  L.eeg.XData = tt(tmask);
  L.eeg.YData = 1e6*szdat.EEG.EEG_filt(tmask);  

  pmask = pp > xl(1) & pp < xl(2);
  if isempty(pp(pmask))
    L.stim.XData = nan;
  else
    L.stim.XData = pp(pmask);
    L.stim.YData = zeros(1,sum(pmask));
  end
  
  L.ts.String = sprintf('t = %.1fs',currT);
  
  xlim(ax0,xl);
  
  currFrame = getframe(fig);
  writeVideo(vidout,currFrame);  
%   vidout(currFrame.cdata, int16(1e9*szdat.EEG.EEG_filt(arange)));
%   pause(1/szvid.FrameRate);
  
end

close(vidout);
% release(vidout);

fprintf('Movie saved to "%s".\n', fullfile(dataroot, vidout.Filename));

end