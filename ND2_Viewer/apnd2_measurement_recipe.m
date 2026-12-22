function recipe = apnd2_measurement_recipe(result)
%APND2_MEASUREMENT_RECIPE Treat older saved results as the original amp20 recipe.
recipe="legacy_amp20";
if isfield(result,'measurementRecipe') && ~isempty(result.measurementRecipe)
    recipe=string(result.measurementRecipe);
end
end
