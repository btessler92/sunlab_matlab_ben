classdef PropPane < handle
%% OO version of propertiesUI from Matlab File Exchange
%
% Dialog mode:
%   ui = PropPane(params [,figtitle [, figpos]])
%
% Embedded mode:
%   ui = PropPane(parent, params)
%
% Demo example:
%     parameters.floating_point_property = pi;
%     parameters.signed_integer_property = int16(12);
%     parameters.unsigned_integer_property = uint16(12);
%     parameters.flag_property = true;
%     parameters.file_property = mfilename('fullpath');
%     parameters.folder_property = pwd;
%     parameters.text_property = 'Sample text';
%     parameters.fixed_choice_property = {'Yes','No','Maybe', 'No'};
%     parameters.editable_choice_property = {'Yes','No','Maybe','', {3}};  % editable if the last cell element is ''
%     parameters.date_property = java.util.Date;  % today's date
%     parameters.another_date_property = now-365;  % last year
%     parameters.time_property = datestr(now,'HH:MM:SS');
%     parameters.password_property = '*****';
%     parameters.IP_address_property = '10.20.30.40';
%     parameters.my_category.width = 4;
%     parameters.my_category.height = 3;
%     parameters.my_category.and_a_subcategory.is_OK = true;
%     parameters.numeric_array_property = [11,12,13,14];
%     parameters.numeric_matrix = magic(5);
%     parameters.logical_matrix = true(2,5);
%     parameters.mixed_data_matrix = {true,'abc',pi,uint8(123); false,'def',-pi,uint8(64)};
%     parameters.cell_array_property  = {1,magic(3),'text',-4};
%     parameters.color_property = [0.4,0.5,0.6];
%     parameters.another_color_property = java.awt.Color.red;
%     parameters.font_property = java.awt.Font('Arial', java.awt.Font.BOLD, 12);
%

  properties (SetAccess = private)
    Params      = struct();     % Access values
    Props       = struct();     % Access values
    hPropsPane  = [];           % handle to panel
    isok        = false;        % ok resp from modal dialogue
  end
  
  properties (Access = private)
    Parent      = [];
    jPropsPane  = [];
%     PropsList   = [];
    hgrid       = [];
    btnOK       = [];
    PropsMap    = containers.Map();
  end
  
  methods
    function this = PropPane(varargin)
      %% Constructor
      %   this = PropPane(params [,figtitle [, figpos]])
      %   this = PropPane(parent, params)
      
      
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
        figPos  = [300,200,500,550];
        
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
          this.Params = PropPane.demoParameters;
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
      
      % DEBUG
      if ~numel(varargin)
        if (0)
          this.testSetValue(this);
        end
      end
      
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
      parameters.another_date_property = datetime('now') - 365;  % last year
      parameters.time_property = datestr(now,'HH:MM:SS');
