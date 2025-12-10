function out = CoVis_Control(action, varargin)
% CoVis_Control - User-facing entry helpers for CoViS.
% Usage examples:
%   cfg = CoVis_Control('config', 'Mode', 'PATH');
%   reg = CoVis_Control('registry', names, handles, hues);
%   CoVis_Control('render', cfg, reg);

    switch lower(action)
        case 'config'
            out = make_config(varargin{:});
        case 'registry'
            out = CoVis_Math('make_registry', varargin{:});
        case 'render'
            CoVis_Render(varargin{:});
            out = [];
        otherwise
            error('CoVis_Control:UnknownAction', 'Unknown action %s', action); % guard unsupported verbs
    end
end

function cfg = make_config(varargin)
%MAKE_CONFIG Build ConfigObj with defaults and optional overrides.
    cfg.Mode = 'PATH'; % default display mode
    cfg.Limits = struct('X_Range', [-5, 5], 'Y_Range', [-5, 5]); % default domain bounds
    cfg.Resolution = 200; % default sample density
    cfg.PhaseFreq = 6; % default phase band frequency
    cfg.UseParallel = true; % default to multithread where available
    cfg.UseGPU = true;      % default to GPU if available and supported
    cfg.UseLogZ = false;    % default to linear Z axis
    cfg.UseSymLogPath = false; % default to linear Y/Z for PATH
    cfg.SymLogLinThresh = 1;   % threshold for linear region in symlog transform

    if mod(numel(varargin), 2) ~= 0
        error('CoVis_Control:make_config', 'Overrides must be name-value pairs.'); % enforce name/value convention
    end
    for k = 1:2:numel(varargin)
        name = varargin{k}; % override key
        val = varargin{k+1}; % override value
        switch lower(name)
            case 'mode'
                cfg.Mode = upper(string(val)); % normalize to upper for downstream switch
            case 'limits'
                cfg.Limits = val; % expect struct with X_Range, Y_Range
            case 'resolution'
                cfg.Resolution = val; % sample density override
            case 'phasefreq'
                cfg.PhaseFreq = val; % phase band frequency override
            case 'useparallel'
                cfg.UseParallel = logical(val); % enable/disable parfor usage
            case 'usegpu'
                cfg.UseGPU = logical(val); % enable/disable GPU usage
            case 'uselogz'
                cfg.UseLogZ = logical(val); % enable/disable log scaling on Z axis where applicable
            case 'usesymlogpath'
                cfg.UseSymLogPath = logical(val); % enable symmetric log scaling for PATH Y/Z axes
            case 'symloglinthresh'
                cfg.SymLogLinThresh = val; % linear threshold for symlog transform
            otherwise
                warning('CoVis_Control:UnknownOverride', 'Unknown override %s ignored.', name); % ignore unknown keys gracefully
        end
    end
end
