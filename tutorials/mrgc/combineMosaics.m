%% 0.1 Select image
[filepath,~,~] = fileparts(mfilename('fullpath'));
imageFile = fullfile(filepath,'input','Picture1.jpg');

% Define image Field-of-View (FOV) in degrees
imageFOVDegs = 30.0;

%% 0.2 Set default display settings
% Example display calibration supplied with ISETCam.
% See ./isetcam/data/displays for other examples, 
% e.g. 'LCD-Apple.mat', 'LCD-Dell.mat', 'LCD-HP.mat', etc.
displayFile = 'LCD-Apple.mat';

%% 0.3 Set default mosaic specifiers for selecting prebaked mRGC mosaics
coneMosaicSpecies = 'human';
opticsSubjectName = 'JCNpaperDefaultSubject';
targetVisualSTFdescriptor = 'default';

%% 0.4 Other default settings?
numberOfChecks = 4;

%% 1.1 Define foveal mosaic and stimulus computation
rgcMosaicName = 'JCNpaperFovealMosaic';

% Load the mRGCMosaic and the optics that were used to optimize it
% See t_mRGCMosaicBasic for why 'wavefrontSpatialSamples' is set below
% the default of 501.
[mRGCMosaicFovea, OIFovea] = mRGCMosaic.loadPrebakedMosaic(...
    coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
    'computeTheMosaicOptics', true, ...
    'wavefrontSpatialSamples', 301);

% Noise-free responses
mRGCMosaicFovea.inputConeMosaic.noiseFlag = 'none';
mRGCMosaicFovea.noiseFlag = 'none';

%% 1.2 Compute foveal stimulus image
% Use the wavelength samples of the already-loaded optics.
waveFovea = oiGet(OIFovea, 'wave');

% Convert the RGB photograph into an ISET scene.
stimulusSceneFovea = sceneFromFile(imageFile, 'rgb', [], displayFile, waveFovea);

% Keep the existing angular field-of-view setting.
stimulusSceneFovea = sceneSet(stimulusSceneFovea, 'fov', imageFOVDegs);

% Compute the retinal image
stimulusRetinalImageFovea = oiCompute(OIFovea, stimulusSceneFovea);

%% 1.3 Compute foveal mosaic responses (cone and mRGC)
% Compute the cone mosaic response
coneMosaicResponseFovea = mRGCMosaicFovea.inputConeMosaic.compute(...
    stimulusRetinalImageFovea, ...
    'opticalImagePositionDegs', mRGCMosaicFovea.eccentricityDegs);

% Compute the mRGC mosaic response using the default RGCRGgains
% theConeMosaicResponseTemporalSupportSeconds = [0];
mRGCMosaicResponseDefaultGainFovea = mRGCMosaicFovea.compute( ...
    coneMosaicResponseFovea, [0]);


%% Temporal 2 degrees mosaics
rgcMosaicName = 'JCNpaperTemporal2DegsMosaic';

% Load the mRGCMosaic and the optics that were used to optimize it
% See t_mRGCMosaicBasic for why 'wavefrontSpatialSamples' is set below
% the default of 501.
[mRGCMosaic_Temporal2Degs, OI_Temporal2Degs] = mRGCMosaic.loadPrebakedMosaic(...
    coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
    'computeTheMosaicOptics', true, ...
    'wavefrontSpatialSamples', 301);

% Noise-free responses
mRGCMosaic_Temporal2Degs.inputConeMosaic.noiseFlag = 'none';
mRGCMosaic_Temporal2Degs.noiseFlag = 'none';

%% Combining the mosaics

mRGCMosaic_TemporalBar