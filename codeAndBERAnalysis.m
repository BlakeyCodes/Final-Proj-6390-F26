% James Tham
% ECE 6390
% December 2026

% This code is just to justify why we use the GPS C/A (gold) code as opposed to other
% codes (e.g. Walsh-Hadamard, random, etc.). We also simulate the bit
% error rates in a situation with multiple users.
%
% In particular, we have:
%   1. Code property analysis, which generates the degree-10 Gold family
%       from the GPS C/A preferred pair and verifies a three-value
%       correlation (-1, -65, 63). We compare this against the Small 
%       Kasami, random, and Walsh-Hadamard codes.
%   2. Bit Error Rate or BER comparison, which runs an asynchronous
%       multi-user DSSS/BPSK simulation. Some desired satellite is received 
%       while K other satellites share the band.

close all
clear
clc
rng(1)

% Initial parameter stuff
L = 1023;  % C/A code or chip length 
K = 10;  % number of interfering satellites in view
nearFar_dB = [0 15];  % interferer power relative to desired (dB), one scenario each
NbitsMAI   = 2e4;  % Monte-Carlo samples of interference statistic
EbN0_dB    = 0:0.5:14;   % Eb/N0 sweep
Q = @(x) 0.5*erfc(x/sqrt(2)); % Q-function without toolboxes

% GPS C/A preferred pair: G1 = x^10+x^3+1, G2 = x^10+x^9+x^8+x^6+x^3+x^2+1
g1 = lfsr_mseq(10, [3 0]);
g2 = lfsr_mseq(10, [9 8 6 3 2 0]);
assert(sum(g1)==512 && sum(g2)==512, 'Not maximal-length sequences');

% Gold family: g1, g2, and g1 XOR (every cyclic shift of g2) -> 2^10+1 = 1025 codes
goldBits = zeros(L+2, L);
goldBits(1,:) = g1;  goldBits(2,:) = g2;
for k = 0:L-1
    goldBits(k+3,:) = xor(g1, circshift(g2, -k));
end
C_gold = 1 - 2*goldBits;  % map {0,1} -> {+1,-1}

% Small Kasami set (n=10): u and u XOR shifts of the decimated sequence w
d  = 2^(10/2) + 1;                              % decimation factor 33
w  = g1(mod(d*(0:L-1), L) + 1);                 % period-31 sequence, repeated to length 1023
kasBits = zeros(32, L);
kasBits(1,:) = g1;
for k = 0:30
    kasBits(k+2,:) = xor(g1, circshift(w, -k));
end
C_kasami = 1 - 2*kasBits;

% Random binary codes (same length)
C_rand = sign(randn(L+2, L));  C_rand(C_rand==0) = 1;

% Walsh-Hadamard (length 1024; row 1 = all ones, excluded)
H = hadamard(1024);  C_walsh = H(2:end, :);

fam(1) = struct('name', 'Gold (GPS C/A-style)', 'C', C_gold);
fam(2) = struct('name', 'Small Kasami',         'C', C_kasami);
fam(3) = struct('name', 'Random',               'C', C_rand);
fam(4) = struct('name', 'Walsh-Hadamard',       'C', C_walsh);

%% Plotting/Correlation on the codes
% (a) Gold autocorrelation and one cross-correlation
ac = pxc(C_gold(1,:), C_gold(1,:));
cc = pxc(C_gold(1,:), C_gold(2,:));          % two different Gold codes
% figure('Name','Gold code correlation');
% subplot(2,1,1); plot(0:L-1, ac); grid on;
% title('Gold code periodic autocorrelation'); xlabel('Lag (chips)'); ylabel('R');
% subplot(2,1,2); plot(0:L-1, cc); grid on;
% title('Gold code periodic cross-correlation (PRN1 vs PRN2)');
% xlabel('Lag (chips)'); ylabel('R');

