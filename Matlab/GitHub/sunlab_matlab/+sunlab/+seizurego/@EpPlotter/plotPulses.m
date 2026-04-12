function H = plotPulses(me, ax)
  H = struct();
  if ~me.has_pulse, return; end

  hold(ax,'on')
    bb = [me.data.epocs.Brst.onset(:) me.data.epocs.Brst.offset(:), nan(numel(me.data.epocs.Brst.onset),1)]';
    bb = bb(:);
    H.burst = plot(ax, bb, zeros(size(bb)), 'Color', me.cmap.burst, 'LineWidth', 0.5);
    pp = [me.data.epocs.Pls_.onset(:) me.data.epocs.Pls_.offset(:), nan(numel(me.data.epocs.Pls_.onset),1)]';
    pp = pp(:);
    H.pulse = plot(ax, pp, zeros(size(pp)), 'Color', me.cmap.pulse, 'LineWidth', 8);
  hold(ax,'off');
end    