function [mouse, ensemble] = getMouse(blkname)

%% getMouse
% [mouse, ensemble] = getMouse(blkname)
        
  mouse    = ["" "" "" ""];
  ensemble = "";

  blkname = char(blkname);
  if numel(blkname) < 4
    return;
  end

  % Determine ensemble size and Extract mouse ID
  namesegs = split(strrep(blkname,'_','-'),'-');
  if contains(blkname, digitsPattern+"D-"+digitsPattern)
    ensemble  = "quartet";
    namesegs1 = split(namesegs{1},lettersPattern);
    mouse(1)  = string(namesegs1{1});
    mouse(2)  = string(namesegs1{2});
    mouse(3)  = string(namesegs1{3});
    mouse(4)  = string(namesegs1{4});
    
  elseif contains(blkname, digitsPattern+"B-"+digitsPattern)
    ensemble  = "duet";
    mouse(1)  = string(namesegs{1}(1:end-1));
    mouse(2)  = string(namesegs{2}(1:end-1));
    
  else
    ensemble  = "solo";
    mouse(1)  = string(namesegs{1});
  end
  
end