% (b) Cross-correlation value distribution for Gold codes (should be 3-valued)
vals = [];
for n = 1:300
    p = randperm(size(C_gold,1), 2);
    vals = [vals, pxc(C_gold(p(1),:), C_gold(p(2),:))]; %#ok<AGROW>
end
u = unique(vals);
t = 1 + 2^((10+2)/2);                           % t(n) = 65
fprintf('\nGold cross-correlation values observed: %s\n', mat2str(u));
fprintf('Theory (n=10, n mod 4 = 2): [-%d -1 %d]\n', t, t-2);
% figure('Name','Gold cross-correlation histogram');
% histogram(vals, 'BinMethod','integers'); grid on;
% xlabel('Cross-correlation value'); ylabel('Count');
% title('Gold code cross-correlation values (3-valued)');

% (c) Family comparison table
fprintf('\n%-22s %7s %14s %16s %16s\n', 'Family','#Codes','Len','max|Xcorr|/L','max sidelobe/L');
for f = 1:numel(fam)
    C = fam(f).C;  [M, Lf] = size(C);
    mx = 0; sl = 0;
    for n = 1:300
        p = randperm(M, 2);
        mx = max(mx, max(abs(pxc(C(p(1),:), C(p(2),:)))));
        a  = abs(pxc(C(p(1),:), C(p(1),:)));  a(1) = 0;
        sl = max(sl, max(a));
    end
    fprintf('%-22s %7d %14d %16.4f %16.4f\n', fam(f).name, M, Lf, mx/Lf, sl/Lf);
end
fprintf('Gold theoretical worst-case: %.4f (= -20log10 -> %.1f dB)\n', t/L, 20*log10(t/L));

%% BER with multiple users and interference stuff
% Model: asynchronous (random integer-chip offsets), random data on every
% satellite, 1 data bit per code period, chip-rate sampling, equal-power
% interferers scaled by nearFar_dB, AWGN. The correlator output for the
% desired bit is  b + I/L + n,  n ~ N(0, 1/(2*Eb/N0)).  Because the noise is
% exactly Gaussian given I, BER = mean( Q((1 + I/L)/sigma) ) is computed
% semi-analytically over the simulated I samples (smooth curves to ~1e-8).

Istat = cell(1, numel(fam));
for f = 1:numel(fam)
    fprintf('Simulating interference statistic: %s ...\n', fam(f).name);
    Istat{f} = mai_stat(fam(f).C, K, NbitsMAI);   % unit-amplitude interferers, normalised by L
end

ebn0 = 10.^(EbN0_dB/10);
sig  = sqrt(1./(2*ebn0));
% figure('Name','BER comparison');
% for s = 1:numel(nearFar_dB)
%     A = 10^(nearFar_dB(s)/20);
%     subplot(1, numel(nearFar_dB), s); hold on; grid on;
% 
%     for f = 1:numel(fam)
%         I = A * Istat{f};
%         ber = arrayfun(@(sg) mean(Q((1 + I)/sg)), sig);   % +1 sent; I is symmetric
%         semilogy(EbN0_dB, max(ber,1e-9), 'LineWidth',1.5, 'DisplayName', fam(f).name);
%     end
% 
%     semilogy(EbN0_dB, Q(sqrt(2*ebn0)), 'k--', 'LineWidth',1.2, 'DisplayName','Single-user BPSK (theory)');
%     gauss = Q(1 ./ sqrt(K*A^2/(3*L) + 1./(2*ebn0)));      % Gaussian approx, random codes
%     semilogy(EbN0_dB, gauss, 'k:', 'LineWidth',1.2, 'DisplayName','Gaussian MAI approx.');
%     set(gca,'YScale','log'); ylim([1e-9 1]);
%     xlabel('E_b/N_0 (dB)'); ylabel('BER');
%     title(sprintf('K = %d interferers, interferer power +%d dB', K, nearFar_dB(s)));
%     legend('Location','southwest');
% end

