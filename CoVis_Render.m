function CoVis_Render(ConfigObj, FunctionRegistry)
% CoVis_Render - Visualization engine for CoViS.
% CoVis_Render(ConfigObj, FunctionRegistry)
% ConfigObj fields:
%   Mode: 'PATH' or 'SURFACE'
%   Limits: struct with X_Range, Y_Range (vectors [min max])
%   Resolution: integer grid density
%   PhaseFreq: scalar controlling phase band frequency (SURFACE)
%   UseParallel (optional): logical for SURFACE evaluation
%   UseGPU (optional): logical preference for GPU evaluation
%   UseLogZ (optional): logical to use log scale on Z (SURFACE magnitude only)
%   UseSymLogPath (optional): logical to use symmetric log scale on PATH Y/Z
%   SymLogLinThresh (optional): positive scalar threshold for symlog linear region (PATH)
%
% FunctionRegistry: struct array with fields Name, Handle, BaseHue.

    arguments
        ConfigObj struct
        FunctionRegistry struct
    end

    CoVis_Math('validate_registry', FunctionRegistry); % ensure registry schema valid
    mode = upper(string(ConfigObj.Mode)); % normalize mode casing

    switch mode
        case "PATH"
            render_path(ConfigObj, FunctionRegistry);
        case "SURFACE"
            render_surface(ConfigObj, FunctionRegistry);
        otherwise
            error('CoVis_Render:Mode', 'Unknown mode: %s', ConfigObj.Mode); % guard unsupported modes
    end
end

