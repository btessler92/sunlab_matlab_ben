classdef PropertiesTable < handle

  properties (SetAccess = private)
    Params      = struct();     % Access values
    hPropsPane  = [];           % handle to panel
    isok        = false;        % ok resp from modal dialogue
  end
  
  properties (Access = private)
    Parent      = [];
    jPropsPane  = [];
    PropsList   = [];
    hgrid       = [];
    btnOK       = [];
%     PropsHash   = [];
  end
  
  methods
    function this = PropertiesTable(varargin)
      %% Constructor
      %   this = PropertiesTable(params [,figtitle [, figpos]])
      %   this = PropertiesTable(parent, params)
      
      
      %% Decode Polymorphic calls 
      
      % Parent supplied, embedded panel      
      if numel(varargin) && ishandle(varargin{1})
        this.Parent = varargin{1};
        if numel(varargin) > 1
          this.Params = varargin{2};
        else
          return;
        end
        
      % Modal dialogue
      else
        figName = 'Application properties';
        figPos  = [300,200,500,500];
        
        % Parameter supplied
        if numel(varargin)
          this.Params = varargin{1};

          % optional fig title
          if numel(varargin) > 1
            figName = varargin{2};
          end

          % optional fig position
          if numel(varargin) > 2
            figPos = varargin{3};
          end

        % Demo (Empty)
        else
          this.Params = PropertiesTable.demoParameters;
        end

        % Dialog figure
        this.Parent = figure( ...
                        'NumberTitle',  'off', ...
                        'Name',         figName, ...
                        'Units',        'pixel', ...
                        'Pos',          figPos, ...
                        'Menu',         'none', ...
                        'Toolbar',      'none', ...
                        'Tag',          'fpropertiesGUI', ...
                        'WindowStyle',  'modal', ...
                        'Visible',      'on' ...
                      );
                    
        % Add the bottom action buttons
        % FIXME: update position to make it dynamic
        posOK       = [20,5,60,30];
        posCancel   = [figPos(3)-80,5,60,30];
        this.btnOK  = uicontrol('String','OK',     'Units','pixel', 'Pos', posOK,     'Tag', 'btOK',     'Callback', @this.btOK_Callback);
        btCancel    = uicontrol('String','Cancel', 'Units','pixel', 'Pos', posCancel, 'Tag', 'btCancel', 'Callback', @(h,e)close(this.Parent));
        
      end
      
      %% Initialize
      
      % Accept any object having data fields/properties
      try
          this.Params = get(this.Params);
      catch
          oldWarn = warning('off','MATLAB:structOnObject');
          this.Params = struct(this.Params);
          warning(oldWarn);
      end

      % Init JIDE
      com.mathworks.mwswing.MJUtilities.initJIDE;
      
      this.init();
      this.checkProps();
      
      % modal dialog
      if (~isempty(this.btnOK))
        waitfor(this.Parent);
      end
      
    end
  end
    
  
  methods (Static)

    % Prepare a list of some parameters for demo mode
    function parameters = demoParameters
        parameters.floating_point_property = pi;
        parameters.signed_integer_property = int16(12);
        parameters.unsigned_integer_property = uint16(12);
        parameters.flag_property = true;
        parameters.file_property = mfilename('fullpath');
        parameters.folder_property = pwd;
        parameters.text_property = 'Sample text';
        parameters.fixed_choice_property = {'Yes','No','Maybe', 'No'};
        parameters.editable_choice_property = {'Yes','No','Maybe','', {3}};  % editable if the last cell element is ''
        parameters.date_property = java.util.Date;  % today's date
        parameters.another_date_property = now-365;  % last year
        parameters.time_property = datestr(now,'HH:MM:SS');
        parameters.password_property = '*****';
        parameters.IP_address_property = '10.20.30.40';
        parameters.my_category.width = 4;
        parameters.my_category.height = 3;
        parameters.my_category.and_a_subcategory.is_OK = true;
        parameters.numeric_array_property = [11,12,13,14];
        parameters.numeric_matrix = magic(5);
        parameters.logical_matrix = true(2,5);
        parameters.mixed_data_matrix = {true,'abc',pi,uint8(123); false,'def',-pi,uint8(64)};
        parameters.cell_array_property  = {1,magic(3),'text',-4};
        parameters.color_property = java.awt.Color(0.4,0.5,0.6);
        parameters.another_color_property = java.awt.Color.red;
        parameters.font_property = java.awt.Font('Arial', java.awt.Font.BOLD, 12);
        try parameters.class_object_property = matlab.desktop.editor.getActive; catch, end
        
        % Advanced Props
        parameters.AdvancedProp.float_spinner = ...
          AdvancedProp('type','float','value',exp(1),'decimals',2,...
                       'min',-pi,'max',2*pi,'step',0.02);        

        parameters.AdvancedProp.uigetdir = ...
          AdvancedProp('type','uigetdir','value',pwd);        

        parameters.AdvancedProp.uigetfile = ...
          AdvancedProp('type','uigetfile','value',mfilename('fullpath'));        

        [filepath, filename] = fileparts(mfilename('fullpath'));
        parameters.AdvancedProp.uigetfile_plus = ...
          AdvancedProp('type','uigetfile','value',[filename,'.m'],'filefiler','*.m','fileroot',filepath,'multiselect','on');        
        
    end  % demoParameters
    
  end
  
  methods (Access = private)
    
    % Initialize object
    function init(this)

      % Prepare the list of properties
      oldWarn = warning('off','MATLAB:hg:JavaSetHGProperty');
      warning off MATLAB:hg:PossibleDeprecatedJavaSetHGProperty
      isEditable = true; %=nargin < 1;
      this.PropsList = this.preparePropsList(this.Params, isEditable, @this.propUpdatedCallback);      
      warning(oldWarn);

      % Replace all AdvancedProp with actual values
      this.Params = this.de_advancedprops(this.Params);
      
      % Prepare a properties table that contains the list of properties
      model = javaObjectEDT(com.jidesoft.grid.PropertyTableModel(this.PropsList));
      model.expandAll();

      % Prepare the properties table (grid)
      grid = javaObjectEDT(com.jidesoft.grid.PropertyTable(model));
      grid.setShowNonEditable(grid.SHOW_NONEDITABLE_BOTH_NAME_VALUE);
      %set(handle(grid.getSelectionModel,'CallbackProperties'), 'ValueChangedCallback', @propSelectedCallback);
      com.jidesoft.grid.TableUtils.autoResizeAllColumns(grid);
      %com.jidesoft.grid.TableUtils.autoResizeAllRows(grid);
      grid.setRowHeight(19);  % default=16; autoResizeAllRows=20 - we need something in between

      % Auto-end editing upon focus loss
      grid.putClientProperty('terminateEditOnFocusLost',true);

      % Set the component's position
      pos = getpixelposition(this.Parent);
      if (~isempty(this.btnOK))
        pos = [5,40,pos(3)-10,pos(4)-50];
      else            
        pos(1:2) = 5;
        pos = pos - [0,0,10,10];
      end

      % Custimize panel
      pane = javaObjectEDT(com.jidesoft.grid.PropertyPane(grid));
      pane.setShowDescription(false);  % YMA: we don't currently have textual descriptions of the parameters, so no use showing an empty box that just takes up GUI space...
      pane.setShowToolBar(false);
      pane.setOrder(2);  % uncategorized, unsorted - see http://undocumentedmatlab.com/blog/advanced-jide-property-grids/#comment-42057
      [this.jPropsPane, this.hPropsPane] = javacomponent(pane, pos, this.Parent);
      set(this.hPropsPane, 'tag', 'hpropertiesGUI');
      set(this.hPropsPane, 'Units', 'norm');

      % Mouse click callback
      this.hgrid = handle(grid, 'CallbackProperties');
      set(this.hgrid, 'MousePressedCallback', @this.MousePressedCallback);
      
      % Align the background colors
      bgcolor = pane.getBackground.getComponents([]);
      try set(this.Parent, 'Color', bgcolor(1:3)); catch, end  % this fails in uitabs - never mind (works ok in stand-alone figures)
      try pane.setBorderColor(pane.getBackground); catch, end  % error reported by Andrew Ness

    end
        
    
    % <OK> button callback function
    function btOK_Callback(this, ~, ~)

      % update uncommitted changes
      if (this.hgrid.isEditing())
        this.hgrid.getCellEditor().stopCellEditing();
        pause(0.02);    % wait for change to be committed
      end  
      
      this.isok = true;
      % Close the window
      try
          close(this.Parent);
      catch
          delete(this.Parent);  % force-close
      end
    end  % btOK_Callback

    
    % Check whether all mandatory fields have been filled, update background color accordingly
    function checkProps(this)

      okEnabled = 'on';
      try propsArray = propsList.toArray(); catch, return; end
      for propsIdx = 1 : length(propsArray)
          if ~this.checkProp(propsArray(propsIdx))
            okEnabled = 'off';
            break;
          end
      end

      % Update the <OK> button's editability state accordingly
      set(this.btnOK, 'Enable', okEnabled);

    end  % checkProps
    
    % Mouse-click callback function
    function MousePressedCallback(this, grid, eventdata)
      
      % Get the clicked location
      clickX    = eventdata.getX;
      clickY    = eventdata.getY;
      ctrlDown  = eventdata.isControlDown;

      % clicked the side-bar
      if clickX <= 20
        return
      end

      if ~eventdata.isMetaDown
        % bail-out if the grid is disabled
        if ~grid.isEnabled,  return;  end

        selectedProp = grid.getSelectedProperty; % which property (java object) was selected
        if ~isempty(selectedProp)
          if ismember('customEditor',fieldnames(get(selectedProp))) && ~get(selectedProp,'Editable')
            
            actualData = [];
            if (ismember('arrayData',fieldnames(get(selectedProp))))
              actualData = get(selectedProp,'arrayData');
            end
            
            if (isempty(actualData))
              actualData = get(selectedProp,'Value');
            end

            if (ctrlDown)
              if (~iscell(actualData))
                actualData = {actualData};
              end
              this.updateDataInPopupTable(selectedProp, actualData);              
            else            
              propName   = char(selectedProp.getName);
              editor     = get(selectedProp,'customEditor');
              newValue   = editor(actualData, propName);
              propName   = PropertiesTable.getRecursivePropName(selectedProp); % get the property name
              eval(['this.Params.' propName ' = newValue;']);  % this deals with multilevel structs

              if (iscell(newValue))
                set(selectedProp,'ArrayData',newValue);
                desc = regexprep(sprintf('%dx',size(newValue)),{'^(.)','x$'},{'<$1',['> ' class(newValue) ' array']});
                selectedProp.setValue(desc);
              else
                selectedProp.setValue(newValue);
                set(selectedProp,'ArrayData',[]);
              end
            end
            
          elseif ismember('arrayData',fieldnames(get(selectedProp))) && ~get(selectedProp,'Editable')
            % Get the current data and update it
            actualData = get(selectedProp,'ArrayData');
            if (~isstruct(actualData))
              this.updateDataInPopupTable(selectedProp, actualData);
            end

          % Update a scalar as a table (to expand it into an array)
          elseif (ctrlDown)
            actualData = get(selectedProp,'Value');
            this.updateDataInPopupTable(selectedProp, actualData);              
          end
        end
      end
      
    end %Mouse pressed

    
    % Update data in a popup table
    function updateDataInPopupTable(this, selectedProp, data)
      titleStr    = char(selectedProp.getName);
      figTitleStr = [titleStr, ' data'];
      hFig = figure('NumberTitle','off', 'Name', figTitleStr, 'Menubar','none', 'Toolbar','none', 'WindowStyle', 'modal');
      pos  = get(hFig, 'Position');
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
          datatype = class(data);
          set(mtable,'DataChangedCallback',{@this.tableDataUpdatedCallback,selectedProp});
          
      catch ME
          getReport(ME)
          delete(hFig);
          errMsg = {'Editing this data requires Yair Altman''s Java-based data table (createTable) utility from the Matlab File Exchange.', ...
                    ' ', 'If you have already downloaded and unzipped createTable, then please ensure that it is on the Matlab path.'};
          warndlg(errMsg);
      end
    end  % updateDataInPopupTable
    
    % User updated the data in the popup table
    function tableDataUpdatedCallback(this, mtable, ~, selectedProp)
      
      orgData = get(selectedProp,'ArrayData');
      
      % Get the latest data
      updatedData = cell(mtable.Data);

      if (isnumeric(orgData))
        % Allow manual data entry in cell 1
        if (ischar(updatedData{1}))
          if (any(ismember(':[',updatedData{1})))
            try 
              newData = eval(updatedData{1});
              mtable.setData(num2cell(newData(:)));
              disp('r1');
              return;
            catch              
            end
          end          
        end
      end

      % convert string to numbers
      for ii = 1:numel(updatedData)
        
        % FIXME: temporary patch for error when inserting new data
        if (ii > numel(orgData))
          ii_ = numel(orgData);
        else
          ii_ = ii;
        end
        
        if (iscell(orgData))
          orgval = orgData{ii_};
        else
          orgval = orgData(ii_);
        end
        
        if (isnumeric(orgval))
          if (ischar(updatedData{ii}))
            updatedData{ii} = str2double(updatedData{ii});
            [r,c] = ind2sub(size(updatedData),ii);
            jtable = mtable.getTable;
            jtable.setValueAt(updatedData{ii},r-1,c-1);
