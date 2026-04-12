function H = plot_implant(ax, mode, coordb)

  hold(ax,'on')
  H = cell(height(coordb),1);
  for ii = height(coordb):-1:1
    if isnan(coordb.AP__mm(ii)), continue; end
    style = coordb.Style{ii};
    if startsWith(coordb.CoordLabel(ii),'Electrode')
      if isempty(style)
        style = {0.127, 'Color', [0.5 0.3 0.3]};
      end      
      radius = style{1};
      H{ii} = drawpolygon(ax, ...
        'Position',  [0 0; 0 0],  ...
        'LineWidth', 0.1, ...
        'FaceAlpha', 0.5, ...        
        'InteractionsAllowed', 'none', ...
        style{2:end} ...
      );
      if lower(mode) == "coronal"
        fc = @(ap,ml,dv) setElectrodeCoords(H{ii}, ml, dv);
      else
        fc = @(ap,ml,dv) setElectrodeCoords(H{ii}, ap, dv);
      end
      fv = @(v) setVolume(H{ii},v);      

    elseif startsWith(coordb.CoordLabel(ii),'FiberCannula')
      if isempty(style)
        style = {0.4, 'Color', [0.5 0.5 0.5]};
      end      
      radius = style{1};
      H{ii} = drawrectangle(ax, ...
        'Position', [0 0 0 0], ...
        'InteractionsAllowed', 'none', ...
        style{2:end} ...
      );  
      if lower(mode) == "coronal"
        fc = @(ap,ml,dv) setFiberCannulaCoords(H{ii}, ml, dv);
      else
        fc = @(ap,ml,dv) setFiberCannulaCoords(H{ii}, ap, dv);
      end
      fv = @(v) setVolume(H{ii},v);
   
    elseif startsWith(coordb.CoordLabel(ii),'Stimulant') || ...
           startsWith(coordb.CoordLabel(ii),'Photom')
      if isempty(style)
        style = {0.1, 'Color', [0.5 0.5 0.5]};
      end      
      radius = 0;
      H{ii} = drawellipse(ax, ...
        'Center',   [0,0], ...
        'InteractionsAllowed', 'none', ...
        'SemiAxes', [1 1], ...
        style{2:end} ...
      );      
      if lower(mode) == "coronal"
        fc = @(ap,ml,dv) setInjectionCoords(H{ii}, ml, dv);
      else
        fc = @(ap,ml,dv) setInjectionCoords(H{ii}, ap, dv);
      end
      fv = @(v) setInjectionVolume(H{ii},v);
    
    end
    
    if ~isempty(H{ii})
      H{ii}.UserData = struct( ...
        'Radius',      radius, ...
        'Style',       {style}, ...
        'SetVolume',   fv, ...
        'SetCoords',   fc, ...
        'Fade',        @(fadeon) fade(H{ii}, fadeon), ...
        'FaceAlpha',   H{ii}.FaceAlpha, ...
        'Color',       H{ii}.Color, ...
        'StripeColor', H{ii}.StripeColor, ...
        'LineWidth',   H{ii}.LineWidth ...
      );
      H{ii}.UserData.SetVolume(coordb.Volume__nL(ii));
      H{ii}.UserData.SetCoords(coordb.AP__mm(ii), coordb.ML__mm(ii), coordb.DV__mm(ii));
    end
    
  end
  hold(ax,'off');

end

function setElectrodeCoords(roi, xx, dv)
  r = roi.UserData.Radius;
  roi.Position = [ ...
    xx-r/2 -0.5;
    xx-r/2 -dv-0.1;
    xx     -dv;
    xx+r/2 -dv-0.1;
    xx+r/2 -0.5;
  ];
%   roi.Position = [xx-r/2 -0.5 r (-dv+0.5)];
end

function setFiberCannulaCoords(roi, xx, dv)
  r = roi.UserData.Radius;
  roi.Position = [xx-r/2 -0.5 r (-dv+0.5)];
end

function setInjectionCoords(roi, xx, dv)
  roi.Center = [xx,-dv];
end

function setVolume(roi, v)
%   roi.UserData.Radius = roi.UserData.Style{1};
end

function setInjectionVolume(roi, v)
  roi.UserData.Radius = roi.UserData.Style{1} * v.^(1/3);
  roi.SemiAxes = roi.UserData.Radius * [1 1];
end

function fade(roi, fadeon)
  default = roi.UserData;
  if fadeon
    set(roi, ...
      'FaceAlpha',   0.1, ...
      'StripeColor', 'w', ...
      'LineWidth',   1 ...
    );
  else    
    set(roi, ...
      'FaceAlpha',   default.FaceAlpha, ...
      'StripeColor', default.StripeColor, ...
      'LineWidth',   default.LineWidth ...
    );
  end
end