%% Summary table and comparison 
nPairs   = 3000;     % pairs sampled per family (more = tighter worst-case estimate)
reqCodes = 400;   % constellation size requirement
EbN0_fix = 10; % Eb/N0 (dB) for the near-far sweep
nF = numel(fam);

nCodes = zeros(nF,1); xmax = zeros(nF,1); psl = zeros(nF,1);
for f = 1:nF
    C = fam(f).C;  [M, Lf] = size(C);
    xv = zeros(nPairs,1);  sv = zeros(nPairs,1);
    for n = 1:nPairs
        p = randperm(M, 2);
        xv(n) = max(abs(pxc(C(p(1),:), C(p(2),:))));
        a = abs(pxc(C(p(1),:), C(p(1),:)));  a(1) = 0;
        sv(n) = max(a);
    end
    nCodes(f) = M;  xmax(f) = max(xv)/Lf;  psl(f) = max(sv)/Lf;
end
margin_dB = -20*log10(xmax);    % near-far margin before the eye can close
pslow_dB = -20*log10(psl);    % peak-to-sidelobe ratio
bounded = {'Yes (3-valued)','Yes (3-valued)','No','No'};   % same order as fam
enough= repmat({'No'}, nF, 1);  enough(nCodes >= reqCodes) = {'Yes'};

names = {fam.name}';
T = table(names, nCodes, round(xmax,4), round(margin_dB,1), round(pslow_dB,1), ...
          bounded', enough, ...
    'VariableNames', {'Family','NumCodes','WorstXcorr','NearFarMargin_dB', ...
                      'PeakToSidelobe_dB','GuaranteedBound','Meets400'});
disp(T);

figure('Name','Summary table','Position',[100 100 900 200]);
uitable('Data', table2cell(T), 'ColumnName', T.Properties.VariableNames, ...
        'Units','normalized', 'Position',[0 0 1 1], 'ColumnWidth','auto');

% Plot A: code count vs. worst-case correlation
cols = lines(nF);
figure('Name','Tradeoff: code count vs. correlation');
hold on; grid on;
for f = 1:nF
    scatter(nCodes(f), margin_dB(f), 180, cols(f,:), 'filled');
    text(nCodes(f)*1.1, margin_dB(f), fam(f).name, 'FontSize', 10);
end
set(gca, 'XScale', 'log');
xline(reqCodes, 'r--', sprintf('%d-satellite requirement', reqCodes), ...
      'LabelVerticalAlignment', 'bottom');
xlabel('Number of available codes (log)');
ylabel('Near-far margin (dB)  [higher = better]');
xlim([10 5000]);

% Plot B: bar charts of the three metrics
% figure('Name','Metric comparison','Position',[100 100 1100 350]);
% subplot(1,3,1); bar(margin_dB); grid on;
% set(gca,'XTickLabel',names,'XTickLabelRotation',25);
% ylabel('dB'); title('Near-far margin (higher is better)');
% subplot(1,3,2); bar(pslow_dB); grid on;
% set(gca,'XTickLabel',names,'XTickLabelRotation',25);
% ylabel('dB'); title('Peak-to-sidelobe ratio (higher is better)');
% subplot(1,3,3); bar(nCodes); grid on; set(gca,'YScale','log');
% hold on; yline(reqCodes,'r--','Requirement');
% set(gca,'XTickLabel',names,'XTickLabelRotation',25);
% ylabel('Codes'); title('Code count (log scale)');

% Plot C1: worst-case BER vs. interferer power (near-far sweep)
% Correlator output = 1 - A*xmax + noise, so BER = Q((1 - A*xmax)/sigma).
% This is deterministic
figure('Name','Worst-case BER: near-far sweep','Position',[100 100 600 420]);
hold on; grid on;
nf  = 0:0.5:35;  A = 10.^(nf/20);
sg  = sqrt(1/(2*10^(EbN0_fix/10)));
for f = 1:nF
    semilogy(nf, max(Q((1 - A*xmax(f))/sg), 1e-12), 'LineWidth', 1.8, ...
             'Color', cols(f,:), 'DisplayName', fam(f).name);
