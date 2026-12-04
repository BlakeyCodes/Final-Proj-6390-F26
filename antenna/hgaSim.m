% hgaSim.m
% High-gain antenna (HGA) for the lunar orbiter's Earth link: sizing,
% radiation pattern and diameter trade, in one script. Edit Inputs, run.
%
% The dish diameter D sets the aperture area, and the area sets the gain:
%   A  = pi*D^2/4
%   G0 = eta * 4*pi*A/lambda^2            (peak gain, boresight)
% The pattern is the closed-form far field of a circular aperture with a
% parabolic-on-pedestal illumination E(r) = C + (1-C)*(1-r^2), r = 2*rho/D,
% where C is the field level at the rim (the edge taper):
%   G(theta) = G0 * F(u)^2 * ((1+cos(theta))/2)^2,  u = (pi*D/lambda)*sin(theta)
%   F(u)     = [C*L1(u) + (1-C)/2*L2(u)] / [C + (1-C)/2]
%   L1(u)    = 2*J1(u)/u,   L2(u) = 8*J2(u)/u^2   (both = 1 at u = 0)
%
% ADCS/ePoint.m points the boresight at Earth's centre, so a ground station
% can be anywhere on the Earth disk. The worst case is the edge of coverage
% (EOC): Earth's angular radius plus the pointing error. The gain there is
% the number the link budget should use. A bigger dish has more peak gain
% but a narrower beam, so the EOC gain peaks at one diameter (Dopt).
%
% Barnabe Marty
% ECE 6390
% December 2026
%% Inputs
% Set in the Inputs block below. Needs load_consts.m only (no SPICE/mice).
%% Outputs
% Printed summary + trade table, 2 figures, and in the workspace:
% A_m2, G0_dBi, HPBW_deg, thEOC_deg, Geoc_dBi, Dopt_m, th_deg, G_dBi

clc; clear; close all

if exist('load_consts','file') ~= 2
    addpath(fileparts(fileparts(mfilename('fullpath'))));   % repo root
end
consts = load_consts;

%% Inputs
D         = 1.0;         % Dish diameter (m)  <-- design variable
freq      = 8.475e9;     % Downlink frequency (Hz), X-band 8450-8500 MHz (lunar space research)
taper_dB  = -11;         % Edge taper: aperture field at the rim vs. centre (dB), <= 0
surfRMS   = 0.25e-3;     % Reflector RMS surface error (m), sets the Ruze loss
etaOther  = 0.85;        % Spillover * feed blockage * ohmic * mismatch, lumped
point_deg = 0.10;        % ADCS pointing error, 3-sigma (deg)
rEMmin    = 356400e3;    % Earth-Moon distance at lunar perigee (m)
rOrbit    = 1937.3e3;    % s/c orbit radius about the Moon (m), team test trajectory |r0|
Dsweep    = 0.20:0.01:3; % Diameters for the trade study (m)

%% Diameter -> area -> gain
lambda   = consts.c/freq;                                   % Wavelength (m)
A_m2     = pi*D^2/4;                                        % Aperture area (m^2)
C        = 10^(taper_dB/20);                                % Rim field level (linear)
etaTaper = (C + (1-C)/2)^2/(C^2 + C*(1-C) + (1-C)^2/3);     % Taper efficiency (closed form)
etaRuze  = exp(-(4*pi*surfRMS/lambda)^2);                   % Surface-error (Ruze) efficiency
eta      = etaTaper*etaRuze*etaOther;                       % Aperture efficiency
G0_dBi   = 10*log10(eta*4*pi*A_m2/lambda^2);                % Peak gain (dBi)

% Gain (dBi) at off-boresight angle th (deg) for diameter Dd (m)
gainDB = @(th,Dd) 10*log10(max(eta*(pi*Dd/lambda).^2 ...
    .* patShape(pi*Dd/lambda.*sind(th), C).^2 .* ((1+cosd(th))/2).^2, eps));

%% Beam shape (depends only on the taper, so it holds for every D)
u3  = fzero(@(u) patShape(u,C) - 1/sqrt(2), [1 3]);   % Half-power point, u = (pi*D/lambda)*sin(theta)
uN  = fzero(@(u) patShape(u,C), [3.83 5.14]);         % First null
uSL = linspace(uN, uN+6, 4000);
SLL_dB = 10*log10(max(patShape(uSL,C).^2));           % First sidelobe vs. peak

