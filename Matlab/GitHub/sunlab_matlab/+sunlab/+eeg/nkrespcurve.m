function y = nkrespcurve(x, Rmax, x50, n, b)
%% y = nkrespcurve(x, Rmax, x50, n, b)
% 
%  y = Rmax * x^n / (x^n + x50^n) + b

y = Rmax * x.^n ./ (x.^n + x50^n) + b;

% [Rmax x50 n b]
% y

% if any(isnan(y))
%   disp('nan:')
%   [Rmax x50 n b]
% end

end