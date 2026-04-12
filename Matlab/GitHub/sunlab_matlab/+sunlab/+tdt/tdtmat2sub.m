function ts = tdtmat2sub(tdtmat, camstr, subfile, vidframes)
%%
% tdtmat2sub(tdtmat, camstr, subfile, vidframes)

  if isfield(tdtmat,'epocs')
    tdtmat = tdtmat.epocs;
  elseif isfield(tdtmat,'stores')
    tdtmat = tdtmat.Stores;
  end
  
  if ~isfield(tdtmat,camstr)
    ts = [];
    return;
  end

  if ~exist('vidframes','var')
    ts = tdtmat.(camstr).onset;
  else
    ts = tdtmat.(camstr).onset(vidframes);
  end

  % Identify stimon periods
  stimon = ones(size(ts));
  if isfield(tdtmat,'Brst')
    nbrst = min(numel(tdtmat.Brst.onset), numel(tdtmat.Brst.offset));
    for bb = 1:nbrst
      stimon(ts >= tdtmat.Brst.onset(bb) & ts <= tdtmat.Brst.offset(bb)) = 2;
    end
  end  
  
  % Write subtitle file
  STIM_HIGHLIGHT = {'','{y:u}{c:$00AAFF}'};
  vidsub = arrayfun(@(x) sprintf('{%d}{%d}%s%.4f',x-1,x,STIM_HIGHLIGHT{stimon(x)},ts(x)), ...
    1:numel(ts), 'UniformOutput', false);
  writecell(vidsub(:),subfile,'FileType',"text");
  
end