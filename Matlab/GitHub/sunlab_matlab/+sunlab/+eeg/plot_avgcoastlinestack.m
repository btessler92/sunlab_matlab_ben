function plot_avgcoastlinestack(files, cfg)
%% Plot coastline averages produced by plot_coastlinestack
%   plot_avgcoastlinestack()
%   plot_avgcoastlinestack(files)
% If no files are supplied, a dialog opens for file selection

if ~exist('cfg','var'),             cfg = struct();                 end
if ~isfield(cfg,'plot_all'),        cfg.plot_all        = true;     end
if ~isfield(cfg,'plot_by_mouse'),   cfg.plot_by_mouse   = false;    end
if ~isfield(cfg,'plot_by_channel'), cfg.plot_by_channel = false;    end
if ~isfield(cfg,'trange'),          cfg.trange          = [0 750];  end

if ~exist('files','var') || isempty(files)
  [filename, pathname] = uigetfile('*.mat', 'Select CoastlineStack files','MultiSelect', 'on');
  if ~iscell(filename) && filename(1) == 0, return; end
  files = fullfile(pathname,filename);
end
files = string(files);


%% Load data
seglabels   = [];
segtimes    = [];
xt          = [];
tdiv        = [];
measure     = [];
tdiv_mean   = cell(1,numel(files));
tdiv_sd     = cell(1,numel(files));
channel_map = cell(1,numel(files));
nSz         = zeros(1,numel(files));
for ff = 1:numel(files)
  fprintf('Loading "%s" ...\n', files(ff));

  csdat = load(files(ff));

  if ff == 1
    segtimes  = csdat.cfg.NEW_SEGTIME;
    seglabels = csdat.cfg.SEG_LABELS;
    tdiv      = csdat.cfg.divtime__ms;
    xt        = csdat.xx;
    measure   = csdat.cfg.method;
  else
    % check consistency
    if numel(segtimes) ~= numel(csdat.cfg.NEW_SEGTIME) || ~all(segtimes==csdat.cfg.NEW_SEGTIME) || ...
       numel(seglabels) ~= numel(csdat.cfg.SEG_LABELS) || ~all(strcmp(seglabels,csdat.cfg.SEG_LABELS))
      segtimes
      csdat.cfg.NEW_SEGTIME
      seglabels
      csdat.cfg.SEG_LABELS
      error('Incompatible stacking mode.');

    elseif numel(xt) ~= numel(csdat.xx) || ~all(xt==csdat.xx)
      error('Incompatible timestamps.');

    elseif numel(tdiv) ~= numel(csdat.cfg.divtime__ms) || ~all(tdiv==csdat.cfg.divtime__ms)
      tdiv
      csdat.cfg.divtime__ms
      error('Incompatible time divisions.');

    elseif measure ~= csdat.cfg.method
      measure
      csdat.cfg.method
      error('Incompatible measurement method.');
      
    end

  end

  channel_map{ff} = csdat.channel_map;
  nSz(ff)         = height(csdat.channel_map);
  tdiv_mean(1:numel(csdat.tdiv_mean),ff) = csdat.tdiv_mean;
  tdiv_sd  (1:numel(csdat.tdiv_sd),ff)   = csdat.tdiv_sd;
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
  
  for ii = 1:size(tdiv_mean,1)
    
    tdiv_mean{ii,mm} = cat(1, tdiv_mean{ii,mm}, nan(numel(extrach),size(tdiv_mean{ii,mm},2),size(tdiv_mean{ii,mm},3)));
    tdiv_mean{ii,mm} = tdiv_mean{ii,mm}(chorder,:,:);

    tdiv_sd{ii,mm} = cat(1, tdiv_sd{ii,mm}, nan(numel(extrach),size(tdiv_sd{ii,mm},2),size(tdiv_sd{ii,mm},3)));
    tdiv_sd{ii,mm} = tdiv_sd{ii,mm}(chorder,:,:);
    
  end
end

channel_map = cat(1,channel_map{:});
chlabels    = channel_map.Properties.VariableNames(2:end);

[~,filenames] = fileparts(files);

%% SVD Estimate of the mean and SD

