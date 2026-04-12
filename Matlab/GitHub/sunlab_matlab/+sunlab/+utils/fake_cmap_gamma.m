function cmap = fake_cmap_gamma(cmapfun, n, k)

  k = min(max(k,0),1);
  
  n1 = round(k*n);
  n2 = n - n1;
  
  c1 = cmapfun(round(n1/(1-k)));
  c1 = c1(1:n1,:);
  
  c2 = cmapfun(round(n2/k));
  c2 = c2(end-n2+1:end,:);
  
  cmap = [c1;c2];

end