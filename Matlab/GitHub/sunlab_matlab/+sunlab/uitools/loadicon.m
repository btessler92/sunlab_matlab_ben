function img = loadicon(src, iconsz)

  if ~exist('iconsz','var')
    iconsz = [16 16];
  end

  [img, map, alpha] = imread(src);
  sz = size(img);
  if any(sz(1:2) ~= iconsz)
    if ~isempty(map)
      img = imresize(img, map, iconsz);
    else
      img = imresize(img, iconsz);
    end
    if ~isempty(alpha)
      alpha = imresize(alpha, iconsz, 'nearest');
    end          
  end
  if ~isempty(map)
    img  = img + 1;
    img_ = map(img,:);
    img_ = reshape(img_, [size(img) 3]);
    if isempty(alpha)
      finfo = imfinfo(src);
      if isfield(finfo,'TransparentColor')
        alpha = img ~= finfo.TransparentColor;
      end
    end
    img  = img_;
  end
  if isa(img,'uint8')
    img = double(img)/255;
  elseif isa(img,'uint16')
    img = double(img)/65535;
  end
  if ~isempty(alpha)
    if ndims(img) == 3
      img = reshape(img, [], 3);
      img(alpha == 0,:) = nan;
      img = reshape(img, [size(alpha) 3]);
    else
      img(alpha == 0) = nan;
    end
  end
end