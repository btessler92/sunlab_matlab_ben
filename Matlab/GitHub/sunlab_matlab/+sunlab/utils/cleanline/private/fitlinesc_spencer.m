function [datafit,Amps,freqs]=fitlinesc_spencer(data,params,p,plt,f0,fscanbw)
% fits significant sine waves to data (continuous data).
%
% Usage: [datafit,Amps,freqs,Fval,sig]=fitlinesc_spencer(data,params,p,plt,f0)
%
% Based on fitlinesc with extra step to fine adjust selected fsig and A to
% the actual data.
%
%  Inputs:
% Note that units of Fs, fpass have to be consistent.
%       data        (data in [N,C] i.e. time x channels/trials or a single
%       vector) - required.
%       params      structure containing parameters - params has the
%       following fields: tapers, Fs, fpass, pad
%           tapers : precalculated tapers from dpss or in the one of the following
%                    forms:
%                   (1) A numeric vector [TW K] where TW is the
%                       time-bandwidth product and K is the number of
%                       tapers to be used (less than or equal to
%                       2TW-1).
%                   (2) A numeric vector [W T p] where W is the
%                       bandwidth, T is the duration of the data and p
%                       is an integer such that 2TW-p tapers are used. In
%                       this form there is no default i.e. to specify
%                       the bandwidth, you have to specify T and p as
%                       well. Note that the units of W and T have to be
%                       consistent: if W is in Hz, T must be in seconds
%                       and vice versa. Note that these units must also
%                       be consistent with the units of params.Fs: W can
%                       be in Hz if and only if params.Fs is in Hz.
%                       The default is to use form 1 with TW=3 and K=5
%
%	        Fs 	        (sampling frequency) -- optional. Defaults to 1.
%               fpass       (frequency band to be used in the calculation in the form
%                                   [fmin fmax])- optional.
%                                   Default all frequencies between 0 and Fs/2
%	        pad		    (padding factor for the FFT) - optional (can take values -1,0,1,2...).
%                    -1 corresponds to no padding, 0 corresponds to padding
%                    to the next highest power of 2 etc.
%			      	 e.g. For N = 500, if PAD = -1, we do not pad; if PAD = 0, we pad the FFT
%			      	 to 512 points, if pad=1, we pad to 1024 points etc.
%			      	 Defaults to 0.
%	    p		    (P-value to calculate error bars for) - optional.
%                           Defaults to 0.05/N where N is data length.
%       plt         (y/n for plot and no plot respectively) - plots the
%       Fratio at all frequencies if y
%       f0          frequencies at which you want to remove the
%                   lines - if unspecified the program
%                   will compute the significant lines
%       fscanbw     bandwidth centered on ea. f0 to scan for significant
%                   lines (TM)
%
%  Outputs:
%       datafit        (linear superposition of fitted sine waves)
%       Amps           (amplitudes at significant frequencies)
%       freqs          (significant frequencies)
%       Fval           (Fstatistic at all frequencies)
%       sig            (significance level for F distribution p value of p)
data=change_row_to_column(double(data));
[N,C]=size(data);
if nargin < 2 || isempty(params); params=[]; end;
[tapers,pad,Fs,fpass,err,trialave,params]=getparams(params);
clear pad fpass err trialave;
if nargin < 3 || isempty(p);p=0.05/N;end;
if nargin < 4 || isempty(plt); plt='n'; end;
if nargin < 5; f0=[]; end;
if nargin < 6; fscanbw = []; end

params.tapers=dpsschk(tapers,N,Fs); % calculate the tapers
[Fval,A,f,sig] = ftestc(data,params,p,plt);
if isempty(f0) && isempty(fscanbw)
    fmax=chron_findpeaks(Fval,sig);
    freqs=cell(1,C);
    Amps=cell(1,C);
    datafit=data;

    for ch=1:C;
        fsig=f(fmax(ch).loc);
        Nf=length(fsig);
        %       fprintf('The significant lines for channel %d and the amplitudes are \n',ch);
        %        for nf=1:Nf;
        %            fprintf('%12.8f\n',fsig(nf));
        %            fprintf('%12.8f\n',real(A(fmax(ch).loc(nf),ch)));
        %            fprintf('%12.8f\n',imag(A(fmax(ch).loc(nf),ch)));
        %            fprintf('\n');
        %        end;
        % datafit(:,ch)=exp(i*2*pi*(0:N-1)'*fsig/Fs)*A(fmax(ch).loc,ch)+exp(-i*2*pi*(0:N-1)'*fsig/Fs)*conj(A(fmax(ch).loc,ch));
        [datafit(:,ch), fsig_, A_] = fitdat(fsig, A(fmax(ch).loc,ch), N, data(:,ch));
        freqs{ch} = fsig_;
        Amps{ch}  = A_;
    end;
