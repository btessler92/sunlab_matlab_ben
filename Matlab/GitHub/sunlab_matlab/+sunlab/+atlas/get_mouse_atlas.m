function atlas = get_mouse_atlas(ap, ml, db)

ROOT = fileparts(mfilename('fullpath'));

if ~exist('db','var') || isempty(db)
  db = readtable(fullfile(ROOT,'mouse_atlas.xlsx'));
  db = convertvars(db,@iscell,'string');
end

coronal  = db(db.Section == "Coronal", :);
sagittal = db(db.Section == "Sagittal",:);

[~,cidx] = min(abs(coronal.Coord -ap));
[~,sidx] = min(abs(sagittal.Coord-ml));

coronal  = table2struct(coronal(cidx,:));
sagittal = table2struct(sagittal(sidx,:));

coronal.im = imread(fullfile(ROOT,coronal.Folder,coronal.ImageFile));
sz = size(coronal.im);
xx = (0:(sz(2)-1)) / coronal.pix_per_mm;
yy = (0:(sz(1)-1)) / coronal.pix_per_mm;
xx = xx - xx(coronal.Pix1x) + coronal.Ref1x;
yy = yy - yy(coronal.Pix1y) + coronal.Ref1y;
coronal.xx = xx;
coronal.yy = yy;

sagittal.im = imread(fullfile(ROOT,sagittal.Folder,sagittal.ImageFile));
sz = size(sagittal.im);
xx = -(0:(sz(2)-1)) / sagittal.pix_per_mm;
yy = (0:(sz(1)-1)) / sagittal.pix_per_mm;
xx = xx - xx(sagittal.Pix1x) + sagittal.Ref1x;
yy = yy - yy(sagittal.Pix1y) + sagittal.Ref1y;
sagittal.xx = xx;
sagittal.yy = yy;

atlas = struct();
atlas.coronal  = coronal;
atlas.sagittal = sagittal;
atlas.db       = db;

% %%
% db = readtable('Book1.xlsx');
% 
% figure
% for ii = 120:131
%   im = imread(db.ImageFile{ii});
%   image(im);
%   title(db.ImageFile{ii})
%   axis equal
%   hold on
%   x01 = [db.Pix1x(ii) db.Pix1y(ii)];
%   x34 = x01 + [-1 1] * db.pix_per_mm(ii)*4;
%   plot(x01(1),x01(2),'r.', x34(1), x34(2), 'b.');
%   pause
% end
% 
% %%
% 
% db = readtable('Book1.xlsx');
% figure
% for ii = 100:131
%   im = imread(db.ImageFile{ii});
%   sz = size(im);
%   xx = (0:(sz(2)-1)) / db.pix_per_mm(ii);
%   yy = (0:(sz(1)-1)) / db.pix_per_mm(ii);
%   xx = xx - xx(db.Pix1x(ii)) + db.Ref1x(ii);
%   yy = yy - yy(db.Pix1y(ii)) + db.Ref1y(ii);
%   image(xx,yy,im);
%   axis equal;
%   pause
% end
