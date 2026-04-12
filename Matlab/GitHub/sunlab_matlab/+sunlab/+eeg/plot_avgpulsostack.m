function plot_avgpulsostack(files, cfg)
%% Plot pulsogram averages produced by plot_pulsostack
%   plot_avgpulsostack()
%   plot_avgpulsostack(files)
% If no files are supplied, a dialog opens for file selection

if ~exist('cfg','var'),             cfg = struct();              end
if ~isfield(cfg,'plot_all'),        cfg.plot_all        = true;  end
if ~isfield(cfg,'plot_by_mouse'),   cfg.plot_by_mouse   = false; end
if ~isfield(cfg,'plot_by_channel'), cfg.plot_by_channel = false; end
if ~isfield(cfg,'plot_abs'),        cfg.plot_abs        = false; end
if ~isfield(cfg,'axis'),            cfg.axis            = [];    end
if ~isfield(cfg,'yoffset'),         cfg.yoffset         = 0;    end


if ~exist('files','var') || isempty(files)
  [filename, pathname] = uigetfile('*.mat', 'Select PulsoStack files','MultiSelect', 'on');
  if ~iscell(filename) && filename(1) == 0, return; end
  files = fullfile(pathname,filename);
end
files = string(files);


%% Load data
seglabels   = [];
segtimes    = [];
xt          = cell(1,numel(files));
yt          = cell(1,numel(files));
pcamean     = cell(1,numel(files));
channel_map = cell(1,numel(files));
nSz         = zeros(1,numel(files));
for ff = 1:numel(files)
  fprintf('Loading "%s" ...\n', files(ff));

  psdat = load(files(ff));

  if ff == 1
    segtimes  = psdat.cfg.NEW_SEGTIME;
    seglabels = psdat.cfg.SEG_LABELS;
  else
    % check consistency
    if numel(segtimes) ~= numel(psdat.cfg.NEW_SEGTIME) || ~all(segtimes==psdat.cfg.NEW_SEGTIME) || ...
       numel(seglabels) ~= numel(psdat.cfg.SEG_LABELS) || ~all(strcmp(seglabels,psdat.cfg.SEG_LABELS))
      segtimes
      psdat.cfg.NEW_SEGTIME
      seglabels
      psdat.cfg.SEG_LABELS
      error('Incompatible stacking mode.');
    end
  end

  xt{ff}          = psdat.xx;
  yt{ff}          = psdat.yy - cfg.yoffset;
  pcamean{ff}     = psdat.pcamean;
  channel_map{ff} = psdat.channel_map;
  nSz(ff)         = height(psdat.channel_map);
end

%% Merge data

% Merge channel maps
chnames = cellfun(@(x) x.Properties.VariableNames(2:end), channel_map, 'UniformOutput', false);
chnames = unique(cat(2,chnames{:}),'stable');

% Format channel map and pcameans
for mm = 1:numel(channel_map)
  extrach = setdiff(chnames,channel_map{mm}.Properties.VariableNames(2:end));
  channel_map{mm}{:,extrach} = 0;
  [~,chorder] = ismember(chnames,channel_map{mm}.Properties.VariableNames(2:end));
  channel_map{mm} = channel_map{mm}(:,[1 chorder+1]);
  
  pcamean{mm} = cat(1, pcamean{mm}, nan(numel(extrach),size(pcamean{mm},2),size(pcamean{mm},3)));
  pcamean{mm} = pcamean{mm}(chorder,:,:);
end

channel_map = cat(1,channel_map{:});
chlabels    = channel_map.Properties.VariableNames(2:end);

[~,filenames] = fileparts(files);


%% Plot all mice
if isempty(cfg.axis)
  cfg.axis = [segtimes([1 end-1]) 0 80];
end

if cfg.plot_all

  fig = SubaxisGrid(numel(files),numel(chlabels),'SpacingVert',0.01,'SpacingHoriz',0.01);
  fig.figtitle('Average Pulso');
  
  for mm = 1:numel(files)
  
    ymask = yt{mm} >= cfg.axis(3) & yt{mm} <= cfg.axis(4);
    cxlim = xt{mm} >= segtimes(2) & xt{mm} <= segtimes(end-1);
            
    for cc = 1:numel(chlabels)

      pcdat = pcamean{mm}(cc,ymask,:);
      if cfg.plot_abs
        pcdat = abs(pcdat);
        cdat  = pcdat(:,:,cxlim);
        cl    = [0 quantile(abs(cdat(:)),0.95)*2];
      else
        cdat  = pcdat(:,:,cxlim);
        cl    = quantile(abs(cdat(:)),0.95) * [-2 2];
      end
      cl(isnan(cl)) = 0;
      cl = cl + [-eps eps];
      
      fig.subaxis(mm,cc);
      imagesc(xt{mm}, yt{mm}(ymask), squeeze(pcdat), cl);
      xline(segtimes,'-','Color','k');
      axis xy
      axis(cfg.axis);
      colormap(gca,inferno)
      if cc ~= 1
        set(gca,'YTickLabel',[]);
      else
        ylabel({filenames(mm),sprintf('(sz=%d)',nSz(mm)),' '},'FontWeight','bold','interpreter','none')
      end
      if mm == 1
        title(chlabels{cc});      
      end
      if mm ~= numel(files)
        set(gca,'XTick',segtimes(2:end),'XTickLabel',[]);
      else
        set(gca,'XTick',segtimes(2:end),'XTickLabel',seglabels(2:end));
      end
  
    end
  
  end
  linkaxes(fig.hAx);
