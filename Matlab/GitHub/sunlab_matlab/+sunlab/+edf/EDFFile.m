classdef EDFFile
  
  properties
    version         char
    patientID       char
    patientSex      char
    patientDOB      datetime
    patientName     char
    recordID        char
    technician      char
    equipment       char
    startdate       datetime
    header__bytes   uint16  %bytes
    records         int16         
    duration__sec   double  %seconds
    channels        int16
    signal          = table(); %EDFChannel
    annotation      = table(); %EDFAnnotation
  end
  
  methods
    
    function edffile = EDFFile(filename)
      
      if exist('filename','var')
        [header, signal] = sunlab.edf.ReadEDF(filename);
        this.version   = header.ver;
        this.patientID = header.patientID;
        this.recordID  = header.recordID;
      end
      
    end
    
  end
  
  end
  
end