function c=wv_citation(info)
%WV_CITATION Share the suggested software reference across Help, PDF and JSON.
c.heading='How to Cite This Software';
c.request='We strongly recommend citing Waveform Viewer in your research.';
c.scope='Include the version in publications, preprints and presentations.';
c.authors=['Bai, X., Marquez, E., Huebsch, N., Khokhlova, A., & Silva, J. (' info.year ').'];
c.title=[info.name ' (Version ' info.version ') [Computer software].'];
c.publisher=[info.lab ', ' info.institution '.'];
c.reference=[c.authors ' ' c.title ' ' c.publisher];
c.voluntary='Citation is voluntary and adds no license condition.';
end
