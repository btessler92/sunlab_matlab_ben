function deconsave(dirname, tdtstruct)
%% DECONSAVE.m
%   deconsave(filename, tdtstruct)
% Save TDT struct is a deconstructed form, with one channel in each file,
% for the benefit of loading up in Signal Labeller app.
%
% INCOMPLETE

  if ~exist(dirname,'dir')
    mkdir(dirname);
  end
 
  % one file for each stream channel
  if ~isempty(tdtstruct.steams)
    FF = fieldnames(tdtstruct.streams);
    for ff = 1:numel(FF)
      for ii = 1:size(tdtstruct.streams.(FF{ff}).data,1)
        if size(tdtstruct.streams.(FF{ff}).data,1) > 1
          filename = sprintf('streams_%s_%d',FF{ff},ii);
        else
          filename = ['streams_',FF{ff}];
        end
        dat_ = tdtstruct.streams.(FF{ff});
        dat_.data = dat_.data(ii,:);
        save(fullfile(dirname,filename), '-struct', 'dat_');
      end
    end
    tdtstruct = rmfield(tdtstruct,'streams');
  end
  
  % epocs in the format for Signal Labeler
  
  
% % %   % one file for each snip channel (not verified with real data)
% % %   if ~isempty(tdtstruct.snips)
% % %     FF = fieldnames(tdtstruct.snips);
% % %     for ff = 1:numel(FF)
% % %       for ii = 1:size(tdtstruct.snips.(FF{ff}).data,1)
% % %         if size(tdtstruct.snips.(FF{ff}).data,1) > 1
% % %           filename = sprintf('snips_%s_%d',FF{ff},ii);
% % %         else
% % %           filename = ['snips_',FF{ff}];
% % %         end
% % %         dat_ = tdtstruct.snips.(FF{ff});
% % %         dat_.data = dat_.data(ii,:);
% % %         save(fullfile(dirname,filename), '-struct', 'dat_');
% % %       end
% % %     end
% % %     tdtstruct = rmfield(tdtstruct,'snips');
% % %   end
  
  % save everything else in a sinagle file for now
  save(fullfile(dirname,'base_struct'), '-struct', tdtstruct);

end