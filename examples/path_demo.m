% PATH demo for CoViS
% Visualizes multiple complex-valued functions along real input x.

addpath('..'); % allow calling project functions

% Config
cfg = CoVis_Control('config', 'Mode', 'PATH', ...
	'Limits', struct('X_Range', [-10, 1], 'Y_Range', [-5, 5]), ...
	'Resolution', 400, ...
	'UseSymLogPath', true); % set true to view Re/Im on symmetric log axes

% Functions
f_exp = @(x) exp(x); % exponential
f_nu = @(x) CoVis_Math('nu', x); % Volterra nu
f_sin = @(x) sin(x); % sine

names = {'exp(x)', 'nu(x)'}; % legend labels
handles = {f_exp, f_nu}; % function handles
hues = [0.02, 0.58]; % base hues (red, cyan)

registry = CoVis_Control('registry', names, handles, hues); % build registry
CoVis_Control('render', cfg, registry); % render PATH mode
