classdef uijspinner < handle

  properties (Dependent)
    Parent
    Value
    Min
    Max
    Step
    StateChangedCallback
    Enabled
  end

  properties (SetAccess=private)
    Format
  end
  
  properties
    UserData
  end

  properties (Hidden)
    jspinner
  end

  methods

    function obj = uijspinner(setting)
    %%
    %   obj = uijspinner(Prop=value)
    %
    % Creates a spinner control fir the classic figure using UICOMPONENT function.
    %
    % Properties:
    %   Value    -  Starting value
    %   Min      -  Minimum value
    %   Max      -  Maximum value
    %   Step     -  Spinner step
    %   Format   -  Decimal format (java DecimalFormat notation)
    %   Callback -  function handle for value change callback
    
      arguments
        setting.parent   = []
        setting.Value    (1,1) {mustBeNumeric} = 0
        setting.Min      (1,1) {mustBeNumeric} = -Inf
        setting.Max      (1,1) {mustBeNumeric} = Inf
        setting.Step     (1,1) {mustBeNumeric} = 1
        setting.Format   (1,:) {mustBeTextScalar}
        setting.StateChangedCallback
      end
    
      %% Create JSpinner
      obj.jspinner = uicomponent('Parent', setting.parent, 'Style', 'JSpinner');
      
      obj.jspinner.Model = javax.swing.SpinnerNumberModel(setting.Value, setting.Min, setting.Max, setting.Step);
    
      if isfield(setting,'Format')
        obj.jspinner.Editor = javaObject('javax.swing.JSpinner$NumberEditor', obj.jspinner.JavaComponent, setting.Format);
        obj.Format = setting.Format;
      end
    
      if isfield(setting,'StateChangedCallback')
        obj.jspinner.StateChangedCallback = setting.StateChangedCallback;
      end

    end

    %% Get
    function val = get.Value(obj)
      val = obj.jspinner.Value;
    end

    function val = get.Min(obj)
      val = get(obj.jspinner.Model,'Minimum');
    end

    function val = get.Max(obj)
      val = get(obj.jspinner.Model,'Maximum');
    end

    function val = get.Step(obj)
      val = get(obj.jspinner.Model,'StepSize');
    end

    function val = get.StateChangedCallback(obj)
      val = obj.jspinner.StateChangedCallback;
    end

    function val = get.Parent(obj)
      val = obj.jspinner.Parent;
    end
    
    function val = get.Enabled(obj)
      val = obj.jspinner.Enabled;
    end
    
    %% Set
    function set.Value(obj, val)
      % avoid triggering callback
      tmp = obj.jspinner.StateChangedCallback;
      obj.jspinner.StateChangedCallback = [];
      obj.jspinner.Value = val;
      obj.jspinner.StateChangedCallback = tmp;
    end

    function set.Enabled(obj, en)
      obj.jspinner.Enabled = en;
    end
    
    function set.StateChangedCallback(obj, cb)
      obj.jspinner.StateChangedCallback = cb;
    end
    
  end


end