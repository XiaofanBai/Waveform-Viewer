function environment=wv_environment()
%WV_ENVIRONMENT Record versions without machine names, licenses or user paths.
environment=wv_version();
environment.matlab=version;
environment.platform=computer('arch');
environment.signal=ver('signal');
environment.image=ver('images');
environment.deployed=isdeployed;
end
