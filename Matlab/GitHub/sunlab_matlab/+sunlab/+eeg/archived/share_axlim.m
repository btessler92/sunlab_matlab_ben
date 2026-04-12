function share_axlim(ax, mode)
% share_axlim.m
%   share_axlim(ax)
% Sets all ax handles to common x/y limits.
%
%   share_axlim(ax,'x')
%   share_axlim(ax,'y')
% Single axes options.

if ~exist('mode','var')
  mode = 'xy';
end

switch mode
  % Same x-axis limits
  case 'x'
    xl = arrayfun(@xlim, ax(:), 'UniformOutput', false);
    xl = cat(1, xl{:});
    xl = [min(xl(:,1)) max(xl(:,2))];
    arrayfun(@(x) xlim(x,xl), ax(:));

  % Same y-axis limits
  case 'y'
    yl = arrayfun(@ylim, ax(:), 'UniformOutput', false);
    yl = cat(1, yl{:});
    yl = [min(yl(:,1)) max(yl(:,2))];
    arrayfun(@(x) ylim(x,yl), ax(:));
  
    % Both axis
  case 'xy'
    al = arrayfun(@axis, ax(:), 'UniformOutput', false);
    al = cat(1, al{:});
    al = [min(al(:,1)) min(al(:,2)) max(al(:,3)) max(al(:,4))];
    arrayfun(@(x) axis(x,al), ax(:));    
    
end