HPBW_deg = 2*asind(u3*lambda/(pi*D));
FNBW_deg = 2*asind(uN*lambda/(pi*D));

%% Earth coverage from lunar orbit
rangeMin   = rEMmin - rOrbit;                 % Closest s/c-Earth distance (m)
thEarth    = asind(consts.Re/rangeMin);       % Earth angular radius (deg)
thEOC_deg  = thEarth + point_deg;             % Edge of coverage (deg)
Geoc_dBi   = gainDB(thEOC_deg, D);

%% Pattern cut (forward hemisphere)
th_deg = linspace(-90, 90, 36001);
G_dBi  = gainDB(th_deg, D);

%% Diameter trade
G0sw   = 10*log10(eta*(pi*Dsweep/lambda).^2);
HPBWsw = 2*asind(u3*lambda./(pi*Dsweep));
Geocsw = gainDB(thEOC_deg, Dsweep);
Geocsw(pi*Dsweep/lambda*sind(thEOC_deg) >= uN) = NaN;   % Limb past the first null: no link
[GeocOpt, iOpt] = max(Geocsw);
Dopt_m = Dsweep(iOpt);

%% Summary
fprintf('================ HIGH-GAIN ANTENNA (hgaSim) ================\n');
fprintf('Frequency          : %.4f GHz (lambda = %.2f mm)\n', freq/1e9, lambda*1e3);
fprintf('Diameter / area    : %.2f m / %.3f m^2 (D/lambda = %.1f)\n', D, A_m2, D/lambda);
fprintf('Edge taper         : %.1f dB\n', taper_dB);
fprintf('Efficiency         : taper %.3f x Ruze %.3f x other %.3f = %.3f (%.2f dB)\n', ...
    etaTaper, etaRuze, etaOther, eta, 10*log10(eta));
fprintf('Peak gain          : %.2f dBi (100%% efficient: %.2f dBi)\n', G0_dBi, G0_dBi - 10*log10(eta));
fprintf('HPBW / first null  : %.3f deg (%.1f lambda/D) / %.3f deg\n', HPBW_deg, HPBW_deg/(lambda/D), FNBW_deg);
fprintf('First sidelobe     : %.1f dB\n', SLL_dB);
fprintf('Earth ang. radius  : %.3f deg (range %.0f km, lunar perigee)\n', thEarth, rangeMin/1e3);
fprintf('Edge of coverage   : %.3f deg (Earth limb + %.2f deg pointing)\n', thEOC_deg, point_deg);
fprintf('Gain at EOC        : %.2f dBi (%.2f dB below peak)  <- link budget\n', Geoc_dBi, G0_dBi - Geoc_dBi);
fprintf('Best D for EOC gain: %.2f m (EOC gain %.2f dBi)\n', Dopt_m, GeocOpt);

fprintf('\n  D (m)   A (m^2)   G0 (dBi)   HPBW (deg)   G_EOC (dBi)\n');
for Dt = 0.5:0.25:2.5
    fprintf('  %5.2f   %7.3f   %8.2f   %10.3f   %11.2f\n', Dt, pi*Dt^2/4, ...
        10*log10(eta*(pi*Dt/lambda)^2), 2*asind(u3*lambda/(pi*Dt)), gainDB(thEOC_deg, Dt));
end
fprintf('============================================================\n');

%% Plots
blue  = [37 125 224]/255;   % Series 1
orng  = [244 114 48]/255;   % Series 2
ink2  = [128 128 128]/255;  % Reference lines (readable on light and dark themes)
ttl   = sprintf('%.3g GHz, D = %.2f m, A = %.3f m^2, edge taper %.0f dB', freq/1e9, D, A_m2, taper_dB);

% ---- Figure 1: radiation pattern ----
figure('Name','HGA radiation pattern','Position',[100 100 760 720]);
tl = tiledlayout(2,1,'TileSpacing','compact');
title(tl, {'High-gain antenna radiation pattern', ttl});

