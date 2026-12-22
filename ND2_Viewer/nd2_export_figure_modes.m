function [medianModes, meanModes] = nd2_export_figure_modes()
%ND2_EXPORT_FIGURE_MODES Matching sets of summary figure styles.
meanModes = ["traces","mean_only","population_envelope", ...
    "population_envelope_simple","mean_std"];
medianModes = ["median_traces","median_only","median_population_envelope", ...
    "median_population_envelope_simple","median_std"];
end
