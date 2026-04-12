function smoke_test_recviewer_016A_gui_2024a()
% GUI smoke-test: open the exact 016A recording in DB-bound RecViewer.

  app = open_recviewer_016A_2024a(2);
  assert(~isempty(app), 'RecViewer app handle was empty.');
  disp('RecViewer GUI smoke test passed.');
end