%% PATH mode renderer
function render_path(cfg, registry)
    x = linspace(cfg.Limits.X_Range(1), cfg.Limits.X_Range(2), cfg.Resolution); % real domain samples
    figure; hold on; grid on;
    % Zero plane for grounding
    fill3([x(1) x(end) x(end) x(1)], [0 0 0 0], [0 0 0 0], [0.8 0.8 0.8], 'FaceAlpha', 0.15, 'EdgeColor', 'none'); % translucent Z=0 reference plane

    useSymlog = isfield(cfg, 'UseSymLogPath') && cfg.UseSymLogPath;
    thresh = 1;
    if isfield(cfg, 'SymLogLinThresh') && cfg.SymLogLinThresh > 0
        thresh = cfg.SymLogLinThresh;
    end

    plotHandles = gobjects(1, numel(registry));
    for k = 1:numel(registry)
        fk = registry(k).Handle;
        y = fk(x); % evaluate along real axis
        if useSymlog
            y_real = symlog_transform(real(y), thresh);
            y_imag = symlog_transform(imag(y), thresh);
        else
            y_real = real(y);
            y_imag = imag(y);
        end
        clr = hsv2rgb([registry(k).BaseHue, 1, 1]); % identity hue mapped to RGB
        h = plot3(x, y_real, y_imag, 'LineWidth', 2.5, 'Color', clr); % 3D line with optional symlog transform
        plotHandles(k) = h;
    end
    xlabel('x'); ylabel('Re(f(x))'); zlabel('Im(f(x))');
    axis vis3d;
    
    % Create legend with pure hue markers (S=1, V=0.5)
    leg = legend(plotHandles, {registry.Name}, 'Location', 'best');
    try
        for k = 1:numel(registry)
            pureColor = hsv2rgb([registry(k).BaseHue, 1, 0.5]);
            if numel(leg.EntryContainer.NodeChildren) >= k
                legIcon = leg.EntryContainer.NodeChildren(k);
                legIcon.Icon.ColorData = uint8([pureColor * 255, 255]');
            end
        end
    catch
        % Fallback if icon structure differs or not accessible in MATLAB version
    end
    view(45, 25); % comfortable 3D angle
end

function out = symlog_transform(vals, linThresh)
%SYML0G_TRANSFORM Symmetric log transform with linear region around zero.
% linThresh defines the half-width of the linear region; values beyond
% +/- linThresh are mapped logarithmically preserving sign.
    a = linThresh;
    mag = abs(vals);
    out = zeros(size(vals));
    linearMask = mag <= a;
    out(linearMask) = vals(linearMask); % linear region
    out(~linearMask) = sign(vals(~linearMask)) .* (a + log10(mag(~linearMask) ./ a));
end

%% SURFACE mode renderer
function render_surface(cfg, registry)
    xr = linspace(cfg.Limits.X_Range(1), cfg.Limits.X_Range(2), cfg.Resolution); % real axis samples
    yr = linspace(cfg.Limits.Y_Range(1), cfg.Limits.Y_Range(2), cfg.Resolution); % imag axis samples
    [X, Y] = meshgrid(xr, yr); % complex grid axes
    Zc = X + 1i * Y; % complex plane grid

    figure; hold on; grid on;
    surfHandles = gobjects(1, numel(registry));

    hasGPUFunc = exist('gpuDeviceCount', 'file') == 2; % guard missing Parallel Toolbox
    gpuCount = 0;
    if hasGPUFunc
        gpuCount = gpuDeviceCount("available"); % count available GPUs
    end
    useGPU = isfield(cfg, 'UseGPU') && cfg.UseGPU && hasGPUFunc && gpuCount > 0; % enable GPU path if possible

    for k = 1:numel(registry)
        fk = registry(k).Handle; % function handle for this surface
        FZ = compute_field(fk, Zc, cfg, useGPU); % evaluate field with GPU/parfor preference
        FZ = sanitize_values(FZ); % replace infs with capped values
        mag = abs(FZ); % height map
        if isfield(cfg, 'UseLogZ') && cfg.UseLogZ
            mag = max(mag, realmin); % avoid log(0)
        end
        phi = angle(FZ); % phase map
        H = registry(k).BaseHue * ones(size(FZ)); % constant hue identity
        kfreq = cfg.PhaseFreq; % band frequency scalar
        % Phase mapping: zero angle -> S=1, V=1; opposite phase -> S=0, V=0
        S = 0.5 + 0.5 * cos(kfreq .* phi);
        V = 0.5 + 0.5 * sin(kfreq .* phi);
        rgb = hsv2rgb(cat(3, H, S, V)); % built-in conversion

        s = surf(X, Y, mag, rgb, 'EdgeColor', 'none', 'FaceAlpha', 0.7); % textured surface
        s.FaceColor = 'texturemap';
        s.DisplayName = registry(k).Name; % keeps legend useful even with texturemap
        surfHandles(k) = s; % retain handle for legend
    end

    xlabel('Re(z)'); ylabel('Im(z)'); zlabel('|f(z)|');
    if isfield(cfg, 'UseLogZ') && cfg.UseLogZ
        set(gca, 'ZScale', 'log'); % log scale for magnitude axis
    end
    view(45, 35); axis vis3d; grid on;
    
    % Create legend with manual patches in pure hue (H, S=1, L=0.5)
    legHandles = gobjects(1, numel(registry));
    legLabels = cell(1, numel(registry));
    for k = 1:numel(registry)
        pureColor = hsv2rgb([registry(k).BaseHue, 1, 1]);
        legHandles(k) = patch(NaN, NaN, pureColor, 'EdgeColor', 'none', 'FaceAlpha', 0.7);
        legLabels{k} = registry(k).Name;
    end
    legend(legHandles, legLabels, 'Location', 'best');
    
    % Add colorbar showing phase encoding for first function's hue
    if numel(registry) > 0
        baseHue = registry(1).BaseHue;
        phaseVals = linspace(-pi, pi, 256)';
        S_map = 0.5 + 0.5 * cos(phaseVals);
        V_map = 0.5 + 0.5 * sin(phaseVals);
        H_map = baseHue * ones(size(phaseVals));
        hsv_map = cat(3, H_map, S_map, V_map);
        cmap = squeeze(hsv2rgb(hsv_map)); % [256 x 3]
        colormap(gca, cmap);
        cb = colorbar('Location', 'east');
        cb.Label.String = sprintf('%s Phase', registry(1).Name);
        cb.Ticks = [0, 0.25, 0.5, 0.75, 1];
        cb.TickLabels = {'-\pi', '-\pi/2', '0', '+\pi/2', '+\pi'};
    end
end

%% Helpers
function FZ = eval_with_parfor(fk, Zc)
% Evaluate function handle over grid using parfor chunking.
    FZ = zeros(size(Zc)); % preallocate output array
    parfor idx = 1:numel(Zc)
        FZ(idx) = fk(Zc(idx)); % per-point evaluation across workers
    end
end

function FZ = compute_field(fk, Zc, cfg, useGPU)
% Prefer GPU, then parfor, then direct evaluation; fallback gracefully.
    if useGPU
        try
            FZg = fk(gpuArray(Zc)); % run on GPU when supported by function
            FZ = gather(FZg); % bring results back to CPU for plotting
            return;
        catch
            % Fall through to CPU paths if GPU is unsupported for this function.
        end
    end

    if isfield(cfg, 'UseParallel') && cfg.UseParallel
        try
            FZ = eval_with_parfor(fk, Zc); % parfor evaluation on CPU workers
            return;
        catch
            % Fall back to serial if parfor unavailable in environment.
        end
    end

    FZ = fk(Zc); % serial fallback
end

function out = sanitize_values(FZ)
% Replace Inf with capped values, preserve NaN for plotting gaps.
    finiteMask = isfinite(FZ);
    if any(~finiteMask, 'all')
        cap = max(abs(FZ(finiteMask)), [], 'all'); % cap based on max finite magnitude
        if isempty(cap) || cap == 0
            cap = 1;
        end
        FZ(~finiteMask) = cap .* exp(1i * angle(FZ(~finiteMask))); % keep phase, cap magnitude
    end
    out = FZ;
end

