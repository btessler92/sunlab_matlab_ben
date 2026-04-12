classdef PropEl < handle
  
  properties
    Tag = '';
    UserData = [];
  end
  
  properties (SetAccess = private)
    value         = [];
    type          = '';
    String        = '';        
    description   = '';
    propName      = '';
    isMatrix      = false;
    jprop         = [];
    min         = -10;   
    max         = 10;
    step        = 0.1;
    decimals    = 1;
    useSpinner  = false;
    setDecimals = false;
    filefilter  = '';
    multiselect = 'off';
    fileroot    = '';     
  end
  
  properties (Access = private)
    isEditable = true;
    value_disp = [];     
    editor     = [];
    renderer   = [];
  end
  
  events
    DataUpdate
  end
    
  methods
    
    function this = PropEl(value, varargin)
      % set value
      if (isa(value,'PropEl'))
        this = value;
        this.jprop = [];
      else      
        this.value = value;
      end
     
      % set additional params
      for ii = 1:2:numel(varargin)
        if isprop(this, varargin{ii})
          this.(varargin{ii}) = varargin{ii+1};
          switch (varargin{ii})
            case {'min','max','step'}
              this.useSpinner = true;
            case 'decimals'
              this.setDecimals = true;
          end
        elseif strcmp(varargin{ii},'callback')
          addlistener(this, 'DataUpdate', varargin{ii+1});
        end
      end
      
      % auto decide propType
      if isempty(this.type)
        this.setPropType(class(this.value));
      else
        assert(this.isCompatible(this.value), 'Value not compatible');
        this.setPropType(this.type);
      end      
    end
   
    function setValue(this, value)
      assert(this.isCompatible(value), 'Value not compatible');
      this.value = value;
      
      if (~isempty(this.jprop))

        if (get(this.jprop,'Editable'))          
          this.value_disp = this.value;                    
          switch (this.type)
            case 'date'
              this.value_disp = java.util.Date(char(this.value));
              this.jprop.setValue(this.value_disp);

            case 'list'
              this.value_disp = char(string(this.value));
              this.value_disp = this.value_disp(:)';
              
            case {'signed', 'unsigned', 'double', 'boolean'}
              this.value = cast(value, class(this.value));
              this.value_disp = this.value;
              
          end
          this.jprop.setValue(this.value_disp);
          
        elseif (this.isMatrix)
          [this.value_disp, this.description] = this.getMatrixString(this.value);
          this.jprop.setValue(this.value_disp);
          
        else
          if (strcmp(this.type,'uigetfile') && iscell(this.value))
            [this.value_disp, this.description] = this.getMatrixString(this.value(:));
          else
            this.value_disp = char(string(this.value));
          end            
          this.jprop.setValue(this.value_disp);
          
        end
        
      end
      
    end
    
  end
  
  methods (Access = private)
    
    function [yes, value] = isCompatible(this, value)
      
      switch (this.type)
        
        case {'signed', 'unsigned', 'double', 'boolean'}
          yes = isnumeric(value) || islogical(value);
          
        case {'folder','file'}
          yes = ischar(value);
          
        case 'ipaddress'
          yes = ischar(value);
          if (yes)
            ip = sscanf(value,'%d.%d.%d.%d');
            yes = numel(ip) == 4;
          end
          