else
    
    fsig = [];
    
    if ~isempty(fscanbw) && fscanbw > 0
        
        % for each line f0(n), scan f0+-BW/2 for largest significant peak of Fval
        
        k = 1;
        for n=1:length(f0)
            % extract scan range around f0 ( f0 +- fscanbw/2 )
            [dummy ridx(1)] = min(abs(f-(f0(n)-fscanbw/2)));
            [dummy ridx(2)] = min(abs(f-(f0(n)+fscanbw/2)));
            
            Fvalscan = Fval(ridx(1):ridx(2),:);
            Fvalscan(Fvalscan<sig)=0;
            if any(Fvalscan)
                % if there's a significant line, pull the max one
                [fmax rmaxidx] = max(max(Fvalscan,[],2));
                indx(k) = ridx(1)+rmaxidx-1;
                fsig(k) = f(indx(k));
                k = k+1;
            end
            
        end
    else
        
        % remove exact lines
        
        indx = zeros( size(f0) );
        for n=1:length(f0);
            [fsig,indx(n)]=min(abs(f-f0(n)));
        end;
        fsig=f(indx);
        fmax=nan;

        % if fscanbw < 0
        %   fsig = f0;
        % end
    end
    
    if isempty(fsig)
        % no significant lines
        datafit = zeros(N,C);
        Amps  = cell(1,C);
        freqs = cell(1,C);
    else

        [datafit, fsig_, A_] = fitdat_MC2(fsig, A(indx,:), N, data);
        freqs{1} = fsig_;
        Amps{1}  = A_';


        % % for ch=1:C;
        % %     Nf=length(fsig);
        % %     %        fprintf('For channel %d the amplitudes and the Fstatistic at f=%f are \n',ch,f0);
        % %     %        fprintf('Fstatistic = %12.8f Fthreshold = %12.8f\n',Fval(indx),sig);
        % %     %        fprintf('Real part of amplitude = %12.8f\n',real(A(indx,ch)));
        % %     %        fprintf('Imaginary part of amplitude = %12.8f\n',imag(A(indx,ch)));
        % %     % datafit(:,ch)=exp(i*2*pi*(0:N-1)'*fsig/Fs)*A(indx,ch)+exp(-i*2*pi*(0:N-1)'*fsig/Fs)*conj(A(indx,ch));
        % %     [datafit(:,ch), fsig_, A_] = fitdat(fsig, A(indx,ch), N, data(:,ch));
        % %     freqs{ch} = fsig_;
        % %     Amps{ch}  = A_;
        % % end;
    end