xpre    = xt  < 0;
nTDiv   = size(tdiv_mean,1);
mpulso  = cell(nTDiv, 1);    
sdpulso = cell(nTDiv, 1);  
for ii = 1:nTDiv

  % SVD mean and SD
  tdiv_mean_  = cat(3,tdiv_mean{ii,:});
  mpulso{ii}  = nan(size(tdiv_mean_,1), numel(xt));    
  sdpulso{ii} = nan(size(tdiv_mean_,1), numel(xt));    
  for cc = 1:size(tdiv_mean_,1)
    
    dat = squeeze(tdiv_mean_(cc,:,:));

    if isvector(dat)
      mpulso{ii}(cc,:)  = dat;
      sdpulso{ii}(cc,:) = nan(size(dat));

    else
      [svdU,svdS,svdV] = svd(dat,"econ");
      mpulso{ii}(cc,:) = svdU(:,1) * svdS(1) * mean(svdV(:,1));

      resid = dat - svdU(:,1) * svdS(1) * svdV(:,1)';
      sdpulso{ii}(cc,:) = std(resid,[],2);
    end
  end

  % smoothed
  if any(xpre)
    mpulso {ii}(:,xpre)  = smoothdata(mpulso {ii}(:,xpre), 2, 'movmean',15);
    sdpulso{ii}(:,xpre)  = smoothdata(sdpulso{ii}(:,xpre), 2, 'movmean',15);
  end
  if any(~xpre)
    mpulso {ii}(:,~xpre) = smoothdata(mpulso {ii}(:,~xpre), 2, 'movmean',15);
    sdpulso{ii}(:,~xpre) = smoothdata(sdpulso{ii}(:,~xpre), 2, 'movmean',15);
  end
  
end




%% Plot all mice average

switch measure
  case "power"
    offset  = 1.0;    
    % nanmark = -4;

  case "peak-to-peak"
    offset  = 20;
    % nanmark = -100;
  
  %case "coastline"
  otherwise
    offset  = 0.5;
    % nanmark = -2;   
end  

cmap  = tab20(20);
xmask = xt >= cfg.trange(1) & xt < cfg.trange(2);
nChan = numel(chlabels);

if cfg.plot_all

  tdiv_mean_ = cat(3,tdiv_mean{:});
  tdiv_mean_ = tdiv_mean_(:,xmask,:);
  SCALER     = 0.5 / rms(tdiv_mean_(:));
  
  fig = figure;
  T = tiledlayout(1,size(tdiv_mean,1));
  title(T,sprintf('Average %s (groups=%d)', upper(measure), numel(files)));
  
  ax = handle(0);
  for ii = 1:nTDiv
  
    xtm    = xt(xmask);
    ax(ii) = nexttile();
    hold on

    % Shaded SD
    for cc = nChan:-1:1
      patch_m  = SCALER*mpulso{ii}(cc,xmask);
      patch_sd = SCALER*sdpulso{ii}(cc,xmask);
      patch_cp = [patch_m, fliplr(patch_m)] + [patch_sd, -fliplr(patch_sd)] + cc;
      patch_xt = [xtm, fliplr(xtm)];
      patch(patch_xt, patch_cp, cmap(cc,:),'FaceAlpha',0.3, 'EdgeColor', 'none');      
    end
    
    % Average coastline
    for cc = nChan:-1:1
      mpulso_ = SCALER*mpulso{ii}(cc,xmask);
      xpre  = xtm <= 0;
      xpost = xtm > 0;
      plot(xtm(xpre),  mpulso_(:,xpre)  + cc, 'Color',cmap(cc,:));      
      plot(xtm(xpost), mpulso_(:,xpost) + cc, 'Color',cmap(cc,:), 'LineWidth',3);      
    end
    hold off

    xline(segtimes,':','Color',[0.5 0.5 0.5]);
    set(gca,'XTick',segtimes,'XTickLabel',seglabels,'YTick', 1:nChan, 'YTickLabel', chlabels, 'YGrid', 'on');
    title(sprintf('%.fms <= y < %.fms', tdiv(ii), tdiv(ii+1)));
    xlim(cfg.trange);

    if ii == 1
      ylabel('dB');
      hold on
      lh = plot(1:numel(files),nan(numel(files)),'k.');
      lgstr = arrayfun(@(x,y) sprintf('%s (sz=%d)',x,y), filenames, nSz, 'UniformOutput', false);
      legend(lh, lgstr, 'Location','NorthWestOutside', 'interpreter', 'none');
      hold off
    end
    
  end

  linkaxes(ax)

