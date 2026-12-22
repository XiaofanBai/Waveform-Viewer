function wv_save_plot_pair(ax,series,png,csv)
%WV_SAVE_PLOT_PAIR Finish rendering and writing data before replacing either file.
folder=fileparts(png);
if strlength(folder)==0,folder=pwd;end
if isfolder(png) || isfolder(csv)
    error('WV:InvalidPlotName','Choose a file name that is not a folder.');
end
prefix=string(tempname(folder));
imageFile=prefix+".png";
dataFile=prefix+".csv";
clean=onCleanup(@()discard(imageFile,dataFile));
data=array2table(series.values,'VariableNames',cellstr(series.headers));
writetable(data,dataFile);
exportgraphics(ax,char(imageFile),'Resolution',180,'BackgroundColor','white');
movefile(imageFile,png,'f');
movefile(dataFile,csv,'f');
end

function discard(png,csv)
if isfile(png),delete(png);end
if isfile(csv),delete(csv);end
end