nexttile
plot(th_deg, G_dBi, 'Color', blue, 'LineWidth', 1.5); grid on
xlim([-90 90]); ylim([G0_dBi-60, G0_dBi+5]);
xlabel('Off-boresight angle (deg)'); ylabel('Gain (dBi)');
title(sprintf('Forward hemisphere: G_0 = %.2f dBi, first sidelobe %.1f dB', G0_dBi, SLL_dB));

nexttile
lim = max(3*HPBW_deg, 2*thEOC_deg);
yl  = [G0_dBi-30, G0_dBi+3];
hE = patch([-1 1 1 -1]*thEarth, yl([1 1 2 2]), blue, 'FaceAlpha', 0.18, 'EdgeColor', 'none'); hold on
hG = plot(th_deg, G_dBi, 'Color', blue, 'LineWidth', 1.5);
hC = xline([-1 1]*thEOC_deg, '--', 'Color', ink2, 'LineWidth', 1);
yline(G0_dBi-3, ':', '-3 dB', 'Color', ink2);
plot(thEOC_deg, Geoc_dBi, 'o', 'Color', orng, 'MarkerFaceColor', orng, 'MarkerSize', 7);
text(thEOC_deg, Geoc_dBi, sprintf('  G_{EOC} = %.2f dBi', Geoc_dBi), 'VerticalAlignment', 'top');
grid on; xlim([-lim lim]); ylim(yl);
xlabel('Off-boresight angle (deg)'); ylabel('Gain (dBi)');
title(sprintf('Main beam: HPBW = %.2f deg, Earth disk \\pm%.2f deg, EOC \\pm%.2f deg', ...
    HPBW_deg, thEarth, thEOC_deg));
legend([hG hE hC(1)], 'Gain', 'Earth disk', 'Edge of coverage (incl. pointing)', 'Location', 'northwest');

% ---- Figure 2: diameter trade ----
figure('Name','HGA diameter trade','Position',[880 100 760 720]);
tl = tiledlayout(2,1,'TileSpacing','compact');
title(tl, {'Dish diameter trade', sprintf('%.3g GHz, edge taper %.0f dB, \\eta = %.2f, pointing %.2f deg', ...
    freq/1e9, taper_dB, eta, point_deg)});

nexttile
h1 = plot(Dsweep, G0sw, 'Color', blue, 'LineWidth', 1.5); hold on
h2 = plot(Dsweep, Geocsw, 'Color', orng, 'LineWidth', 1.5);
plot(Dopt_m, GeocOpt, 'o', 'Color', orng, 'MarkerFaceColor', orng, 'MarkerSize', 7);
text(Dopt_m, GeocOpt, sprintf('  best: D = %.2f m, %.1f dBi', Dopt_m, GeocOpt), ...
    'VerticalAlignment', 'bottom');
xline(D, '-', sprintf('design D = %.2f m', D), 'Color', ink2, 'LabelVerticalAlignment', 'bottom');
grid on; xlim(Dsweep([1 end])); ylim([min(G0sw)-5, max(G0sw)+3]);
ylabel('Gain (dBi)');
title('Gain vs. diameter');
legend([h1 h2], 'Peak gain (boresight)', 'Gain at edge of coverage (Earth limb + pointing)', ...
    'Location', 'northwest');

nexttile
plot(Dsweep, HPBWsw, 'Color', blue, 'LineWidth', 1.5); hold on
yline(2*thEOC_deg, '--', sprintf('Earth disk + pointing = %.2f deg', 2*thEOC_deg), 'Color', ink2);
xline(D, '-', 'Color', ink2);
grid on; xlim(Dsweep([1 end])); ylim([0 inf]);
xlabel('Dish diameter D (m)'); ylabel('HPBW (deg)');
title('Half-power beamwidth vs. diameter');

%% Local functions
function F = patShape(u, C)
% Normalised far field (F(0) = 1) of a circular aperture with
% parabolic-on-pedestal illumination, rim field level C.
    u  = max(abs(u), 1e-6);
    L1 = 2*besselj(1,u)./u;
    L2 = 8*besselj(2,u)./u.^2;
    F  = (C*L1 + (1-C)/2*L2)/(C + (1-C)/2);
end
