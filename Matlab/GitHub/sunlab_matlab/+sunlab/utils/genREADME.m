function [S, R] = genREADME(S, mode)
%% GENREADME.m
% Generate README description for data structures
%   [instruct, readme] = genREADME(instruct)
% Traverse the input structure (instruct) and use PropPane to facilitate
% description for each variablee. A README variable is added to the root
% level of instruct if it is a struct. Otherwise the README is returned in
% the second output.
%
% A mat file name can also be supplied. In this case, if there is
% already a README variable, it will be used to populate PropPane. The new
% README will also be saved to the matfile
%   [matdata, readme] = genREADME(matfile)
%
% A README file can also be created for the entire folder by supplying the 
% folder name. A README.txt file will be created and contains content in
% INI file format.
%   [dirlist, readme] = genREADME(folder)
%
% Select the form of the 2nd output, either as a struct or in m-script form
%   [~,readme_struct] = genREADME(~, 'struct')  [EEFAULT]
%   [~,readme_script] = genREADME(~, 'mscript')


matfile  = '';
dirlist  = '';
intable  = [];
if ischar(S)
  if exist(S,'dir')
    fprintf('Examining "%s" ...\n',S);
    dirlist = dir(S);
    dirlist = dirlist(~[dirlist.isdir]);
    fnames  = {dirlist.name};
    flabel  = cellfun(@file2field, fnames, 'UniformOutput', false);
    S = struct();
    S.FILES = cell2struct(fnames,flabel,2);
    matlist = dirlist(arrayfun(@(x) endsWith(x.name,'.mat'), dirlist));
    S = readREADME(S, matlist);
    S.README = S;
  elseif exist(S,'file')
    matfile = S;
    S = load(matfile);
  else
    error('"%s" does not exist.',S);
  end
elseif istable(S)
  intable  = S;
  S = table2struct(S);
elseif ~isstruct(S)
  error('Expecting a MAT file for a struct as input');
end

%% Traverse struct
R_ = genR(S);


%% User input
disp('Generating UI ...');
P  = PropPane(R_);
if ~P.isok
  disp('Cancelled');
  R = [];
  return;
end


%% output
R = P.Params;
if ~isempty(matfile)  
  fprintf('Writing README to "%s" ...\n', matfile); 
  S.README = R;
  save(matfile,'-struct','S');
elseif ~isempty(dirlist)
  rfile = fullfile(dirlist(1).folder, 'README.txt');
  fprintf('Writing README file: "%s" ...\n', rfile);
  FMAP       = S.README.FILES;
  FMAP.FILES = 'FILES';
%   S          = rmfield(S,'README');
%   FF         = fieldnames(S);
%   S.FILES    = {dirlist.name};
%   S  = orderfields(S,['FILES';FF]);
  R = rmfield(R,'DESCRIPTION');
  R.FILES = rmfield(R.FILES,'DESCRIPTION');
  writeREADME(rfile, R, FMAP);
end

if ~isempty(intable)
  S = intable;
elseif ~isempty(dirlist)
  S = dirlist;
else
  S.README = R;
end

%% Output format
if exist('mode','var') && strcmp(mode,'mscript')
  R = mscriptREADME(R, 'README');
end

end

