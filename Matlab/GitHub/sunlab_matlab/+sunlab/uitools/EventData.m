classdef (ConstructOnLoad) EventData < event.EventData
   properties
      data
   end
   methods
     function evt = EventData(data)
         evt.data = data;
      end
   end
end