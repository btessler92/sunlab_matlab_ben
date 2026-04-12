function [checked, info] = verify_dicomanon(target)
%%
%   checked = verify_dicomanon(dcmfile)
%   checked = verify_dicomanon(zipfile)
%   checked = verify_dicomanon(folder)
% Check that the DCM file does not contain PatientBirthDate information

  checked = false;
  type = exist(target,'file');
  if type == 2 || type == 5 % exist(target,'file')
    if endsWith(target,'.dcm')
      info = dicominfo(target);
      checked = ~isfield(info,'PatientBirthDate') || isempty(info.PatientBirthDate);
      if checked
        fprintf('.');
      else        
        fprintf('\n Problem: %s\n', target);
      end
      
    elseif endsWith(target,'.zip')
      % Unzip file
      [fpath,fname,~] = fileparts(target);
      zipfolder = fullfile(fpath,fname);
%       fprintf('Checking %s ...\n', target);
      unzip(target, zipfolder);
      checked = sunlab.fitbir.verify_dicomanon(zipfolder);
      rmdir(zipfolder,'s');      
    end

  elseif type == 7  % exist(target,'dir')
    fprintf('Checking %s ...\n', target);
    
    dcmfiles = dir(fullfile(target,'*.dcm'));
    checked  = false(size(dcmfiles));
    for ii = 1:numel(dcmfiles)
      fname = fullfile(dcmfiles(ii).folder,dcmfiles(ii).name);
      checked(ii) = sunlab.fitbir.verify_dicomanon(fname);
    end
    checked = all(checked);
    fprintf('\n');
    
    zipfiles = dir(fullfile(target,'*.zip'));
    checked2 = false(size(zipfiles));
    for ii = 1:numel(zipfiles)
      fname = fullfile(zipfiles(ii).folder,zipfiles(ii).name);
      checked2(ii) = sunlab.fitbir.verify_dicomanon(fname);
    end
    checked2 = all(checked2);
    fprintf('\n');
    
    checked  = checked && checked2;    
  end

end


