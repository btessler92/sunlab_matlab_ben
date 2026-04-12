function alignAxesInnerLR(axs)
%%    alignAxesInnerLR(axs)
% Align the left and right InnerPosition margins

  P = arrayfun(@(x) x.InnerPosition, axs, 'UniformOutput', false);
  P = cat(1, P{:});
  marginL = max(P(:,1));
  marginR = min(P(:,3));
  
  for pp = 1:numel(axs)
    axs(pp).InnerPosition(1) = marginL;
    axs(pp).InnerPosition(3) = marginR;
  end
end