%       parameters.password_property = '*****';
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
      parameters.just_text = '[John 3:16] God so loved the world that He sent His only Son, so that whoever believes in Him shall not perish, but have eternal life.';
      try parameters.class_object_property = matlab.desktop.editor.getActive; catch, end

      % Advanced Props
      parameters.PropEl.float_spinner = ...
        PropEl(exp(1),'type','double','decimals',2,...
                     'min',-pi,'max',2*pi,'step',0.02);        

      parameters.PropEl.uigetdir = ...
        PropEl(pwd,'type','uigetdir');        

      mfile = [mfilename('fullpath'),'.m'];
      parameters.PropEl.uigetfile = ...
        PropEl(mfile,'type','uigetfile');        

      [filepath, filename, ext] = fileparts(mfile);
      parameters.PropEl.uigetfile_plus = ...
        PropEl([filename,ext],'type','uigetfile','filefiler','*.m','fileroot',filepath,'multiselect','on');        

      parameters.PropEl.uigetfile_multifile = ...
        PropEl({mfile,mfile,mfile},'type','uigetfile');        
        
    end  % demoParameters
    
    function testSetValue(PT)
                  
      PT.Props.floating_point_property.setValue(pi+1);
      PT.Props.signed_integer_property.setValue(33);
      PT.Props.unsigned_integer_property.setValue(22);
      PT.Props.flag_property.setValue(2);
      PT.Props.file_property.setValue('file');
      PT.Props.folder_property.setValue('folder');
      PT.Props.text_property.setValue('Test text');
      PT.Props.fixed_choice_property.setValue('Yes');
      PT.Props.editable_choice_property.setValue('No');
      PT.Props.date_property.setValue(java.util.Date(1));  % today's date
      PT.Props.another_date_property.setValue(datetime('now') + 365);  % last year
      PT.Props.time_property.setValue(datestr(now+2,'HH:MM:SS'));
      PT.Props.IP_address_property.setValue('192.20.30.40');
      PT.Props.my_category.width.setValue(16);
      PT.Props.my_category.height.setValue(9);
      PT.Props.my_category.and_a_subcategory.is_OK.setValue(false);
      PT.Props.numeric_array_property.setValue([10,11,12]);
      PT.Props.numeric_matrix.setValue(magic(3));
      PT.Props.logical_matrix.setValue(true(3,4));
      PT.Props.mixed_data_matrix.setValue({false,'ert',-pi,uint8(120); true,'234',pi,uint8(32)});
      PT.Props.cell_array_property.setValue(magic(3));
      PT.Props.color_property.setValue(java.awt.Color(0.1,0.1,0.1));
      PT.Props.another_color_property.setValue(java.awt.Color.blue);
      
      PT.Props.PropEl.float_spinner.setValue(pi);        
      PT.Props.PropEl.uigetdir.setValue('c:\');
      PT.Props.PropEl.uigetfile.setValue('c:\eula.1028.txt');      
      PT.Props.PropEl.uigetfile_multifile.setValue({'c:\eula.1028.txt','c:\eula.1028.txt'});              
      
    end
    
  end
  
  methods (Access = private)
    
    % Initialize object
    function init(this)

      % Prepare the list of properties
      oldWarn = warning('off','MATLAB:hg:JavaSetHGProperty');
      warning off MATLAB:hg:PossibleDeprecatedJavaSetHGProperty
      [propsList, this.PropsMap] = this.preparePropsList(this.Params);      
      warning(oldWarn);

      % Replace all AdvancedProp with actual values
      this.Params = this.de_advancedprops(this.Params);
      
      % Prepare a properties table that contains the list of properties
      model = javaObjectEDT(com.jidesoft.grid.PropertyTableModel(propsList));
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
      warning off
      [this.jPropsPane, this.hPropsPane] = javacomponent(pane, pos, this.Parent);
      warning on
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
        
    
    %% <OK> button callback function
    function btOK_Callback(this, ~, ~)

      % update uncommitted changes
      if (this.hgrid.isEditing())
        this.hgrid.getCellEditor().stopCellEditing();
        get(this.hgrid.getCellEditor())
        pause(0.1);    % wait for change to be committed
      end  
      
      this.isok = true;
      % Close the window
      try
          close(this.Parent);
      catch
          delete(this.Parent);  % force-close
      end
    end  % btOK_Callback

    
    %% Mouse-click callback function
    function MousePressedCallback(this, grid, eventdata)
      
      % Get the clicked location
      clickX    = eventdata.getX;
%       clickY    = eventdata.getY;
      ctrlDown  = eventdata.isControlDown;

      % clicked the side-bar
      if clickX <= 20, return;  end

      % bail-out if the grid is disabled
      if ~grid.isEnabled,  return;  end
            
      % Only service Left clicks
      if ~eventdata.isMetaDown 
      
        selectedProp = grid.getSelectedProperty(); % which property (java object) was selected
        if (isempty(selectedProp))
          return;
        end
        
        propcfg = this.PropsMap(char(selectedProp));
        
        % Always open table if Ctrl is pressed
        if (ctrlDown)
          if (this.hgrid.isEditing())
            this.hgrid.getCellEditor().stopCellEditing();
          end
          propcfg.openTable();
        
        % Normal open editor
        else          
          propcfg.openEditor();
          
        end        
      end
      
    end %Mouse pressed

    %%
    function updateData(this, prop, ~, varargin)
      
      % Update the local mirror
      this.Params = setfield(this.Params, varargin{:}, prop.value);
      
      % Refresh the GUI
      try this.jPropsPane.repaint; catch; end          
      
    end      
        
    %% Prepare a list of properties: this decides how each type of values are edited
    %  Types that this cannot handle:
    %     - Array of structs / objects
    function [propsList, propsMap] = preparePropsList(this, parameters, varargin)
      
      propsList = java.util.ArrayList();
      propsMap  = containers.Map();

      parentPropName = join(varargin, '.');
      if (isempty(parentPropName))
        parentPropName = '';
      else
        parentPropName = [parentPropName{1},'.'];
      end
      
      % Convert a class object into a struct
      if isobject(parameters)
        parameters = struct(parameters);
      end

      % Only accept scalar struct input
      assert(isstruct(parameters) && numel(parameters) == 1, ...
             'Invalid parameter list');        
      
      % Dynamically (generically) inspect all the fields and assign corresponding props
      field_names = fieldnames(parameters);
      for field_idx = 1 : length(field_names)
        
        % Create new property
        propcfg = PropEl(parameters.(field_names{field_idx}));
        jprop = propcfg.getJavaProp([parentPropName,field_names{field_idx}]);
        addlistener(propcfg, 'DataUpdate', @(src,evt) this.updateData(src, evt, varargin{:}, field_names{field_idx}));
        propsMap(char(jprop)) = propcfg;

        % Recursive properties: 
        % Parse the children props and add them to this property
        if isstruct(propcfg.value)
          [propsList_, propsMap_] = this.preparePropsList(propcfg.value, varargin{:}, field_names{field_idx});
          children = toArray(propsList_);
          for childIdx = 1 : length(children)
            jprop.addChild(children(childIdx));
          end
          propsMap = [propsMap; propsMap_];
        else
          this.Props  = setfield(this.Props,  varargin{:}, field_names{field_idx}, propcfg);
          this.Params = setfield(this.Params, varargin{:}, field_names{field_idx}, propcfg.value);        
        end
        
        propsList.add(jprop);

      end
        
%         % You can also use direct assignments, instead of the generic code above. For example:
%         % (Possible property types: signed, unsigned, float, file, folder, text or string, color, IPAddress, password, date, boolean, cell-array of strings)
%         propsList.add(newProperty(parameters, 'flag_prop_name',   'Flag value:',     isEditable, 'boolean',            'Turn this on if you want to make extra plots', propUpdatedCallback));
%         propsList.add(newProperty(parameters, 'float_prop_name',  'Boolean prop',    isEditable, 'float',              'description 123...',   propUpdatedCallback));
%         propsList.add(newProperty(parameters, 'string_prop_name', 'My text msg:',    isEditable, 'string',             'Yaba daba doo',        propUpdatedCallback));
%         propsList.add(newProperty(parameters, 'int_prop_name',    'Now an integer',  isEditable, 'unsigned',           '123 456...',           propUpdatedCallback));
%         propsList.add(newProperty(parameters, 'choice_prop_name', 'And a drop-down', isEditable, {'Yes','No','Maybe'}, 'no description here!', propUpdatedCallback));
      
    end  % preparePropsList  

  end
    
  methods (Static)
    
    %%
    function val = de_advancedprops(prop)
      if (isstruct(prop))
        val = structfun(@PropPane.de_advancedprops, prop, 'UniformOutput', false);
      elseif (isa(prop,'AdvancedProp'))
        val = prop.value;        
      else
        val = prop;
      end
    end
    

          
  end

end  %classdef