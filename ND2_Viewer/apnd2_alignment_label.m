function label=apnd2_alignment_label(result)
%APND2_ALIGNMENT_LABEL Keep archived amp20 and new lab-v1 output distinguishable.
label='Amp20';
if apnd2_measurement_recipe(result)=="lab_v1_1_0",label='Max dV/dt';end
end