end


  %% Single channel fit
  function [fdat, freq, Amp] = fitdat(freq, Amp, N, orgdat) 
  
    if isempty(freq)
      fdat = zeros(size(orgdat), 'like', orgdat);
      return;
    end
  
    Aa   = abs(Amp)';
    Ap   = angle(Amp)';
    decN = round(Fs / max(freq));
    harm = round(freq / freq(1));
    tt   = 0:decN:N-1;
    ttff = tt(:) * harm;
    ttff = 2*pi/Fs * ttff;
  
    func  = @(x,t) double(cosdat(x, ttff) - orgdat(1:decN:end));
    
    X0   = [2*Aa Ap freq(1)];
    LB   = [2*Aa*0.5 Ap-pi freq(1)-0.5];  
    UB   = [2*Aa*2.0 Ap+pi freq(1)+0.5];
  
    xfit = lsqnonlin(func, double(X0), ...
      double(LB), double(UB), [], [], [], [], [], ...
      optimoptions('lsqnonlin', 'Display', 'none', 'Algorithm', 'levenberg-marquardt')); %, 'FunctionTolerance',1e-2,'OptimalityTolerance',1e-2)); %, 'UseParallel', true));
  
    % xfit = X0;
    [fdat,Aa,Ap,fq] = cosdat(xfit, (0:N-1)'*harm*2*pi/Fs);   
    Amp  = Aa/2 .* exp(1i*Ap);
    freq = fq * harm;
  
    % fdat = exp(1i*2*pi*(0:N-1)'*freq/Fs)*Amp+exp(-1i*2*pi*(0:N-1)'*freq/Fs)*conj(Amp);
  end
  
  function [dat,Aa,Ap,fq] = cosdat(B, ttff)   
    nf  = size(ttff,2);
    Aa  = B(1:nf);
    Ap  = B(nf+1:2*nf);
    fq  = B(end);
    dat = cos(ttff*fq + Ap) * Aa(:);
  end
  

  %% 2-phase Multichannel fit
  % Phase 1: Find fundamental frequency
  % Phase 2: Fit magnitudes
  function [fdat, freq, Amp] = fitdat_MC2(freq, Amp, N, orgdat) 

    if isempty(freq)
      fdat = zeros(size(orgdat), 'like', orgdat);
      return;
    end

    % Stage 1: Estimate fundamental frequency    
    nf    = min(1,numel(freq));
    Amp1  = sum(Amp(1:nf,:),2);
    Aa1   = abs(Amp1);
    Ap1   = angle(Amp1);
    Aa1   = Aa1(:)';
    Ap1   = Ap1(:)';

    decN  = max(1,round(Fs / (5*freq(1))));
    tt    = 0:decN:N-1;
    harm  = round(freq / freq(1));
    ttff  = tt(:) * harm(1:nf);
    ttff  = 2*pi/Fs * ttff;

    orgdat1 = sum(orgdat(1:decN:end,:),2);
    
    % idx   = struct();
    % idx.A = 1:numel(Aa1);
    % idx.P = idx.A(end) + (1:numel(Ap1));
    % idx.F = idx.P(end) + 1;
    % func  = @(x) cosdat_MC(x, ttff, idx) - orgdat1;
    func  = @(x) cosdat(x, ttff) - orgdat1;
    X0    = [2*Aa1 Ap1 freq(1)];
    LB    = [2*Aa1*0.5 Ap1-pi/3 freq(1)-0.1];  
    UB    = [2*Aa1*2.0 Ap1+pi/3 freq(1)+0.1];

    xfit = lsqnonlin(func, X0, ...
      LB, UB, [], [], [], [], [], ...
      optimoptions('lsqnonlin', 'Display', 'none')); %, 'FunctionTolerance',1e-3,'OptimalityTolerance',1e-3)); 

    % Stage 2: Estimate amplitudes
    freq  = xfit(end) * round(freq / freq(1));
    tt    = 0:N-1;
    ttff  = tt(:) * freq;
    ttff  = 2*pi/Fs * ttff;
    cttff = cos(ttff);
    sttff = sin(ttff);
    % fdat = cosdat_MC(xfit, ttff(:,1)/freq(1), idx);
    fdat = cosdat(xfit, ttff(:,1)/freq(1));

    % Partition into 2 segments to be more dynamic with changed amplitudes
    pidx   = findchangepts(smoothdata((sum(orgdat,2) - fdat).^2,'movmean',size(orgdat,1)/10));
    % pidx   = findchangepts(smoothdata(sum((orgdat - fdat).^2,2),'movmean',size(orgdat,1)/10));
    Acs1   = [cttff(1:pidx,:), sttff(1:pidx,:)] \ orgdat(1:pidx,:);
    fdat1  = [cttff(1:pidx,:), sttff(1:pidx,:)] * Acs1;   
    Acs2   = [cttff(pidx+1:end,:), sttff(pidx+1:end,:)] \ orgdat(pidx+1:end,:);
    fdat2  = [cttff(pidx+1:end,:), sttff(pidx+1:end,:)] * Acs2;
    
    Acs1   = reshape(Acs1, numel(freq), 2, []);
    Amp1   = squeeze(Acs1(:,1,:) + 1i * Acs1(:,2,:));
    
    Acs2   = reshape(Acs2, numel(freq), 2, []);
    Amp2   = squeeze(Acs2(:,1,:) + 1i * Acs2(:,2,:));

    fdat   = [fdat1; fdat2];
    Amp    = {Amp1,Amp2,pidx};

  end
  
  % Same line frequency 
  % different amplitudes and phases
  function [dat,Aa,Ap,fq] = cosdat_MC(B, ttff, idx)
    nf          = size(ttff,2);
    Aa          = reshape(B(idx.A),nf,[]);
    Ap          = reshape(B(idx.P),nf,[]);
    fq          = B(idx.F);
  
    dat = zeros(size(ttff,1),size(Aa,2));
    for ii = 1:size(Aa,2)
      dat(:,ii) = cos(ttff*fq + Ap(:,ii)') * Aa(:,ii);
    end
  end


end

