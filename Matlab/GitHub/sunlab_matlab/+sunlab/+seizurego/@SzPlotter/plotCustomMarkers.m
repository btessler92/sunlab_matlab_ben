function H = plotCustomMarkers(me, axs, linespecs)
% H = plotCustomMarkers(me, axs, linespecs)
%   Line specs = cell array of xline(() property-value pairs. Such that
%   each line can be plotted as follows:
%     hh = xline(ax, linespec{ii}{:});
%   Use the 'Tag' property to give unique tag names for subsequent reference

  % Always replot - clear existing lines
  old_lines = values(me.custom_markers);
  old_lines = cat(2, old_lines{:});
  delete(old_lines);
  me.custom_markers = containers.Map();
  
    for ll = 1:numel(linespecs)
      
      me.addCustomMarker(axs, linespecs{ll});
      
% %       % Find Tag
% %       tagidx = find(strcmp(linespecs{ll},'Label'));
% %       if isempty(tagidx)
% %         tagname = 'unnamed_';
% %       else
% %         tagname = linespecs{ll}{tagidx+1};
% %       end
% %       
% %       % Plot
% %       hh = xline(axs(xx), linespecs{ll}{:});
% %       hh.UserData = struct(linespecs{ll}{2:end});
% %       hh.UserData.Value     = linespecs{ll}(1);
% %       hh.UserData.LineWidth = hh.LineWidth;
% %       hh.UserData.Alpha     = hh.Alpha;
% %       
% %       % Add to existing list
% %       if isKey(me.custom_markers,tagname)
% %         me.custom_markers(tagname) = [me.custom_markers(tagname), hh];
% %       else
% %         me.custom_markers(tagname) = hh;
% %       end

    end
  
end