%             mtable.setData(updatedData);
            return
          elseif (~isnumeric(updatedData{ii}) && ~islogical(updatedData{ii}))
            updatedData{ii} = 0;
            [r,c] = ind2sub(size(updatedData),ii);
            jtable = mtable.getTable;
            jtable.setValueAt(updatedData{ii},r-1,c-1);
%             mtable.setData(updatedData);
            return;
          end
        end
      end

      if (~iscell(orgData))
        updatedData = cell2mat(updatedData);
      end

      propName = PropertiesTable.getRecursivePropName(selectedProp); % get the property name

      if (isempty(orgData) || isrow(orgData) || isscalar(orgData))
        updatedData = updatedData';
      end

      set(selectedProp,'ArrayData',updatedData); % update the appdata of the
      if numel(updatedData) > 1

        % Update the displayed value in the properties GUI
        dataClass = class(updatedData);
        if (isrow(updatedData) && isnumeric(updatedData))
          value = mat2str(updatedData);
        else
          value = regexprep(sprintf('%dx',size(updatedData)),{'^(.)','x$'},{'<$1',['> ' dataClass ' array']});
        end

        set(selectedProp,'Type',PropertiesTable.javaclass('char'),'Editable',false);
        this.alignProp(selectedProp);

      % We end up with scalar value, treat as scalar    
      else
        value = updatedData;
        set(selectedProp,'Type',PropertiesTable.javaclass(class(updatedData)),'Editable',true);
      end

      % set(selectProp,'value',value);
      selectedProp.setValue(value); % update the table

      % Update the display
      this.checkProps();

      % Refresh the GUI
      try this.jPropsPane.repaint; catch; end    

      % Update the local mirror
      eval(['this.Params.' propName ' = updatedData;']);  % this deals with multilevel structs

    end  % tableDataUpdatedCallback

        
    % Property updated callback function
