classdef EDFChannel
  
  properties
    label           (1,16) char
    transducer      (1,80) char
    units           (1,8)  char
    physmin         int16
    phyxmax         int16
    digmin          int16
    digmax          int16
    prefilt         (1,80) char
    samplerate__Hz  uint16
    data            int16
  end
  
end