%%
  function out = genR(in, desc)
    if nargin == 1
      desc = '';
    end
    if istable(in)
      in = table2struct(in);
    elseif iscell(in)
      try
        in = cell2mat(in);
      end
    end
    if ~isstruct(in)
      if ~isempty(desc)
        out = desc;
      else
        cls = split(class(in),'.');
        out = sprintf('%s %s', cls{end}, mat2str(size(in)));
      end
    else
      if isstruct(in) && ismatrix(in)
        in = in(1);
      end
        
      if isfield(in,'README')
        desc = in.README;
        in   = rmfield(in, 'README');
      end

      in
      
      out = struct();
      out.DESCRIPTION = '';
      if ~isempty(desc)
        if ischar(desc)
          out.DESCRIPTION = desc;
        elseif isfield(desc,'DESCRIPTION')
          out.DESCRIPTION = desc.DESCRIPTION;
          if isempty(out.DESCRIPTION)
            out.DESCRIPTION = '';  %explicitly make it an empty string
          end
        end
      end
      FF  = fieldnames(in);
      for ff = 1:numel(FF)
        if ~isempty(desc) && isfield(desc,FF{ff})
          desc_ = desc.(FF{ff});
        else
          desc_ = '';
        end
        out.(FF{ff}) = genR(in.(FF{ff}),desc_);
      end
    end
  end

  
  %%
  function fieldname = file2field(filename)
    fieldname = filename;
    fieldname(fieldname == ' ') = '_';
    fieldname = replace(fieldname,'.','__');
    fieldname = ['FILE_',fieldname];
  end
  
  function S = readREADME(S, matlist)
    for mm = 1:numel(matlist)
      fname = file2field(matlist(mm).name);
      mname = fullfile(matlist(mm).folder,matlist(mm).name);
      vnames = who('-file',mname);
      readme = strcmp(vnames,'README');
      S.(fname) = cell2struct(vnames(~readme),vnames(~readme),1);
      if any(readme)
        R = load(mname,'README');
        if isfield(R.README,'DESCRIPTION')
          S.(fname).DESCRIPTION = R.README.DESCRIPTION;
        end
        FF = vnames(~readme);
        for ff = 1:numel(FF)
          if isfield(R.README,FF{ff})
            if isstruct(R.README.(FF{ff}))
              if isfield(R.README.(FF{ff}),'DESCRIPTION')
                S.(fname).(FF{ff}) = R.README.(FF{ff}).DESCRIPTION;
              end
            else
              S.(fname).(FF{ff}) = R.README.(FF{ff});
            end
          end
        end
      end
    end
  end
  
  function writeREADME(filename, Structure, FMAP)
    % Open file, or create new file, for writing
    % discard existing contents, if any.
    fid = fopen(filename,'w'); 

    Sections = fieldnames(Structure);                     % returns the Sections

    for i=1:length(Sections)
       Section = char(Sections(i));                       % convert to character

       fprintf(fid,'\n[%s]\n',FMAP.(Section));                       % output [Section]

       member_struct = Structure.(Section);               % returns members of Section
       if ~isempty(member_struct)                         % check if Section is empty
          if isstruct(member_struct)
            member_names = fieldnames(member_struct);
            for j=1:length(member_names)
               member_name = char(member_names(j));
               member_value = Structure.(Section).(member_name);

               if strcmp(Section,'FILES')
                 member_name = FMAP.(member_name);
               end
               
               if isnumeric(member_value)
                 fprintf(fid,'%s\t= %s\n',member_name,mat2str(member_value)); % output member name and value
               elseif ischar(member_value)
                 fprintf(fid,'%s\t= %s\n',member_name,member_value); % output member name and value
               end

            end % for-END (Members)
          elseif isnumeric(member_struct)
             fprintf(fid,'%s\n',mat2str(member_struct)); % output member name and value
          elseif ischar(member_struct)
             fprintf(fid,'%s\n',member_struct); % output member name and value
          elseif iscell(member_struct)
             for cc = 1:numel(member_struct)
               member_value = member_struct{cc};
               if isnumeric(member_value)
                 fprintf(fid,'%s\n',mat2str(member_value)); % output member name and value
               elseif ischar(member_value)
                 fprintf(fid,'%s\n',member_value); % output member name and value
               end
             end
          end
       end % if-END
    end % for-END (Sections)

    fclose(fid); % close file  
  end

  function txt = mscriptREADME(Structure, parent)

    Sections = fieldnames(Structure);                     % returns the Sections
    txt      = {};

    for i=1:length(Sections)
      Section = char(Sections(i));                       % convert to character
      header  = sprintf('%s.%s',parent,Section);
       
      member_struct = Structure.(Section);               % returns members of Section
      if isempty(member_struct)
         txt{end+1} = sprintf('%s = ''''',header);
      elseif isstruct(member_struct)
        txt_ = mscriptREADME(member_struct, ['  ',header]);
        txt = [txt(:); txt_(:)];
      elseif isnumeric(member_struct)
         txt{end+1} = sprintf('%s = ''%s''',header,mat2str(member_struct)); % output member name and value
      elseif ischar(member_struct)
         txt{end+1} = sprintf('%s = ''%s''',header,member_struct); % output member name and value
      elseif iscell(member_struct)
         for cc = 1:numel(member_struct)
           member_value = member_struct{cc};
           if isnumeric(member_value)
             txt{end+1} = sprintf('%s{%d} = ''%s''',header,cc,mat2str(member_value)); % output member name and value
           elseif ischar(member_value)
             txt{end+1} = sprintf('%s{%d} = ''%s''',header,cc,member_value); % output member name and value
           end
         end
      end
    end % for-END (Sections)

    txt = txt(:);
  end
  