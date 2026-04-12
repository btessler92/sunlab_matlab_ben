function pathout = normalizePath(pathin, strip_leading_sep)
%NORMALIZEPATH Convert slash direction to the current platform.

  if ~exist('strip_leading_sep', 'var')
    strip_leading_sep = false;
  end

  if iscell(pathin)
    pathout = cellfun(@(x) sunlab.utils.normalizePath(x, strip_leading_sep), ...
      pathin, 'UniformOutput', false);
    return;
  end

  was_char = ischar(pathin);
  pathout = string(pathin);
  if isempty(pathout)
    if was_char
      pathout = '';
    end
    return;
  end

  missing_mask = ismissing(pathout);
  pathout(missing_mask) = "";
  pathout = replace(pathout, "\", filesep);
  pathout = replace(pathout, "/", filesep);

  if strip_leading_sep
    expr = ['^', regexptranslate('escape', filesep), '+'];
    pathout = regexprep(pathout, expr, '');
  end

  pathout(missing_mask) = missing;
  if was_char
    pathout = char(pathout);
  end
end
