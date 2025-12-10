% SURFACE demo for CoViS
% Renders holomorphic surfaces with mono-hue phase bands.

addpath('..'); % allow calling project functions

cfg = CoVis_Control('config', 'Mode', 'SURFACE', ...
    'Limits', struct('X_Range', [-3, 3], 'Y_Range', [-3, 3]), ...
    'Resolution', 150, ...
    'PhaseFreq', 6, ...
    'UseParallel', true, ...
    'UseLogZ', true); % prefer parallel eval; GPU default true; toggle UseLogZ to log-scale |f|

f_exp = @(z) exp(z); % exponential surface
f_poly = @(z) z.^3 - 1; % cubic polynomial
f_nu = @(z) CoVis_Math('nu', z); % Volterra nu
f_gamma = @(z) CoVis_Math('gamma_safe', z); % gamma function surface (GPU-safe)

names = {'exp(z)', 'nu(z)', 'gamma(z)'}; % legend labels
handles = {f_exp, f_nu, f_gamma}; % function handles
hues = [0.05, 0.60, 0.33]; % base hues

registry = CoVis_Control('registry', names, handles, hues); % build registry
CoVis_Control('render', cfg, registry); % render SURFACE mode in single axes
