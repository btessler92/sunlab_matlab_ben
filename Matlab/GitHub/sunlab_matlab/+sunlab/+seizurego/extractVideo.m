function [TSCam1, TSCam2] = extractVideo(tdtmat, trange, blockpath, outfile)
%%

cfg.VidoutFormat = 'MPEG-4';

if ~iscell(outfile)
  outfile = {outfile}; 
  singular = true;
else
  singular = false;
end

TSCam1 = extractCam('Cam1');
TSCam2 = extractCam('Cam2');
  
if singular
  TSCam1 = TSCam1{1};
  TSCam2 = TSCam2{1};
end

  function ts = extractCam(camstr)
    
    try
    
      n  = size(trange,1);
      ts = cell(n,1);    
      if isfield(tdtmat.epocs,camstr)
        vidinfile = [tdtmat.info.TEV(1:end-4),'_',camstr,'.avi'];
        vidinfile = fullfile(blockpath, vidinfile);
        if exist(vidinfile,'file')
          vidin = VideoReader(vidinfile);

          for rr = 1:n
            % Identify frames to extract
            vidmask   = tdtmat.epocs.(camstr).onset >= trange(rr,1) & ...
                        tdtmat.epocs.(camstr).onset <= trange(rr,2);
            vidframes = tdtmat.epocs.(camstr).data(vidmask);
%             vidframes = find(vidframes);
            if isempty(vidframes), continue; end

            % Read frames
            vidseg = read(vidin, vidframes([1,end]));

            % Check frame content
            dv = squeeze(sum(vidseg, [1 2 3]));
            dv = dv - dv(1);
            if all(dv==0)  % ignore blank video
              warning('Blank video file "%s".', vidinfile);
              return;
            end

            % Write video output
            vidoutfile = [outfile{rr},'_',camstr];
            vidout = VideoWriter(vidoutfile,cfg.VidoutFormat);
            vidout.FrameRate = 1/mean(diff(tdtmat.epocs.(camstr).onset));
            open(vidout)
            writeVideo(vidout, vidseg);
            close(vidout)

            % Write subtitle file
            ts{rr} = sunlab.tdt.tdtmat2sub(tdtmat, camstr, [vidoutfile,'.sub'], vidmask);          
  %           ts = tdtmat.epocs.(camstr).onset(vidframes);
  %           vidsub = arrayfun(@(x) sprintf('{%d}{%d}%.4f',x-1,x,ts(x)), ...
  %             1:numel(ts), 'UniformOutput', false);
  %           subfile = [vidoutfile,'.sub'];
  %           writecell(vidsub(:),subfile,'FileType',"text");
          end
        end
      end   
    
    catch ME
      disp(ME.getReport())
    end
  end

end
