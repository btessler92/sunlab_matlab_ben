classdef AdvancedProp
  %% Advanced Property configurator for PropertiesTable
  %   obj = AdvancedProp(property, value, ...)
  % 
  % Available properties are:
  %   type       - property data type
  %   value      - data value
  %   min        - min value for spinner
  %   max        - max value for spinner
  %   step       - stepping size for spinner
  %   isEditable - boolean 
  %   useSpinner - enable spinner editor
  % Note all properties are valid for all data types.
  %
  % Supported types:
  % 	'int32'     - signed integer spinner
  %   'uint32'    - unsigned integer spinner
  %   'double'    - general numeric scalar
  %   'uigetdir'  - matlab's built-in folder selector
  %   'uigetfile' - matlab's built-in file selector
  % Everything else treated as Text
    
  properties
    type        = 'double';
    value       = 0;
    min         = -10;   
    max         = 10;
    step        = 0.1;
    decimals    = 1;
    useSpinner  = false;
    setDecimals = false;
    filefilter  = '';
    multiselect = 'off';
    fileroot    = '';
    callback    = @(x) [];
    editor      = '';    
  end
  
  methods
    
    function this = AdvancedProp(varargin)
      for ii = 1:2:numel(varargin)
        if isprop(this, varargin{ii})
          this.(varargin{ii}) = varargin{ii+1};
          switch (varargin{ii})
            case {'min','max','step'}
              this.useSpinner = true;
            case 'decimals'
              this.setDecimals = true;
          end
        end
      end
      
      switch (this.type)
        case 'uigetdir'
          this.editor = @(val,name) this.uigetdir(val,name);
        case 'uigetfile'
          if iscell(this.value)
            this.multiselect = 'on';
            this.value = this.value(:);
          end
          this.editor = @(val,name) this.uigetfile(this.filefilter, name, val, this.fileroot, this.multiselect);
      end
    end
    
    
    function editor = getSpinnerEditor(this)
      
      switch (this.type)
        case 'int32'
          this.min  = floor(this.min);
          this.min  = max(this.min, intmin(class(this.value)));
          this.max  = ceil(this.max);
          this.max  = min(this.max, intmax(class(this.value)));
          this.step = ceil(abs(this.step));
          model = javax.swing.SpinnerNumberModel(...
                    this.value, this.min, this.max, this.step);

        case 'uint32'
          this.min  = floor(this.min);
          this.min  = max(this.min, 0);
          this.max  = ceil(this.max);
          this.max  = min(this.max, intmax(class(this.value)));
          this.step = ceil(abs(this.step));
          model = javax.swing.SpinnerNumberModel(...
                    this.value, this.min, this.max, this.step);

        case 'double'
          model = javax.swing.SpinnerNumberModel(...
                    this.value, this.min, this.max, this.step);

        otherwise
          model = [];
      end
      
      if (~isempty(model))
        editor = com.jidesoft.grid.SpinnerCellEditor(model); 
        if (this.setDecimals)
          s = editor.getSpinner;
          e = s.getEditor();
          f = e.getFormat();
          f.setMaximumFractionDigits(this.decimals);
        end        
      else
        editor = [];
      end
      
    end
  end
  
  methods (Static)
    
    function file = uigetdir(filename, title)
      file = uigetdir(filename, title);
      if (~ischar(file))
        file = filename;
      end
    end
    
    function file = uigetfile(filterspec, title, filename, fileroot, multiselect)
      if (iscell(filename))
        [fpath, file, fext] = cellfun(@(x) fileparts(x), filename, 'UniformOutput', false);
        file = cellfun(@(x,y) ['"',x,'.',y,'" '], file, fext, 'UniformOutput', false);
        file = cat(2, file{:});
        file = fullfile(fileroot, fpath{1}, file);
      else
        file = fullfile(fileroot, filename);
      end
      [f,p] = uigetfile(filterspec, title, file, 'MultiSelect', multiselect);
      
      if (ischar(f))
        file  = fullfile(p,f);
        if (startsWith(file,fileroot))
          file = file((numel(fileroot)+2):end);
          return;
        end
        
      % multiple files
      elseif (iscell(f))
        f = cellfun(@(x) fullfile(p,x), f, 'UniformOutput', false);
        if (startsWith(f{1},fileroot))
          file = cellfun(@(x) x((numel(fileroot)+2):end), f, 'UniformOutput', false);
          return;
        end
      end
      file = filename;              
    end    
    
  end
    
  
end