end
set(gca,'YScale','log'); ylim([1e-9 1]);
xlabel('Interferer power above desired signal (dB)'); ylabel('Worst-case BER');
title(sprintf('Near-far sweep at E_b/N_0 = %d dB', EbN0_fix));
legend('Location','southeast');

% Plot C2: worst-case BER vs. Eb/N0 for a fixed near-far interferer
figure('Name','Worst-case BER: Eb/N0 sweep','Position',[750 100 600 420]);
hold on; grid on;
ebn0 = 10.^(EbN0_dB/10);  sgv = sqrt(1./(2*ebn0));  Afix = 10^(nearFar_dB(end)/20);
for f = 1:nF
    semilogy(EbN0_dB, max(Q((1 - Afix*xmax(f))./sgv), 1e-12), 'LineWidth', 1.8, ...
             'Color', cols(f,:), 'DisplayName', fam(f).name);
end
semilogy(EbN0_dB, Q(sqrt(2*ebn0)), 'k--', 'LineWidth', 1.2, 'DisplayName', 'No interference');
set(gca,'YScale','log'); ylim([1e-9 1]);
xlabel('E_b/N_0 (dB)'); ylabel('Worst-case BER');
title(sprintf('Interferer +%d dB, worst-case alignment', nearFar_dB(end)));
legend('Location','southwest');

% Plot D: tail of the interference statistic (K interferers w/ Monte Carlo)
% figure('Name','Interference CCDF'); hold on; grid on;
% Anf = 10^(nearFar_dB(end)/20);
% for f = 1:nF
%     x = sort(abs(Anf * Istat{f}));
%     y = (numel(x):-1:1) / numel(x);
%     semilogy(x, y, 'LineWidth', 1.8, 'Color', cols(f,:), 'DisplayName', fam(f).name);
% end
% set(gca,'YScale','log');
% xline(1, 'k--', 'Eye closes (|I| = 1)');
% xlabel('|Interference at correlator output| (normalised to signal amplitude)');
% ylabel('P(|I| > x)');
% title(sprintf('Interference tails, K = %d interferers at +%d dB', K, nearFar_dB(end)));
% legend('Location','southwest');

%% Local functions
function s = lfsr_mseq(n, e)
% Recurrence a(k+n) = XOR_{j in e} a(k+j) (e includes 0), all-ones seed.
    N = 2^n - 1;  s = zeros(1, N+n);  s(1:n) = 1;
    for k = 1:N
        s(k+n) = mod(sum(s(k + e)), 2);
    end
    s = s(1:N);
end

function r = pxc(a, b)
% Periodic cross-correlation of two +/-1 sequences via FFT.
    r = round(real(ifft(conj(fft(a)) .* fft(b))));
end

function I = mai_stat(C, K, Nbits)
% Interference term at the correlator output for desired code C(1,:),
% K random distinct interferers with random chip offsets and random data bits.
% Interferer data-bit boundaries coincide with their code epochs (as in GPS).
    [M, L] = size(C);  c0 = C(1,:);  I = zeros(Nbits,1);
    for n = 1:Nbits
        idx = randperm(M-1, K) + 1;
        tau = randi([0 L-1], 1, K);
        bp  = 2*randi([0 1], 1, K) - 1;      % previous interferer bit
        bc  = 2*randi([0 1], 1, K) - 1;      % current interferer bit
        acc = 0;
        for k = 1:K
            ck = C(idx(k), :);  t = tau(k);
            x  = [bp(k)*ck(L-t+1:L), bc(k)*ck(1:L-t)];
            acc = acc + sum(c0 .* x);
        end
        I(n) = acc / L;
    end
end