%     function propUpdatedCallback(this, prop, eventData, propName, fileData)
    function propUpdatedCallback(this, prop, eventData, propName, custom_callback)
      
      try if strcmpi(char(eventData.getPropertyName),'parent'),  return;  end;  catch, end

      % Bail out if arriving from tableDataUpdatedCallback
      try
        s = dbstack;
        if strcmpi(s(2).name, 'tableDataUpdatedCallback')
          return;
        end
      catch
          % ignore
      end

      % Get the updated property value
      propValue = get(prop,'Value');
      if isjava(propValue)
        if isa(propValue,'java.util.Date')
          sdf = java.text.SimpleDateFormat('MM-dd-yyyy');
          propValue = datenum(sdf.format(propValue).char);  %#ok<NASGU>
        elseif isa(propValue,'java.awt.Color')
          propValue = propValue.getColorComponents([])';  %#ok<NASGU>
        else
          propValue = char(propValue);  %#ok<NASGU>
        end
      end

      % Get the actual recursive propName
      propName = PropertiesTable.getRecursivePropName(prop, propName);

      % Find if the original item was a cell array and the mirror accordingly
      items = strread(propName,'%s','delimiter','.');
      if ~isempty(this.Params)
        cpy = this.Params;
        for idx = 1 : length(items)
          % This is for dealing with structs with multiple levels...
          [flag, index] = PropertiesTable.CheckStringForBrackets(items{idx});
          if flag
            cpy = cpy(index);
          else
            if isfield(cpy,items{idx})
              cpy = cpy.(items{idx});
            else
              return
            end
          end
        end
        
        if iscell(cpy)
          propValue = PropertiesTable.UpdateCellArray(cpy, propValue);
        end
      end

      % For items with .(N) in the struct -> remove from path for eval      
      if get(prop,'Editable')
        propName = regexprep(propName,'\.(','(');
        eval(['this.Params.' propName ' = propValue;']);  % this deals with multilevel structs
      end

      % Update the display
      this.checkProps();
      try this.PropsPane.repaint; catch; end
      
      % execute custom callback      
      if (exist('custom_callback','var'))
        custom_callback(propValue);
      end     
      
    end  % propUpdatedCallback
    
    
  end
    
  methods (Static = true, Access = private)
    
    % Update field backgrounds
    function isOk = checkProp(prop)
      isOk = true;
      oldWarn = warning('off','MATLAB:hg:JavaSetHGProperty');
      warning off MATLAB:hg:PossibleDeprecatedJavaSetHGProperty
      propName = PropertiesTable.getPropName(prop);
      renderer = com.jidesoft.grid.CellRendererManager.getRenderer(get(prop,'Type'), get(prop,'EditorContext'));
      warning(oldWarn);
      mandatoryFields = {};  % TODO - add the mandatory field-names here
      if any(strcmpi(propName, mandatoryFields)) && isempty(get(prop,'Value'))
        propColor = java.awt.Color.yellow;
        isOk = false;
      elseif ~prop.isEditable
        %propColor = java.awt.Color.gray;
        %propColor = renderer.getBackground();
        propColor = java.awt.Color.white;
      else
        propColor = java.awt.Color.white;
      end
      renderer.setBackground(propColor);
    end  % checkProp
      
  
    % Prepare a list of properties: this decides how each type of values are edited
    function propsList = preparePropsList(parameters, isEditable, propUpdatedCallback)
      propsList = java.util.ArrayList();

      % Convert a class object into a struct
      if isobject(parameters)
        parameters = struct(parameters);
      end

      % Prepare a dynamic list of properties, based on the struct fields
      if isstruct(parameters) && ~isempty(parameters)
        %allParameters = parameters(:);  % convert ND array => 3D array
        if ndims(parameters) > 3
          allParameters = reshape(parameters, size(parameters,1),size(parameters,2),[]);
        else
          allParameters = parameters;
        end
        numParameters = numel(allParameters);
        if numParameters > 1
          for zIdx = 1 : size(allParameters,3)
            for colIdx = 1 : size(allParameters,2)
              for rowIdx = 1 : size(allParameters,1)
                parameters = allParameters(rowIdx,colIdx,zIdx);
                field_name = '';
                field_label = sprintf('(%d,%d,%d)',rowIdx,colIdx,zIdx);
                field_label = regexprep(field_label,',1\)',')');  % remove 3D if unnecesary
                newProp = PropertiesTable.newProperty(parameters, field_name, field_label, isEditable, '', '', propUpdatedCallback);
                propsList.add(newProp);
              end
            end
          end
        else
          % Dynamically (generically) inspect all the fields and assign corresponding props
          field_names = fieldnames(parameters);
          for field_idx = 1 : length(field_names)
            arrayData = [];
            field_name = field_names{field_idx};
            value = parameters.(field_name);
            field_label = PropertiesTable.getFieldLabel(field_name);
            %if numParameters > 1,  field_label = [field_label '(' num2str(parametersIdx) ')'];  end
            field_description = '';  % TODO
            type = 'string';
            if isempty(value)
              type = 'string';  % not really needed, but for consistency
            elseif isa(value,'AdvancedProp')
              type  = 'AdvancedProp';
            elseif isa(value,'java.awt.Color')
              type = 'color';
            elseif isa(value,'java.awt.Font')
              type = 'font';

            elseif isenum(value)
              type = arrayfun(@char, enumeration(value), 'UniformOutput', false);

            elseif isnumeric(value)
              if numel(value)==1
                if isa(value,'uint') || isa(value,'uint8') || isa(value,'uint16') || isa(value,'uint32') || isa(value,'uint64')
                  type = 'unsigned';
                elseif isinteger(value)
                  type = 'signed';
                else
                  type = 'float';
                end
              else % a vector or a matrix
                arrayData = value;
                if isrow(arrayData)
                  value = mat2str(arrayData);
                else
                  value = regexprep(sprintf('%dx',size(value)),{'^(.)','x$'},{'<$1','> numeric array'});
                end
              end
              
            elseif islogical(value)
              if numel(value)==1
                % a single value
                type = 'boolean';
              else % an array of boolean values
                arrayData = value;
                value = regexprep(sprintf('%dx',size(value)),{'^(.)','x$'},{'<$1','> logical array'});
              end
              
            elseif ischar(value)
              if exist(value,'dir')
                type = 'folder';
                value = java.io.File(value);
              elseif exist(value,'file')
                type = 'file';
                value = java.io.File(value);
              elseif value(1)=='*'
                type = 'password';
              elseif sum(value=='.')==3
                type = 'IPAddress';
              else
                type = 'string';
                if length(value) > 50
                    value(51:end) = '';
                    value = [value '...']; %#ok<AGROW>
                end
              end
            elseif iscell(value) 
              type = value;  % editable if the last cell element is ''
              if size(value,1)==1 || size(value,2)==1
                % vector - treat as a drop-down (combo-box/popup) of values
                if ~iscellstr(value)
                  type = value;
                  for ii=1:length(value)
                    if isnumeric(value{ii})  % if item is numeric -> change to string for display.
                      type{ii} = num2str(value{ii});
                    else
                      type{ii} = value{ii};
                    end
                  end
                end
              else  % Matrix - use table popup
                arrayData = value;
                value = regexprep(sprintf('%dx',size(value)),{'^(.)','x$'},{'<$1','> cell array'});
              end                  
            elseif isa(value,'java.util.Date')
              type = 'date';
            elseif isa(value,'java.io.File')
              if value.isFile
                type = 'file';
              else  % value.isDirectory
                type = 'folder';
              end
            elseif isobject(value)
              oldWarn = warning('off','MATLAB:structOnObject');
              value = struct(value);
              warning(oldWarn);
            elseif ~isstruct(value)
              value = strtrim(regexprep(evalc('disp(value)'),' +',' '));
            end
            parameters.(field_name) = value;  % possibly updated above
            newProp = PropertiesTable.newProperty(parameters, field_name, field_label, isEditable, type, field_description, propUpdatedCallback);
            propsList.add(newProp);
            
            % Save the array as a new property of the object
            if ~isempty(arrayData)
              try
                set(newProp,'arrayData',arrayData)
              catch
                %setappdata(hProp,'UserData',propName)
                hp = schema.prop(handle(newProp),'arrayData','mxArray'); %#ok<NASGU>
                set(handle(newProp),'arrayData',arrayData)
              end
              newProp.setEditable(false);
            else
              if (strcmp(type,'AdvancedProp'))
                value = value.value;
              end
              try
                set(newProp,'arrayData',value)
              catch
                %setappdata(hProp,'UserData',propName)
                hp = schema.prop(handle(newProp),'arrayData','mxArray'); %#ok<NASGU>
                set(handle(newProp),'arrayData',value)
              end
            end
          end
        end
      else
        % You can also use direct assignments, instead of the generic code above. For example:
        % (Possible property types: signed, unsigned, float, file, folder, text or string, color, IPAddress, password, date, boolean, cell-array of strings)
        propsList.add(newProperty(parameters, 'flag_prop_name',   'Flag value:',     isEditable, 'boolean',            'Turn this on if you want to make extra plots', propUpdatedCallback));
        propsList.add(newProperty(parameters, 'float_prop_name',  'Boolean prop',    isEditable, 'float',              'description 123...',   propUpdatedCallback));
        propsList.add(newProperty(parameters, 'string_prop_name', 'My text msg:',    isEditable, 'string',             'Yaba daba doo',        propUpdatedCallback));
        propsList.add(newProperty(parameters, 'int_prop_name',    'Now an integer',  isEditable, 'unsigned',           '123 456...',           propUpdatedCallback));
        propsList.add(newProperty(parameters, 'choice_prop_name', 'And a drop-down', isEditable, {'Yes','No','Maybe'}, 'no description here!', propUpdatedCallback));
      end
    end  % preparePropsList  

    
    % Prepare a data property
    function prop = newProperty(dataStruct, propName, label, isEditable, dataType, description, propUpdatedCallback)
        % Auto-generate the label from the property name, if the label was not specified
        if isempty(label)
          label = PropertiesTable.getFieldLabel(propName);
        end

        % Create a new property with the chosen label
        prop = javaObjectEDT(com.jidesoft.grid.DefaultProperty);  % UNDOCUMENTED internal MATLAB component
        prop.setName(label);
        prop.setExpanded(true);

        % Set the property to the current patient's data value
        try
          thisProp = dataStruct.(propName);
        catch
          thisProp = dataStruct;
        end
        origProp = thisProp;
        model    = [];
        editor   = [];
        if isstruct(thisProp)  %hasProperties(thisProp)
          % Accept any object having data fields/properties
          try
            thisProp = get(thisProp);
          catch
            oldWarn = warning('off','MATLAB:structOnObject');
            thisProp = struct(thisProp);
            warning(oldWarn);
          end

          % Parse the children props and add them to this property
          %summary = regexprep(evalc('disp(thisProp)'),' +',' ');
          %prop.setValue(summary);  % TODO: display summary dynamically
          if numel(thisProp) < 2
            prop.setValue('');
          else
            sz = size(thisProp);
            szStr = regexprep(num2str(sz),' +','x');
            prop.setValue(['[' szStr ' struct array]']);
          end
          prop.setEditable(false);
          children = toArray(PropertiesTable.preparePropsList(thisProp, isEditable, propUpdatedCallback));
          for childIdx = 1 : length(children)
            prop.addChild(children(childIdx));
          end

        elseif isa(thisProp, 'AdvancedProp')
          prop.setValue(thisProp.value);
          
          switch (thisProp.type)
            case {'uigetdir','uigetfile'}
              dataType = 'text';
              prop.setEditable(false); 
              try
                set(prop,'customEditor',prop.editor)
              catch
                hp = schema.prop(handle(prop),'customEditor','MATLAB callback'); %#ok<NASGU>
                set(handle(prop),'customEditor',thisProp.editor)
              end
              
            % assume numeric
            otherwise
              prop.setEditable(isEditable); 
              dataType = thisProp.type;
              if (thisProp.useSpinner)
                model = thisProp.getSpinnerModel();
                editor = com.jidesoft.grid.SpinnerCellEditor(model);
                if (thisProp.setDecimals)
                  s = editor.getSpinner;
                  e = s.getEditor();
                  f = e.getFormat();
                  f.setMaximumFractionDigits(thisProp.decimals);
                end
              end
          end
          
        elseif isenum(thisProp)
          prop.setValue(char(thisProp));
          prop.setEditable(isEditable);

        else
          prop.setValue(thisProp);
          prop.setEditable(isEditable);
        end

        % Set property editor, renderer and alignment
        if iscell(dataType)
          % treat this as drop-down values
          % Set the defaults
          firstIndex = 1;
          cbIsEditable = false;
          % Extract out the number of items in the user list
          nItems = length(dataType);
          % Check for any empty items
          emptyItem = find(cellfun('isempty', dataType) == 1);
          % If only 1 empty item found check editable rules
          if length(emptyItem) == 1
            % If at the end - then remove it and set editable flag
            if emptyItem == nItems
              cbIsEditable = true;
              dataType(end) = []; % remove from the drop-down list
            elseif emptyItem == nItems - 1
              cbIsEditable = true;
              dataType(end-1) = []; % remove from the drop-down list
            end
          end

          % Try to find the initial (default) drop-down index
          if ~isempty(dataType)
            if iscell(dataType{end})
              if isnumeric(dataType{end}{1})
                firstIndex = dataType{end}{1};
                dataType(end) = []; % remove the [] from drop-down list
              end
            else
              try
                if ismember(dataType{end}, dataType(1:end-1))
                  firstIndex = find(strcmp(dataType(1:end-1),dataType{end}));
                  dataType(end) = [];
                end
              catch
                  % ignore - possibly mixed data
              end
            end

            % Build the editor
            editor = com.jidesoft.grid.ListComboBoxCellEditor(dataType);
            try editor.getComboBox.setEditable(cbIsEditable); catch, end % #ok<NOCOM>
            %set(editor,'EditingStoppedCallback',{@propUpdatedCallback,tagName,propName});
            PropertiesTable.alignProp(prop, editor);
            try prop.setValue(origProp{firstIndex}); catch, end
          end
        else
          switch lower(dataType)
            case 'signed',
              if isempty(editor)
                model = javax.swing.SpinnerNumberModel(prop.getValue, -intmax, intmax, 1);
                editor = com.jidesoft.grid.SpinnerCellEditor(model);
              end
              PropertiesTable.alignProp(prop, editor, 'int32');
            case 'unsigned',
              if isempty(editor)
                val = max(0, min(prop.getValue, intmax));
                model = javax.swing.SpinnerNumberModel(val, 0, intmax, 1);
                editor = com.jidesoft.grid.SpinnerCellEditor(model);
              end
              PropertiesTable.alignProp(prop, editor, 'uint32');
            case 'float',
              if isempty(editor)
                PropertiesTable.alignProp(prop, com.jidesoft.grid.DoubleCellEditor, 'double');
              else
                PropertiesTable.alignProp(prop, editor, 'double');
              end
            case 'boolean',   PropertiesTable.alignProp(prop, com.jidesoft.grid.BooleanCheckBoxCellEditor, 'logical');
            case 'folder',    PropertiesTable.alignProp(prop, com.jidesoft.grid.FolderCellEditor);
            case 'file',      PropertiesTable.alignProp(prop, com.jidesoft.grid.FileCellEditor);
            case 'ipaddress', PropertiesTable.alignProp(prop, com.jidesoft.grid.IPAddressCellEditor);
            case 'password',  PropertiesTable.alignProp(prop, com.jidesoft.grid.PasswordCellEditor);
            case 'color',     
              %uisetcolor
              PropertiesTable.alignProp(prop, com.jidesoft.grid.ColorCellEditor);
            case 'font',      PropertiesTable.alignProp(prop, com.jidesoft.grid.FontCellEditor);
            case 'text',      PropertiesTable.alignProp(prop);
            case 'time',      PropertiesTable.alignProp(prop);  % maybe use com.jidesoft.grid.FormattedTextFieldCellEditor ?

            case 'date',      dateModel = com.jidesoft.combobox.DefaultDateModel;
              dateFormat = java.text.SimpleDateFormat('dd/MM/yyyy');
              dateModel.setDateFormat(dateFormat);
              editor = com.jidesoft.grid.DateCellEditor(dateModel, 1);
              PropertiesTable.alignProp(prop, editor, 'java.util.Date');
              try
                prop.setValue(dateFormat.parse(prop.getValue));  % convert string => Date
              catch
                % ignore
              end

            otherwise, PropertiesTable.alignProp(prop);  % treat as a simple text field
          end
        end  % for all possible data types

        prop.setDescription(description);
        if ~isempty(description)
          renderer = com.jidesoft.grid.CellRendererManager.getRenderer(prop.getType, prop.getEditorContext);
          renderer.setToolTipText(description);
        end

        % Set the property's editability state
        if prop.isEditable
          % Set the property's label to be black
          prop.setDisplayName(['<html><font color="black">' label]);

          % Add callbacks for property-change events
          hprop = handle(prop, 'CallbackProperties');
          if (isa(thisProp,'AdvancedProp'))
            set(hprop,'PropertyChangeCallback',{propUpdatedCallback,propName,thisProp.callback});
          else
            set(hprop,'PropertyChangeCallback',{propUpdatedCallback,propName});
          end
        else
          % Set the property's label to be gray
          prop.setDisplayName(['<html><font color="gray">' label]);
        end

        PropertiesTable.setPropName(prop,propName);
    end  % newProperty   
    

    % Align a text property to right/left
    function alignProp(prop, editor, propTypeStr, direction)
        persistent propTypeCache
        if isempty(propTypeCache),  propTypeCache = java.util.Hashtable;  end

        if nargin < 2 || isempty(editor),      editor = com.jidesoft.grid.StringCellEditor;  end  %(javaclass('char',1));
        if nargin < 3 || isempty(propTypeStr), propTypeStr = 'cellstr';  end  % => javaclass('char',1)
        if nargin < 4 || isempty(direction),   direction = javax.swing.SwingConstants.RIGHT;  end

        % Set this property's data type
        propType = propTypeCache.get(propTypeStr);
        if isempty(propType)
          propType = PropertiesTable.javaclass(propTypeStr);
          propTypeCache.put(propTypeStr,propType);
        end
        prop.setType(propType);

        % Prepare a specific context object for this property
        if strcmpi(propTypeStr,'logical')
          %TODO - FIXME
          context = editor.CONTEXT;
          prop.setEditorContext(context);
          %renderer = CheckBoxRenderer;
          %renderer.setHorizontalAlignment(javax.swing.SwingConstants.CENTER);
          %com.jidesoft.grid.CellRendererManager.registerRenderer(propType, renderer, context);
        else
          context = com.jidesoft.grid.EditorContext(prop.getName);
          prop.setEditorContext(context);

          % Register a unique cell renderer so that each property can be modified seperately
          %renderer = com.jidesoft.grid.CellRendererManager.getRenderer(propType, prop.getEditorContext);
          renderer = com.jidesoft.grid.ContextSensitiveCellRenderer;
          com.jidesoft.grid.CellRendererManager.registerRenderer(propType, renderer, context);
          renderer.setBackground(java.awt.Color.white);
          renderer.setHorizontalAlignment(direction);
          %renderer.setHorizontalTextPosition(direction);
        end

        % Update the property's cell editor
        try editor.setHorizontalAlignment(direction); catch, end
        try editor.getTextField.setHorizontalAlignment(direction); catch, end
        try editor.getComboBox.setHorizontalAlignment(direction); catch, end

        % Set limits on unsigned int values
        try
          if strcmpi(propTypeStr,'uint32')
            %pause(0.01);
            editor.setMinInclusive(java.lang.Integer(0));
            editor.setMinExclusive(java.lang.Integer(-1));
            editor.setMaxExclusive(java.lang.Integer(intmax));
            editor.setMaxInclusive(java.lang.Integer(intmax));
          end
        catch
            % ignore
        end
        com.jidesoft.grid.CellEditorManager.registerEditor(propType, editor, context);
    end  % alignProp
    

    % Set property name in the Java property reference
    function setPropName(hProp,propName)
      try
        set(hProp,'UserData',propName)
      catch
        %setappdata(hProp,'UserData',propName)
        hp = schema.prop(handle(hProp),'UserData','mxArray'); %#ok<NASGU>
        set(handle(hProp),'UserData',propName)
      end
    end  % setPropName

    
    % Get property name from the Java property reference
    function propName = getPropName(hProp)
      try
        propName = get(hProp,'UserData');
      catch
        %propName = char(getappdata(hProp,'UserData'));
        try
          propName = get(handle(hProp),'UserData');
        catch
          propName = [];
        end
      end
    end  % getPropName

    
    % Get recursive property name
    function propName = getRecursivePropName(prop, propBaseName)
      try
        oldWarn = warning('off','MATLAB:hg:JavaSetHGProperty');
        try prop = java(prop); catch, end
        if nargin < 2
          propName = PropertiesTable.getPropName(prop);
        else
          propName = propBaseName;
        end
        while isa(prop,'com.jidesoft.grid.Property')
          prop = get(prop,'Parent');
          newName = PropertiesTable.getPropName(prop);
          if isempty(newName)
            %% check to see if it's a (1,1)
            displayName = char(prop.getName);
            [flag, index] = PropertiesTable.CheckStringForBrackets(displayName);
            if flag
              propName = sprintf('(%i).%s',index,propName); 
            else                
              break; 
            end
          else
            propName = [newName '.' propName]; %#ok<AGROW>
          end
        end
      catch
        % Reached the top of the property's heirarchy - bail out
        warning(oldWarn);
      end
    end  % getRecursivePropName

        
    % Get a normalized field label (see also checkFieldName() below)
    function field_label = getFieldLabel(field_name)
        field_label = regexprep(field_name, '__(.*)', ' ($1)');
        field_label = strrep(field_label,'_',' ');
        field_label(1) = upper(field_label(1));
    end
    
    
    % Return java.lang.Class instance corresponding to the Matlab type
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

      if ndims == 1 && strcmp(mtype, 'char');  % a character vector converts into a string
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

    
    function [flag, index] = CheckStringForBrackets(str)
        index = [];
        flag = strcmp(str(1),'(') && strcmp(str(end),')');
        if flag
            index = max(str2num(regexprep(str,'[()]','')));  % this assumes it's always (1,N) or (N,1)
        end
    end  % CheckStringForBrackets
    

    % Check to see if a char was truncated on GUI building (>50)
    function output = checkCharFieldForAbreviation(output,mirrorData)
      % This is to replace the ... with the original data
      if ischar(output) && ...       % Is it a char which has been truncated?
              length(output) == 53 && ...
              length(mirrorData) > 50 && ...
              strcmp(output(end-2:end),'...') && ...
              strcmp(output(1:50),mirrorData(1:50))
        output = mirrorData;

      end
    end  % checkCharFieldForAbreviation

    
    function selectedValue = UpdateCellArray(originalData,selectedValue)
        if length(originalData)==length(selectedValue) || ~iscell(selectedValue)
            index=find(strcmp(originalData,selectedValue)==1);
          if iscell(originalData{end})
              originalData{end}={index};
          else
            if index~=1 % If it's not first index then we can save it
              originalData{end+1} = {index};
            end
          end
          selectedValue=originalData;
        else
          selectedValue=originalData;
        end
    end  % UpdateCellArray
    
    function val = de_advancedprops(prop)
      if (isstruct(prop))
        val = structfun(@PropertiesTable.de_advancedprops, prop, 'UniformOutput', false);
      elseif (isa(prop,'AdvancedProp'))
        val = prop.value;        
      else
        val = prop;
      end
    end
    
          
  end

end  %classdef