end

%% Plot mouse by mouse (single figure)

if cfg.plot_by_mouse
  

  fig = figure;
  T = tiledlayout(size(tdiv_mean,1),size(tdiv_mean,2),'tileindexing','columnmajor','tilespacing','compact');
  title(T,sprintf('Average %s (groups=%d)',upper(measure), numel(files)));
  
  ch_offset = offset * (1:nChan)';  
  ax = handle(0);  
  for ff = 1:numel(files)
  
    for ii = 1:nTDiv
    

      cpulso = tdiv_mean{ii,ff};     
      % smoothed
      xpre = xt < 0;
      if any(xpre)
        cpulso(:,xpre)  = smoothdata(cpulso(:,xpre), 2, 'movmean',15);
      end
      if any(~xpre)
        cpulso(:,~xpre) = smoothdata(cpulso(:,~xpre), 2, 'movmean',15);
      end
      cpulso = cpulso(:,xmask);

      ax(ff,ii) = nexttile;
      hold on

      xtm   = xt(xmask);
      xpre  = xtm <= 0;
      xpost = xtm > 0; 
      plot(xtm(xpre),  cpulso(:,xpre)  + ch_offset);
      pl = plot(xtm(xpost), cpulso(:,xpost) + ch_offset, 'LineWidth',2);

      ax(ff,ii).Children = flipud(ax(ff,ii).Children);
      xline(segtimes,':','Color',[0.5 0.5 0.5]);
      yline(ch_offset,':','Color',[0.5 0.5 0.5]);
      set(gca,'XTick',segtimes,'XTickLabel',seglabels,'YTick',ch_offset,'YTickLabel',chlabels);
      xlim(cfg.trange);
      colororder(gca,[cmap(1:nChan,:);cmap(1:nChan,:)]);

      subtitle(sprintf('%.fms <= y < %.fms', tdiv(ii), tdiv(ii+1)));

      if ii == 1
        title({filenames(ff), sprintf('(sz=%d)',nSz(ff))}, 'Interpreter','none');
        legend(flipud(pl),flipud(chlabels(:)),'Location','NorthWestOutside')
      end      

      if ff == 1
        ylabel('dB');
      end
              
    end

  end
  linkaxes(ax);
  

end


%% Plot channel by channel (single figure)

if cfg.plot_by_channel


  fig = figure;
  T = tiledlayout(size(tdiv_mean,1),numel(chlabels),'tileindexing','columnmajor','tilespacing','compact');
  title(T,sprintf('Average %s (groups=%d)',upper(measure),numel(files)));
  
  ax = handle(0);
  for cc = 1:numel(chlabels)
  
    for ii = 1:size(tdiv_mean,1)
    
      ax(cc,ii) = nexttile;
      cpulso = cellfun(@(x) x(cc,xmask), tdiv_mean(ii,:), 'UniformOutput', false);
      cpulso = cat(1,cpulso{:});
      cpulso = smoothdata(cpulso, 2, 'movmean',15);     

      hold on
      plot(xt(xmask), cpulso, 'Color',cmap(cc,:).^0.5);      
      plot(xt(xmask), mpulso{ii}(cc,xmask), 'LineWidth', 3, 'Color',cmap(cc,:));
      hold off

      xline(segtimes,':','Color',[0.5 0.5 0.5]);
      yline(0,':','Color',[0.5 0.5 0.5]);
      set(gca,'XTick',segtimes,'XTickLabel',seglabels);
      xlim(cfg.trange);

      subtitle(sprintf('%.fms <= y < %.fms', tdiv(ii), tdiv(ii+1)));

      if cc == 1
        ylabel('dB');
      end
  
      if ii == 1
        title(chlabels{cc});
        if cc == 1
          hold on
          lh = plot(1:numel(files),nan(numel(files)),'k.');
          lgstr = arrayfun(@(x,y) sprintf('%s (sz=%d)',x,y), filenames, nSz, 'UniformOutput', false);
          legend(lh, lgstr, 'Location','NorthWestOutside', 'interpreter', 'none');
          hold off
        end
      end
      
    end

  end
  linkaxes(ax(:));
  

end