%         case 'password'
%           yes = false;
          
        case 'color'
          yes = numel(value) == 1 && isa(value,'java.awt.Color');
          
        case 'font'
          yes = numel(value) == 1 && isa(value,'java.awt.Font');
          
        case 'date'
          yes = numel(value) == 1 && ...
                (isa(value,'java.util.Date') || ...
                 isa(value,'datetime'));
          if ischar(value)
            try
              datetime(value);
              yes = true;
            catch
              yes = false;
            end
          end
                        
        case {'struct', 'branch'}
          yes = false;

        case 'matrix'
          yes = isnumeric(value) || islogical(value) || iscell(value);
          
        case 'list'
          str = char(string(value));
          yes = ismember(str(:)', this.value_disp);
          yes = numel(yes) == 1;
          if (isempty(this.value_disp{end}))
            yes = ischar(value);
          end
                    
        case 'uigetdir'
          yes = ischar(value);

        case 'uigetfile'
          yes = ischar(value);
          if (iscell(value))
            yes = all(cellfun(@ischar, value));
          end

        otherwise
          yes = isa(value, class(this.value));

      end      
      
    end
    
    %%
    function setPropType(this, type)
      this.value_disp = this.value;
      
      % check for matrix
      if (~ischar(this.value) && numel(this.value) > 1)
        [this.value_disp, this.description] = this.getMatrixString(this.value);
        this.isMatrix   = true;
      end   
      
      switch type
        case 'unsigned'
          type = 'uint32';
        case 'signed'
          type = 'int32';
      end
      
      % determine type
      switch type
        case {'uint8','uint16','uint32','uint64'}
          this.type = 'unsigned';
          this.value = cast(this.value, type);
          this.useSpinner = true;
          this.max  = intmax(type);
          this.min  = 0;
          this.step = 1;
          this.setDecimals = false;

        case {'int8','int16','int32','int64'}
          this.type = 'signed';
          this.value = cast(this.value, type);
          this.useSpinner = true;
          this.max  = intmax(type);
          this.min  = -intmax(type);
          this.step = 1;
          this.setDecimals = false;

        case {'float','double'}
          this.type = 'double';

        case {'logical','boolean'}
          this.type = 'boolean';

        case {'struct','branch'}
          this.type = 'branch';
          this.isEditable = false;

        case 'cell'
          % Treat cell vectors as List: Change to string for display
          if isvector(this.value)
            this.type        = 'list';
            this.isMatrix    = false;
            this.description = '';
            this.value_disp  = this.value;
            for ii=1:length(this.value_disp)
              if ~ischar(this.value_disp{ii})
                this.value_disp{ii} = char(string(this.value_disp{ii}));
                this.value_disp{ii} = this.value_disp{ii}(:)';
              end
            end

            % Initial value supplied as a index 'cell' if the last element
            if (iscell(this.value{end}) && isnumeric(this.value{end}{1}))
              this.value      = this.value_disp{this.value{end}{1}};
              this.value_disp = this.value_disp(1:end-1);

            % Initial value supplied as the last element
            elseif ismember(this.value_disp{end}, this.value_disp(1:end-1))
              this.value      = this.value_disp{end};
              this.value_disp = this.value_disp(1:end-1);

            else
              this.value = this.value_disp{1};
            end                
          end                     

        case 'java.awt.Font'
          this.type = 'font';

        case 'java.awt.Color'
          this.type = 'color';
          this.value    = this.value.getColorComponents([])';
          this.description = mat2str(this.value,2);

        case 'datetime'
          this.type = 'date';          
          this.value_disp = java.util.Date(datestr(this.value_disp));

        case 'java.util.Date'
          this.type = 'date';
          sdf = java.text.SimpleDateFormat('MM-dd-yyyy');
          this.value = datetime(sdf.format(this.value).char,'InputFormat','MM-dd-yyyy');

        case 'java.io.File'
          if this.value.isFile
            this.type = 'file';
          else  % value.isDirectory
            this.type = 'folder';
          end

        case {'char', 'string'}
          % subtypes
          if exist(this.value_disp,'dir')
            this.type = 'folder';
            this.value_disp = java.io.File(char(this.value_disp));
          elseif exist(this.value_disp,'file')
            this.type = 'file';
            this.value_disp = java.io.File(char(this.value_disp));
%           elseif this.value_disp(1)=='*'
%             this.type = 'password';
          elseif sum(this.value_disp=='.')==3
            this.type = 'ipaddress';
          else  % standard string
            this.type = 'text';
          end
          
        case 'uigetdir'
          this.type = 'uigetdir';
          
        case 'uigetfile'
          this.type = 'uigetfile';
          this.isMatrix = false;
          if (iscell(this.value) && numel(this.value) == 1)
            this.value = this.value{1};
            this.value_disp = this.value;
          end
 
        otherwise
          if (exist('isenum') && isenum(this.value_disp))
            this.type = 'list';
            if (ismethod(this.value,'getStringList'))
              this.value_disp = this.value.getStringList();
            else
              this.value_disp = arrayfun(@char, enumeration(this.value_disp), 'UniformOutput', false);
            end
            
          elseif isobject(this.value_disp)
            oldWarn = warning('off','MATLAB:structOnObject');
            this.value_disp = struct(this.value_disp);
            this.type = 'branch';
            this.isEditable = false;
            warning(oldWarn);           

          elseif ~isstruct(this.value)
            this.value_disp = strtrim(regexprep(evalc('disp(this.value)'),' +',' '));
            this.type = 'text';
            this.isEditable = false;

          end
      end

      % Matrix type override
      if (this.isMatrix)
        this.type = 'matrix';
      end
      
    end

    %% User updated the data in the popup table
    function tableDataUpdatedCallback(this, mtable, ~)
      
      % Get the latest data
      updatedData = cell(mtable.Data);

      if (isnumeric(this.value))
        % Allow manual data entry in cell 1
        if (ischar(updatedData{1}) && any(ismember(':[',updatedData{1})))
          try 
            newData = eval(updatedData{1});
            mtable.setData(num2cell(newData(:)));
            return;
          catch              
          end
        end
      end

      % convert string to numbers
      for ii = 1:numel(updatedData)
        
        % FIXME: temporary patch for error when inserting new data
        if (ii > numel(this.value))
          ii_ = numel(this.value);
        else
          ii_ = ii;
        end
        
        if (iscell(this.value))
          orgval = this.value{ii_};
        else
          orgval = this.value(ii_);
        end
        
        if (isnumeric(orgval))
          if (ischar(updatedData{ii}))
            updatedData{ii} = str2double(updatedData{ii});
            [r,c] = ind2sub(size(updatedData),ii);
            jtable = mtable.getTable;
            jtable.setValueAt(updatedData{ii},r-1,c-1);
            return
          elseif (~isnumeric(updatedData{ii}) && ~islogical(updatedData{ii}))
            updatedData{ii} = 0;
            [r,c] = ind2sub(size(updatedData),ii);
            jtable = mtable.getTable;
            jtable.setValueAt(updatedData{ii},r-1,c-1);
            return;
          end
        end
      end

      if (~iscell(this.value))
        updatedData = cell2mat(updatedData);
      end

      if (isempty(this.value) || isrow(this.value) || isscalar(this.value))
        updatedData = updatedData';
      end

      % FIXME: set the correct cell editor model
      if numel(updatedData) > 1
        % Update the displayed value in the properties GUI
        [value, desc] = this.getMatrixString(updatedData);
        set(this.jprop,'Type',this.javaclass('char'),'Editable',false);
        this.isMatrix = true;
        
      % We end up with scalar value, treat as scalar    
      else
        value = updatedData;
        desc  = '';
        set(this.jprop,'Type',this.javaclass(class(updatedData)),'Editable',true);
        this.isMatrix = false;
      end

      this.jprop.setValue(value); % update the table
      this.value = updatedData;
      this.description = desc;
      notify(this, 'DataUpdate');
      
    end  % tableDataUpdatedCallback
    
    %%
    function propUpdatedCallback(this, prop, eventData)
      
      if get(prop,'Editable')
        
        % Get the updated property value
        propValue = get(prop,'Value');
        
        if isjava(propValue)
          if isa(propValue,'java.util.Date')
            sdf = java.text.SimpleDateFormat('MM-dd-yyyy');
            propValue = datetime(sdf.format(propValue).char,'InputFormat','MM-dd-yyyy');
          
          elseif isa(propValue,'java.awt.Color')
            this.renderer.setBackground(propValue);
            propValue = propValue.getColorComponents([])';  
            this.description = mat2str(propValue,2);
            this.renderer.setToolTipText(this.description);
            
          else
            propValue = char(propValue);  
          end
          
        elseif strcmp(this.type,'list')
          if (ismethod(this.value,'getStringEnum'))
            propValue = this.value.getStringEnum(propValue);
          end
          
        elseif strcmp(this.type,'text') && isempty(propValue)
          propValue = '';
        end

        this.value = propValue;
        notify(this, 'DataUpdate');
        
      end
      
      % Tooltip
      if (~isempty(this.renderer) && ~isempty(this.description))
        if (iscell(this.description))
          desc      = this.description;
          desc(:,2) = {'<br/>'};
          desc      = desc';
          desc      = join(desc(:));
          desc      = ['<HTML><PRE> ', desc{1}, '</HTML>'];
          this.renderer.setToolTipText(desc);

        elseif (~isempty(this.description))
          this.renderer.setToolTipText(this.description);
        end      
      end

    end  % propUpdatedCallback
    
    %%
    function editor = getSpinnerEditor(this)
      
      model = [];
      vclass = class(this.value);
      if (this.useSpinner)
        switch (this.type)
          case {'signed','int32'}
            this.min  = cast(floor(this.min), vclass);
            this.min  = max(this.min, intmin(vclass));
            this.max  = cast(ceil(this.max), vclass);
            this.max  = min(this.max, intmax(vclass));
            this.step = ceil(abs(this.step));
            model = javax.swing.SpinnerNumberModel(...
                      this.value, this.min, this.max, this.step);

          case {'unsigned','uint32'}
            this.min  = cast(floor(this.min), vclass);
            this.min  = max(this.min, 0);
            this.max  = cast(ceil(this.max), vclass);
            this.max  = min(this.max, intmax(class(this.value)));
            this.step = ceil(abs(this.step));
            model = javax.swing.SpinnerNumberModel(...
                      this.value, double(this.min), double(this.max), this.step);

          case {'float','double'}
            model = javax.swing.SpinnerNumberModel(...
                      this.value, this.min, this.max, this.step);

          otherwise
            model = [];
        end
      end
      
      if (isempty(model))
        switch this.type
          case {'signed','int32'}
            editor = com.jidesoft.grid.IntegerCellEditor;
          case {'unsigned','uint32'}
            editor = com.jidesoft.grid.IntegerCellEditor;
          otherwise
            editor = com.jidesoft.grid.DoubleCellEditor;
        end
        
      else
        editor = com.jidesoft.grid.SpinnerCellEditor(model); 
        if (this.setDecimals)
          s = editor.getSpinner;
          e = s.getEditor();
          f = e.getFormat();
          f.setMaximumFractionDigits(this.decimals);
        end        
      end
      
    end
      
    
    %% Align a text property to right/left
    function alignProp(this, editor, propTypeStr, direction)
        persistent propTypeCache
        if isempty(propTypeCache),  propTypeCache = java.util.Hashtable;  end

        if nargin < 2 || isempty(editor),      editor = com.jidesoft.grid.StringCellEditor;  end  %(javaclass('char',1));
        if nargin < 3 || isempty(propTypeStr), propTypeStr = 'cellstr';  end  % => javaclass('char',1)
        if nargin < 4 || isempty(direction),   direction = javax.swing.SwingConstants.RIGHT;  end

        % Set this property's data type
        propType = propTypeCache.get(propTypeStr);
        if isempty(propType)
          propType = PropEl.javaclass(propTypeStr);
          propTypeCache.put(propTypeStr,propType);
        end
        this.jprop.setType(propType);

        % Prepare a specific context object for this property
        if strcmpi(propTypeStr,'logical')
          %TODO - FIXME
          context = editor.CONTEXT;
          this.jprop.setEditorContext(context);
          %renderer = CheckBoxRenderer;
          %renderer.setHorizontalAlignment(javax.swing.SwingConstants.CENTER);
          %com.jidesoft.grid.CellRendererManager.registerRenderer(propType, renderer, context);     
          
        else
          context = com.jidesoft.grid.EditorContext(this.jprop.getName);
          this.jprop.setEditorContext(context);

          % Register a unique cell renderer so that each property can be modified seperately
          %renderer = com.jidesoft.grid.CellRendererManager.getRenderer(propType, prop.getEditorContext);
          this.renderer = com.jidesoft.grid.ContextSensitiveCellRenderer;
          com.jidesoft.grid.CellRendererManager.registerRenderer(propType, this.renderer, context);
          
          if (isa(get(this.jprop,'Value'),'java.awt.Color'))
            this.renderer.setBackground(get(this.jprop,'Value'));
          else
            this.renderer.setBackground(java.awt.Color.white);
          end
          this.renderer.setHorizontalAlignment(direction);
          %renderer.setHorizontalTextPosition(direction);          
          
        end
        
        % Update the property's cell editor
        try editor.setHorizontalAlignment(direction); catch, end
        try editor.getTextField.setHorizontalAlignment(direction); catch, end
        try editor.getComboBox.setHorizontalAlignment(direction); catch, end

%         % Set limits on unsigned int values
%         try
%           if strcmpi(propTypeStr,'uint32')
%             %pause(0.01);
%             editor.setMinInclusive(java.lang.Integer(0));
%             editor.setMinExclusive(java.lang.Integer(-1));
%             editor.setMaxExclusive(java.lang.Integer(intmax));
%             editor.setMaxInclusive(java.lang.Integer(intmax));
%           end
%         catch
%             % ignore
%         end
        com.jidesoft.grid.CellEditorManager.registerEditor(propType, editor, context);
    end  % alignProp
    
        
  end
    
  methods (Access = {?PropPane})
    %%
    function jprop = getJavaProp(this, propName, isEditable)

      if (exist('isEditable','var'))
        this.isEditable = isEditable;
      end
      
      this.propName = propName;
      this.String   = split(propName,'.');
      this.String   = this.getFieldLabel(this.String{end});

      if (~isempty(this.jprop))
        this.jprop.setName(this.String);
        this.jprop.setExpanded(true);      
        this.jprop.setEditable(this.isEditable);
        jprop = this.jprop;
        return;
      end
      
      % Create a new property with the chosen label
      jprop = javaObjectEDT(com.jidesoft.grid.DefaultProperty);  % UNDOCUMENTED internal MATLAB component
      jprop.setName(this.String);
      jprop.setExpanded(true);      
      jprop.setEditable(this.isEditable);
      this.jprop = jprop;
      
      % Set property value and editor model
      switch (this.type)
        
        case 'signed'
          jprop.setValue(this.value_disp);
          editor = this.getSpinnerEditor();
          this.alignProp(editor, 'int32');
          
        case 'unsigned'
          jprop.setValue(this.value_disp);
          editor = this.getSpinnerEditor();
          this.alignProp(editor, 'uint32');
          
        case 'double'
          jprop.setValue(this.value_disp);
          editor = this.getSpinnerEditor();
          this.alignProp(editor, 'double');
          
        case 'boolean'
          jprop.setValue(this.value_disp);
          this.alignProp(com.jidesoft.grid.BooleanCheckBoxCellEditor, 'logical');
          
        case 'folder'
          jprop.setValue(this.value_disp);
          this.alignProp(com.jidesoft.grid.FolderCellEditor);
          
        case 'file'
          jprop.setValue(this.value_disp);
          this.alignProp(com.jidesoft.grid.FileCellEditor);
          
        case 'ipaddress'
          jprop.setValue(this.value_disp);
          this.alignProp(com.jidesoft.grid.IPAddressCellEditor);
          
%         case 'password'
%           jprop.setValue(this.value_disp);
%           this.alignProp(com.jidesoft.grid.PasswordCellEditor);
          
        case 'color'
          jprop.setValue(this.value_disp);
          editor = com.jidesoft.grid.ColorCellEditor();
          editor.getComboBox.setEditable(false);
          this.alignProp(editor, 'java.awt.Color');
          
        case 'font'
          jprop.setValue(this.value_disp);
          this.alignProp(com.jidesoft.grid.FontCellEditor);
          
        case 'date'
          jprop.setValue(this.value_disp);
          dateModel = com.jidesoft.combobox.DefaultDateModel;
          dateFormat = java.text.SimpleDateFormat('dd/MM/yyyy');
          dateModel.setDateFormat(dateFormat);
          editor = com.jidesoft.grid.DateCellEditor(dateModel, 1);
          this.alignProp(editor, 'java.util.Date');
          try jprop.setValue(dateFormat.parse(jprop.getValue)); catch, end
              
        case {'struct', 'branch'}   % sub-properties branch
          jprop.setValue('');
          jprop.setEditable(false);
          this.alignProp();

        case 'matrix'   % sub-properties branch
          jprop.setValue(this.value_disp);
          jprop.setEditable(false);
          this.alignProp();
          
        case 'list'
          cbIsEditable = false;
          if isempty(this.value_disp{end})
            cbIsEditable = true;
            editor = com.jidesoft.grid.ListComboBoxCellEditor(this.value_disp(1:end-1));
          else
            editor = com.jidesoft.grid.ListComboBoxCellEditor(this.value_disp);
          end
          try 
            editor.getComboBox.setEditable(cbIsEditable);
            if (ismethod(this.value,'getString'))
              jprop.setValue(this.value.getString());
            else
              jprop.setValue(char(this.value));
            end
          catch, end
          this.alignProp(editor);
          
        case 'uigetdir'
          this.editor = @(val,name) this.uigetdir(val,name);
          jprop.setValue(this.value_disp);
          jprop.setEditable(false); 
          this.alignProp();

        case 'uigetfile'
          if iscell(this.value)
            this.multiselect = 'on';
            this.value = this.value(:);
          end
          this.editor = @(val,name) this.uigetfile(this.filefilter, name, val, this.fileroot, this.multiselect);
          jprop.setValue(this.value_disp);
          jprop.setEditable(false); 
          this.alignProp();           

        otherwise
          jprop.setValue(this.value_disp);
          this.alignProp();  % treat as a simple text field
      end

      % Add callbacks for property-change events
      if this.isEditable
        hprop = handle(jprop, 'CallbackProperties');
        set(hprop, 'PropertyChangeCallback', @this.propUpdatedCallback);
      end
      
    end
    
    %%
    function openEditor(this)
      
      % Only open table on non-editable fields
      if ~get(this.jprop,'Editable')

        % Custom editor
        if ~isempty(this.editor)

          newValue = this.editor(this.value, this.propName);
          this.value = newValue;

          if (iscell(newValue))
            this.value = newValue(:);
            [this.value_disp, this.description] = this.getMatrixString(this.value);
            this.jprop.setValue(this.value_disp);

          else
            this.jprop.setValue(newValue);
          end
          
          notify(this, 'DataUpdate');
          
        % Table edit for array types
        elseif this.isMatrix
          this.openTable();

        else
          % jide editor activates automatically
          
        end

      end             
      
    end
    
    
    %% Update data in a popup table
    function openTable(this)

      titleStr    = this.String;
      figTitleStr = [titleStr, ' data'];
      hFig = figure('NumberTitle','off', 'Name', figTitleStr, 'Menubar','none', 'Toolbar','none', 'WindowStyle', 'modal');
      pos  = get(hFig, 'Position');
      data = this.value;
      try
        if isrow(data)
          data = data';
        end

        if isvector(data)
          set(hFig, 'Position', [pos(1) pos(2) 218 pos(4)]);
          mtable = createTable(hFig, {titleStr}, data);
        else
          headers = num2cell(1:size(data,2));
          headers = cellfun(@num2str, headers, 'UniformOutput', false);
          width   = 10 + 70*numel(headers);
          set(hFig, 'Position', [pos(1) pos(2) max(218,width) pos(4)]);
          mtable  = createTable(hFig, headers, data);
        end
        set(mtable,'DataChangedCallback',@this.tableDataUpdatedCallback);
          
      catch ME
        getReport(ME)
        delete(hFig);
        errMsg = {'Editing this data requires Yair Altman''s Java-based data table (createTable) utility from the Matlab File Exchange.', ...
                  ' ', 'If you have already downloaded and unzipped createTable, then please ensure that it is on the Matlab path.'};
        warndlg(errMsg);
      end
      
    end  % updateDataInPopupTable
    
    
  end
  
  methods (Static)


    %%
    function [str, desc] = getMatrixString(matrix)
      desc = '';
      if (isnumeric(matrix) && isrow(matrix))
        str  = mat2str(matrix);
        desc = str;
      else
        str  = regexprep(sprintf('%dx',size(matrix)),{'^(.)','x$'},{'<$1','> '});
        str  = [str, class(matrix), ' array'];
        
        if (isnumeric(matrix) || islogical(matrix))
          desc = num2str(matrix);
          desc = [repmat(' ',size(desc,1)), ...
                  desc, ...
                  repmat(' ',size(desc,1))];
          desc(1)   = '[';
          desc(end) = ']';
          desc = cellstr(desc);
          
        elseif (iscellstr(matrix))
          desc = matrix(:);
        end
      end      

    end
    
    
    %% Return java.lang.Class instance corresponding to the Matlab type
    function jclass = javaclass(mtype, ndims)
      % Input arguments:
      % mtype:
      %    the MatLab name of the type for which to return the java.lang.Class
      %    instance
      % ndims:
      %    the number of dimensions of the MatLab data type
      %
      % See also: class

      % Copyright 2009-2010 Levente Hunyadi
      % Downloaded from: http://www.UndocumentedMatlab.com/files/javaclass.m

      validateattributes(mtype, {'char'}, {'nonempty','row'});
      if nargin < 2
        ndims = 0;
      else
        validateattributes(ndims, {'numeric'}, {'nonnegative','integer','scalar'});
      end

      if ndims == 1 && strcmp(mtype, 'char')  % a character vector converts into a string
        jclassname = 'java.lang.String';
      elseif ndims > 0
        jclassname = javaarrayclass(mtype, ndims);
      else
        % The static property .class applied to a Java type returns a string in
        % MatLab rather than an instance of java.lang.Class. For this reason,
        % use a string and java.lang.Class.forName to instantiate a
        % java.lang.Class object; the syntax java.lang.Boolean.class will not do so
        switch mtype
          case 'logical'  % logical vaule (true or false)
            jclassname = 'java.lang.Boolean';
          case 'char'  % a singe character
            jclassname = 'java.lang.Character';
          case {'int8','uint8'}  % 8-bit signed and unsigned integer
            jclassname = 'java.lang.Byte';
          case {'int16','uint16'}  % 16-bit signed and unsigned integer
            jclassname = 'java.lang.Short';
          case {'int32','uint32'}  % 32-bit signed and unsigned integer
            jclassname = 'java.lang.Integer';
          case {'int64','uint64'}  % 64-bit signed and unsigned integer
            jclassname = 'java.lang.Long';
          case 'single'  % single-precision floating-point number
            jclassname = 'java.lang.Float';
          case 'double'  % double-precision floating-point number
            jclassname = 'java.lang.Double';
          case 'cellstr'  % a single cell or a character array
            jclassname = 'java.lang.String';
          otherwise
            jclassname = mtype;
            %error('java:javaclass:InvalidArgumentValue', ...
            %    'MatLab type "%s" is not recognized or supported in Java.', mtype);
        end
      end
      % Note: When querying a java.lang.Class object by name with the method
      % jclass = java.lang.Class.forName(jclassname);
      % MatLab generates an error. For the Class.forName method to work, MatLab
      % requires class loader to be specified explicitly.
  %     jclass = java.lang.Class.forName(jclassname, true, java.lang.Thread.currentThread().getContextClassLoader());
      jclass = java.lang.Class.forName(jclassname, true, get(java.lang.Thread.currentThread(),'ContextClassLoader'));
    end  % javaclass
    
    
    % Return the type qualifier for a multidimensional Java array
    function jclassname = javaarrayclass(mtype, ndims)
        switch mtype
            case 'logical'  % logical array of true and false values
                jclassid = 'Z';
            case 'char'  % character array
                jclassid = 'C';
            case {'int8','uint8'}  % 8-bit signed and unsigned integer array
                jclassid = 'B';
            case {'int16','uint16'}  % 16-bit signed and unsigned integer array
                jclassid = 'S';
            case {'int32','uint32'}  % 32-bit signed and unsigned integer array
                jclassid = 'I';
            case {'int64','uint64'}  % 64-bit signed and unsigned integer array
                jclassid = 'J';
            case 'single'  % single-precision floating-point number array
                jclassid = 'F';
            case 'double'  % double-precision floating-point number array
                jclassid = 'D';
            case 'cellstr'  % cell array of strings
                jclassid = 'Ljava.lang.String;';
            otherwise
                jclassid = ['L' mtype ';'];
                %error('java:javaclass:InvalidArgumentValue', ...
                %    'MatLab type "%s" is not recognized or supported in Java.', mtype);
        end
        jclassname = [repmat('[',1,ndims), jclassid];
    end  % javaarrayclass
        
  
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
          if numel(fileroot)
            starti = numel(fileroot) + 2;
          else
            starti = 1;
          end
          file = file(starti:end);
          return;
        end
        
      % multiple files
      elseif (iscell(f))
        f = cellfun(@(x) fullfile(p,x), f(:), 'UniformOutput', false);
        if (startsWith(f{1},fileroot))
          if numel(fileroot)
            starti = numel(fileroot) + 2;
          else
            starti = 1;
          end
          file = cellfun(@(x) x(starti:end), f, 'UniformOutput', false);
          return;
        end
      end
      file = filename;              
    end    
    
    
    % Get a normalized field label (see also checkFieldName() below)
    function field_label = getFieldLabel(field_name)
        field_label = regexprep(field_name, '__(.*)', ' ($1)');
        field_label = strrep(field_label,'_',' ');
        field_label(1) = upper(field_label(1));
    end    
  end
    
end