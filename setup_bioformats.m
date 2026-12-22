function folder = setup_bioformats(archive,existingFolder)
%SETUP_BIOFORMATS Install the official OME reader for this MATLAB user.
% Run setup_bioformats to download, or pass a local bfmatlab.zip path.
% The viewer itself never downloads files in the background.
if ~usejava('jvm')
    error('WV:JavaRequired','Restart MATLAB with Java enabled.');
end
folder = fullfile(prefdir,'WaveformViewer','BioFormats-8.5.0','bfmatlab');
if nargin == 2
    % Verification only. Never download or modify an existing installation.
    folder = existingFolder;
elseif ~isfolder(folder) || nargin > 0
    work = tempname;
    mkdir(work);
    cleanup = onCleanup(@()rmdir(work,'s'));
    if nargin == 0
        url = 'https://downloads.openmicroscopy.org/bio-formats/8.5.0/artifacts/bfmatlab.zip';
        fprintf('Downloading Bio-Formats 8.5.0 from OME.\n');
        archive = websave(fullfile(work,'bfmatlab.zip'),url,weboptions('Timeout',120));
    end
    local = fullfile(work,'verified.zip');
    copyfile(archive,local);
    verifyFile(local,'7acc8148580685cc7bcac6fcd21e49e4e3a76cf5056ff6d5281a5eca42e47462');
    if ~isfolder(folder)
        unzip(local,work);
        verifyReader(fullfile(work,'bfmatlab'));
        parent = fileparts(folder);
        if ~isfolder(parent), mkdir(parent); end
        if isfolder(folder), error('WV:ConcurrentInstall','Run setup_bioformats again.'); end
        movefile(fullfile(work,'bfmatlab'),folder);
    end
end
verifyReader(folder);
addpath(folder,'-begin');
[ready,v] = bfCheckJavaPath();
if ~ready || ~strcmp(char(v),'8.5.0')
    error('WV:ReaderConflict','Restart MATLAB without other Bio-Formats versions and run setup_bioformats again.');
end
fprintf('Bio-Formats 8.5.0 is ready in %s\n',folder);
end

function verifyReader(folder)
% Hash every wrapper and the reader before loading any code.
verifyFile(fullfile(folder,'bfCheckJavaMemory.m'),'cdeef3238477733fd0304b636b09c0e3b5aa7a2ee939ce3f923033aa389ddcf6');
verifyFile(fullfile(folder,'bfCheckJavaPath.m'),'695b2903e93e467b44b3efddd55d1860eddf9c87578d0fd462cdfa86e40f733f');
verifyFile(fullfile(folder,'bfGetFileExtensions.m'),'21bb79ae03db6d5e34b55755acca25cfdf7411ce3359dba5f8e1c8d458cddf09');
verifyFile(fullfile(folder,'bfGetPlane.m'),'8f2ee4492a5bf872dec2b14dc5cf9d0e4ac8174a3d7eebd838c97f130b31afad');
verifyFile(fullfile(folder,'bfGetPlaneAtZCT.m'),'01e52928debdc81e94b0a201bd9ef6c69b302eb6da7c1157bd8d09301a40f5bb');
verifyFile(fullfile(folder,'bfGetReader.m'),'8d2361031eb6f7e56e052ff41e308b9443e3f4a2ea987045fa59f65bd418ad2e');
verifyFile(fullfile(folder,'bfInitLogging.m'),'c9a385d6584e222580f763a18998ac18da475d87deedc3b94bce73ed76acf011');
verifyFile(fullfile(folder,'bfOpen3DVolume.m'),'d0172a343b9ef31c2c3676f817c9f782c65f6863c9aae060c7f272b49c6523b5');
verifyFile(fullfile(folder,'bfTestInRange.m'),'a0ab8d572c291cc139018e12e5a18a482b2b75b07b23bbeebc3c2e45b6abe572');
verifyFile(fullfile(folder,'bfUpgradeCheck.m'),'4e34f577e657a3a825e6fd16388a8a9607205e45a68b44e8025e3e1db9599842');
verifyFile(fullfile(folder,'bfopen.m'),'12025fe5da8608ee46a0d5664a2b850271ca3a9a119d1dc4b03efb5c1b0822ce');
verifyFile(fullfile(folder,'bfsave.m'),'5fabfd32d46930af661da5a1701e3bc456cbe151dcd81aac267971469a13fab0');
verifyFile(fullfile(folder,'createMinimalOMEXMLMetadata.m'),'e3e9a117ef7c4638d95163a7bd0a5f6fcef7c904da000722a7f465370972050d');
verifyFile(fullfile(folder,'private','is_octave.m'),'36afc789718cea3f58d1e9a39786d1c701c44ad7a6021e38b15cccfdafe66273');
verifyFile(fullfile(folder,'bioformats_package.jar'),'c6e60665d53a334b66e4d635340151f403dfe57a64704c573dd4c03b873befb9');
end

function verifyFile(file,expected)
if ~isfile(file)
    error('WV:MissingReaderFile','Missing %s. Move the incomplete installation aside and rerun setup_bioformats.',file);
end
md = java.security.MessageDigest.getInstance('SHA-256');
bytes = java.nio.file.Files.readAllBytes(java.io.File(char(file)).toPath());
hash = lower(reshape(dec2hex(typecast(md.digest(bytes),'uint8'),2).',1,[]));
if ~strcmp(hash,expected)
    error('WV:ReaderIntegrity','SHA-256 mismatch for %s. Use the official OME 8.5.0 distribution.',file);
end
end
