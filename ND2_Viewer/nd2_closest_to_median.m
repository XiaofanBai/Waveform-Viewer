function index = nd2_closest_to_median(cycles)
%ND2_CLOSEST_TO_MEDIAN Find the row nearest the pointwise median by MSE.
% The input contains one finite, aligned trace per row.
medianTrace = median(cycles,1);
[~,index] = min(mean((cycles-medianTrace).^2,2));
end
