function out = CoVis_Math(action, varargin)
% CoVis_Math - Math kernel utilities for CoViS.
% Usage: out = CoVis_Math('vectorize_sym', symExpr, symVars)
%        out = CoVis_Math('nu', x)
%        out = CoVis_Math('make_registry', names, handles, hues)
%        out = CoVis_Math('validate_registry', registry)
%
% Dispatches to local helpers so the public API stays small; local
% functions are defined below for direct unit-level access.

switch lower(action)
    case 'vectorize_sym'
        out = vectorize_sym(varargin{:});
    case 'nu'
        out = nu_volterra(varargin{:});
    case 'gamma_safe'
        out = gamma_safe(varargin{:});
    case 'make_registry'
        out = make_registry(varargin{:});
    case 'validate_registry'
        out = validate_registry(varargin{:});
    otherwise
        error('CoVis_Math:UnknownAction', 'Unknown action: %s', action); % guard unsupported verbs
end

end

% --- Symbolic to vectorized function handle ---
function fh = vectorize_sym(symExpr, symVars)
%VECTORIZE_SYM Convert symbolic expression to vectorized function handle.
% symExpr : symbolic expression (sym)
% symVars : vector of symbolic variables (order defines input order)
% Returns: function_handle accepting arrays.

    if ~isa(symExpr, 'sym')
        error('CoVis_Math:vectorize_sym', 'symExpr must be symbolic.');
    end
    if ~all(arrayfun(@(s) isa(s, 'sym'), symVars))
        error('CoVis_Math:vectorize_sym', 'symVars must be symbolic variables.');
    end

    fh = matlabFunction(symExpr, 'Vars', symVars); % let MATLAB build vectorized handle
end

% --- Volterra nu function wrapper ---
function y = nu_volterra(x)
%NU_VOLTERRA Compute Volterra's nu function for vector inputs.
% Definition: nu(x) = integral_0^inf x^t / gamma(t+1) dt
% Uses integral with ArrayValued true, handles complex x.

    x = complex(x); % ensure complex dtype for downstream operations
    y = arrayfun(@(xi) scalar_nu(xi), x); % elementwise evaluation over input grid
end

% --- Gamma wrapper robust to GPU inputs ---
function y = gamma_safe(x)
%GAMMA_SAFE Evaluate gamma elementwise, gathering GPU inputs if needed.
    % if isa(x, 'gpuArray')
    %     x = gather(x); % bring to CPU; MATLAB gamma GPU support may be limited for complex inputs
    % end
    x = full(x); % ensure dense
    
    if isreal(x)
        y = gamma(x);
    else
        % This handles the "Input must be real and full" error for complex args
        y = reshape(double(gamma(sym(x))), size(x));
    end
end

function val = scalar_nu(xi)
%SCALAR_NU Scalar evaluation using integral on [0, Inf].
    logx = log(xi); % complex log keeps phase; reduces overflow risk
    integrand = @(t) exp(t .* logx - gammaln(t + 1)); % log-domain formulation: xi^t / gamma(t+1)
    try
        % ArrayValued integral over [0, Inf]; tolerances balance speed and stability
        val = integral(integrand, 0, Inf, 'ArrayValued', true, 'RelTol', 1e-6, 'AbsTol', 1e-9);
    catch ex
        warning('CoVis_Math:NuIntegralFailed', 'nu(x) integral failed at x=%g%+gi: %s', real(xi), imag(xi), ex.message); % surface gaps instead of hard failure
        val = NaN + 1i*NaN; % mark failure for plotting gaps
    end
end

% --- Registry helpers ---
function registry = make_registry(names, handles, hues)
%MAKE_REGISTRY Construct FunctionRegistry struct array.
    if numel(names) ~= numel(handles) || numel(names) ~= numel(hues)
        error('CoVis_Math:make_registry', 'names, handles, hues must have equal length.');
    end
    n = numel(names); % number of registered functions
    registry = repmat(struct('Name', '', 'Handle', [], 'BaseHue', 0), 1, n); % preallocate struct array
    for k = 1:n
        registry(k).Name = names{k}; % legend label
        registry(k).Handle = handles{k}; % callable vectorized handle
        registry(k).BaseHue = hues(k); % base hue identity [0,1]
    end
    validate_registry(registry); % ensure shapes and ranges are correct
end

function registry = validate_registry(registry)
%VALIDATE_REGISTRY Ensure registry has required fields and valid ranges.
    reqFields = {'Name', 'Handle', 'BaseHue'};
    for f = reqFields
        if ~isfield(registry, f{1})
            error('CoVis_Math:validate_registry', 'Missing field %s in registry.', f{1}); % fail fast on schema mismatch
        end
    end
    for k = 1:numel(registry)
        if ~isa(registry(k).Handle, 'function_handle')
            error('CoVis_Math:validate_registry', 'Registry entry %d Handle must be function_handle.', k); % require callable
        end
        if ~(isnumeric(registry(k).BaseHue) && isscalar(registry(k).BaseHue) && registry(k).BaseHue >= 0 && registry(k).BaseHue <= 1)
            error('CoVis_Math:validate_registry', 'Registry entry %d BaseHue must be scalar in [0,1].', k); % constrain hue domain
        end
    end
end
