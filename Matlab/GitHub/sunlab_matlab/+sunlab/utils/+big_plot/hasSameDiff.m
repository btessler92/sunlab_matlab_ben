function flag = hasSameDiff(x_data)
%
%   flag = big_plot.hasSameDiff(x_data)
%   
%   Access to the private function same_diff_mex()
%
%   Checks for consistency of differences
%
%   i.e. this would pass:
%   
%   x = [1     1.5     2     2.5     3 etc.]
%   diff   0.5     0.5   0.5     0.5
%   
%   this would not
%
%   x = [1      1.8      2      3.3     5]
%   diff    0.8      0.2    1.3     1.7
%   
    try
        flag = same_diff_mex(x_data);
        return
    catch ME
        if ~contains(ME.message, 'same_diff_mex') && ...
            ~strcmp(ME.identifier, 'MATLAB:UndefinedFunction')
            rethrow(ME)
        end
    end

    if numel(x_data) < 3
        flag = true;
        return
    end

    dx = diff(double(x_data(:)));
    ref = dx(1);
    tol = max(1e-12, eps(max(abs(dx))) * 32);
    flag = all(abs(dx - ref) <= tol);

end
