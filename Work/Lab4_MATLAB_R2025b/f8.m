function results = f8(varargin)
% F8 Compatibility entry point for the rewritten MATLAB R2025b laboratory.
% The original GUIDE implementation is preserved as f8_legacy_2010.m.
% Run lab_4 instead of opening the old f8.fig interface.

if nargin > 0
    error('Lab4:LegacyGUIDECallback', ...
        ['The old GUIDE callback interface is no longer used. ' ...
         'Run lab_4 from the MATLAB Command Window.']);
end

results = lab_4();
end