end

%% Plot mouse by mouse

if cfg.plot_by_mouse
  
  % Find ipsi-contra channel pairs and plot them first
  ipsi_ch     = chlabels(startsWith(chlabels,'i'));
  contra_ch   = cellfun(@(x) ['c',x(2:end)], ipsi_ch, 'UniformOutput', false);
  contra_mask = ismember(contra_ch, chlabels);
  ipsicontra  = [ipsi_ch(contra_mask); contra_ch(contra_mask)];
  ipsicontra  = ipsicontra(:)';
  ipsicontra  = union(ipsicontra,chlabels,'stable');
  [~,chorder] = ismember(ipsicontra, chlabels);

  for midx = 1:numel(files)

    ymask = yt{midx} >= cfg.axis(3) & yt{midx} <= cfg.axis(4);
    cxlim = xt{midx} >= segtimes(2) & xt{midx} <= segtimes(end-1);
    
    pcdat = pcamean{midx}(:,ymask,:);
    if cfg.plot_abs
      pcdat = abs(pcdat);
      cdat  = pcdat(:,:,cxlim);
      cl    = [0 quantile(abs(cdat(:)),0.95)*2];
    else
      cdat  = pcdat(:,:,cxlim);
      cl    = quantile(abs(cdat(:)),0.95) * [-2 2];
    end
    cl(isnan(cl)) = 0;
    cl     = cl + [-eps eps];
    
    figure;
    T = tiledlayout(2,ceil(numel(chlabels)/2),"TileSpacing","compact","TileIndexing","columnmajor");
    title(T, sprintf('%s: Average Pulso (sz=%d)', filenames(midx), nSz(midx)),'interpreter','none'); 
    
    ax = handle(0);
    for cc = 1:numel(chlabels)
      ax(end+1) = nexttile;
      imagesc(xt{midx}, yt{midx}(ymask), squeeze(pcdat(chorder(cc),:,:)), cl);
      xline(segtimes,'-','Color','k');
      set(gca,'XTick',segtimes(2:end),'XTickLabel',seglabels(2:end));
      axis xy
      axis(cfg.axis);
      colormap(gca,inferno)
      title({' ',chlabels{chorder(cc)}});
      if cc > 2
        set(gca,'YTickLabel',[]);
      end
    end
    linkaxes(ax)
  
  end

end


%% Plot channel by channel

if cfg.plot_by_channel

  for cc = 1:numel(chlabels)
  
    figure;
    T = tiledlayout("flow","TileSpacing","compact","TileIndexing","rowmajor");
    title(T, sprintf('%s Average Pulso (n=%d)', chlabels{cc}, numel(files))); 
    
    for midx = 1:numel(files)
      
      ymask = yt{midx} >= cfg.axis(3) & yt{midx} <= cfg.axis(4);
      cxlim = xt{midx} >= segtimes(2) & xt{midx} <= segtimes(end-1);
      
      pcdat = pcamean{midx}(cc,ymask,:);
      if cfg.plot_abs
        pcdat = abs(pcdat);
        cdat  = pcdat(:,:,cxlim);
        cl    = [0 quantile(abs(cdat(:)),0.95)*2];
      else
        cdat  = pcdat(:,:,cxlim);
        cl    = quantile(abs(cdat(:)),0.95) * [-2 2];
      end
      cl(isnan(cl)) = 0;
      cl     = cl + [-eps eps];
    
      ax = handle(0);
      ax(end+1) = nexttile;
      imagesc(xt{midx}, yt{midx}(ymask), squeeze(pcdat), cl);
      xline(segtimes,'-','Color','k');
      set(gca,'XTick',segtimes(2:end),'XTickLabel',seglabels(2:end));
      axis xy
      axis(cfg.axis);
      colormap(gca,inferno)
      title({filenames(midx),sprintf('(sz=%d)',nSz(midx))},'interpreter','none');
      if mod(cc,4) ~= 1
        set(gca,'YTickLabel',[]);
      end
    end
  
  end

end
