%% 0 Select image and define default parameters 
%% 0.1 Select image
% [filepath,~,~] = fileparts(mfilename('fullpath'));
[scriptDir,~,~] = fileparts(which('combineMosaics.m'));
imageFile = fullfile(scriptDir,'input','Picture1.jpg');
disp(imageFile)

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
% TODO -> Check what they do
numberOfChecks = 4;
defaultConeMosaicResponseTemporalSupportSeconds = [0];

rgcMosaicNames = {...
        'JCNpaperFovealMosaic' ...
        'JCNpaperTemporal2DegsMosaic'  ...
        'JCNpaperTemporal4DegsMosaic' ...
        'JCNpaperTemporal7DegsMosaic' ...
        'JCNpaperTemporal10DegsMosaic' ...
        'JCNpaperTemporal14DegsMosaic'
};

% Idea: use...
% parpool(5)
% parfor rgcMosaicIdx = 2:6
%
% Check if parpool 6 is also possible and then let 1 worker run the foveal
% patch just once?

%% 1. Compute foveal mosaic responses
tic

%% 1.1 Define foveal mosaic and stimulus computation
% rgcMosaicName = 'JCNpaperFovealMosaic';
rgcMosaicIdx = 1;
rgcMosaicName = rgcMosaicNames{rgcMosaicIdx};

% Load the mRGCMosaic and the optics that were used to optimize it
% See t_mRGCMosaicBasic for why 'wavefrontSpatialSamples' is set below
% the default of 501.
% [mosaic, optics]
[mRGCMosaicFovea, OIFovea] = mRGCMosaic.loadPrebakedMosaic(...
    coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
    'computeTheMosaicOptics', true, ...
    'wavefrontSpatialSamples', 301);

% Noise-free responses
mRGCMosaicFovea.inputConeMosaic.noiseFlag = 'none';
mRGCMosaicFovea.noiseFlag = 'none';

toc

%% 1.2 Compute foveal stimulus image
tic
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

% Compute the mRGC mosaic response using the default mRGC-RF gains
mRGCMosaicResponseDefaultGainFovea = mRGCMosaicFovea.compute( ...
    coneMosaicResponseFovea, defaultConeMosaicResponseTemporalSupportSeconds);

toc  % Elapsed time is 91.473418 seconds.

%% TODO
% Think about if we want to use a different gain method for computing 
% mRGC responses
% Idea: Response gains should be approximately the same across the
% different patches?

% % Retrieve the default rgcRFgains
% defaultRGCRFgains = mRGCMosaicFovea.responseGains;
% 
% % Set the rgcRFgains as 1 / center-integrated retinal cone apertures
% method = '1/integrated center retinal cone apertures';
% maxGain = 8.5e-12;
% methodParams = maxGain;
% mRGCMosaicFovea.setPeakGains(method, methodParams);
% 
% % Compute the mRGC mosaic response using the integrated cone aperture gain
% theMRGCMosaicResponseIntegratedConeApertureBasedGain = theMRGCMosaic.compute( ...
% theConeMosaicResponse, defaultConeMosaicResponseTemporalSupportSeconds);

%% 2. Compute temporal 2 degrees mosaic responses
tic

%% 2.1 Define temporal 2 degrees mosaic and stimulus computation
% rgcMosaicName = 'JCNpaperTemporal2DegsMosaic';
rgcMosaicIdx = 2;
rgcMosaicName = rgcMosaicNames{rgcMosaicIdx};


% Load the mRGCMosaic and the optics that were used to optimize it
% See t_mRGCMosaicBasic for why 'wavefrontSpatialSamples' is set below
% the default of 501.
[mRGCMosaicTemporal2Degs, OITemporal2Degs] = mRGCMosaic.loadPrebakedMosaic(...
    coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
    'computeTheMosaicOptics', true, ...
    'wavefrontSpatialSamples', 301);

% Noise-free responses
mRGCMosaicTemporal2Degs.inputConeMosaic.noiseFlag = 'none';
mRGCMosaicTemporal2Degs.noiseFlag = 'none';

%% 2.2 Compute temporal 2 degrees stimulus image
% Use the wavelength samples of the already-loaded optics.
waveTemporal2Degs = oiGet(OITemporal2Degs, 'wave');

% Convert the RGB photograph into an ISET scene.
stimulusSceneTemporal2Degs = sceneFromFile(imageFile, 'rgb', [], displayFile, waveTemporal2Degs);

% Keep the existing angular field-of-view setting.
stimulusSceneTemporal2Degs = sceneSet(stimulusSceneTemporal2Degs, 'fov', imageFOVDegs);

% Compute the retinal image
stimulusRetinalImageTemporal2Degs = oiCompute(OITemporal2Degs, stimulusSceneTemporal2Degs);

%% 2.3 Compute temporal 2 degrees mosaic responses (cone and mRGC)
% Compute the cone mosaic response
coneMosaicResponseTemporal2Degs = mRGCMosaicTemporal2Degs.inputConeMosaic.compute(...
    stimulusRetinalImageTemporal2Degs, ...
    'opticalImagePositionDegs', mRGCMosaicTemporal2Degs.eccentricityDegs);

% Compute the mRGC mosaic response using the default mRGC-RF gains
mRGCMosaicResponseDefaultGainTemporal2Degs = mRGCMosaicTemporal2Degs.compute( ...
    coneMosaicResponseTemporal2Degs, ...
    defaultConeMosaicResponseTemporalSupportSeconds);

toc  % Elapsed time is 30.201740 seconds.

%% 0.5 Determine wedge size
eccentricityMax = 15;  % Results in a 30 degree FOV.

% Calculate number of wedges
outerPatchHalfHeightDeg = 2.5;  % Half the height of Temporal14Degs patch/mosaic

maxWedgeWidthDeg = 2 * asind(outerPatchHalfHeightDeg / eccentricityMax);
unroundedWedgeCount = 360 / maxWedgeWidthDeg;   % About 18.7616 wedges before rounding up
numberOfWedges = ceil(unroundedWedgeCount);     % 19

wedgeWidthDeg = 360 / numberOfWedges;   % About 18.9474 degrees
halfWedgeWidthDeg = wedgeWidthDeg / 2;  % About 9.4737 degrees

% Temporal meridian is along the negative x-axis
temporalMeridianInDeg = 180;

%% 2.6 Rotate image
% TODO:
% 1. Check if there are any existing functions or parameters that allow us
% to do this in the ISETBio and ISETCam packages.
%       - Look at parameters for sceneFromFile or sceneSet.
% 2. If not possible, do we need to apply a rotation to the image, save
% this image, and load it again to create a new ISETCam scene? 
%       - This would make it a bit harder. If so, look if it is possible to
%       add something that allows us to rotate the image and keep the
%       original image dimensions. This should ensure the dimensions and
%       thus also pixel locations etc used in oiCompute, taking into
%       account imageFOVDegs.
%
% 3. Vice versa, we can apply a counter rotation to the eccentricityDegs
% locations of the mRGC receptive field centers. By doing so, the mRGC
% receptive field center locations can be mapped back to the original image

%% 3. Compute temporal 4 degrees mosaic responses
tic

%% 3.1 Define temporal 4 degrees mosaic and stimulus computation
% rgcMosaicName = 'JCNpaperTemporal4DegsMosaic';
rgcMosaicIdx = 3;
rgcMosaicName = rgcMosaicNames{rgcMosaicIdx};

% Load the mRGCMosaic and the optics that were used to optimize it
% See t_mRGCMosaicBasic for why 'wavefrontSpatialSamples' is set below
% the default of 501.
[mRGCMosaicTemporal4Degs, OITemporal4Degs] = mRGCMosaic.loadPrebakedMosaic(...
    coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
    'computeTheMosaicOptics', true, ...
    'wavefrontSpatialSamples', 301);

% Noise-free responses
mRGCMosaicTemporal4Degs.inputConeMosaic.noiseFlag = 'none';
mRGCMosaicTemporal4Degs.noiseFlag = 'none';

%% 3.2 Compute temporal 4 degrees stimulus image
% Use the wavelength samples of the already-loaded optics.
waveTemporal4Degs = oiGet(OITemporal4Degs, 'wave');

% Convert the RGB photograph into an ISET scene.
stimulusSceneTemporal4Degs = sceneFromFile(imageFile, 'rgb', [], displayFile, waveTemporal4Degs);

% Keep the existing angular field-of-view setting.
stimulusSceneTemporal4Degs = sceneSet(stimulusSceneTemporal4Degs, 'fov', imageFOVDegs);

% Compute the retinal image
stimulusRetinalImageTemporal4Degs = oiCompute(OITemporal4Degs, stimulusSceneTemporal4Degs);

%% 3.3 Compute temporal 4 degrees mosaic responses (cone and mRGC)
% Compute the cone mosaic response
coneMosaicResponseTemporal4Degs = mRGCMosaicTemporal4Degs.inputConeMosaic.compute(...
    stimulusRetinalImageTemporal4Degs, ...
    'opticalImagePositionDegs', mRGCMosaicTemporal4Degs.eccentricityDegs);

% Compute the mRGC mosaic response using the default mRGC-RF gains
mRGCMosaicResponseDefaultGainTemporal4Degs = mRGCMosaicTemporal4Degs.compute( ...
    coneMosaicResponseTemporal4Degs, ...
    defaultConeMosaicResponseTemporalSupportSeconds);

toc  % Elapsed time is 73.915648 seconds.

%% 4. Compute temporal 7 degrees mosaic responses
disp('Computing temporal 7 degrees mosaic responses...')
tic

%% 4.1 Define temporal 7 degrees mosaic and stimulus computation
% rgcMosaicName = 'JCNpaperTemporal4DegsMosaic';
rgcMosaicIdx = 4;
rgcMosaicName = rgcMosaicNames{rgcMosaicIdx};

% Load the mRGCMosaic and the optics that were used to optimize it
% See t_mRGCMosaicBasic for why 'wavefrontSpatialSamples' is set below
% the default of 501.
[mRGCMosaicTemporal7Degs, OITemporal7Degs] = mRGCMosaic.loadPrebakedMosaic(...
    coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
    'computeTheMosaicOptics', true, ...
    'wavefrontSpatialSamples', 301);

% Noise-free responses
mRGCMosaicTemporal7Degs.inputConeMosaic.noiseFlag = 'none';
mRGCMosaicTemporal7Degs.noiseFlag = 'none';

%% 4.2 Compute temporal 7 degrees stimulus image
% Use the wavelength samples of the already-loaded optics.
waveTemporal7Degs = oiGet(OITemporal7Degs, 'wave');

% Convert the RGB photograph into an ISET scene.
stimulusSceneTemporal7Degs = sceneFromFile(imageFile, 'rgb', [], displayFile, waveTemporal7Degs);

% Keep the existing angular field-of-view setting.
stimulusSceneTemporal7Degs = sceneSet(stimulusSceneTemporal7Degs, 'fov', imageFOVDegs);

% Compute the retinal image
stimulusRetinalImageTemporal7Degs = oiCompute(OITemporal7Degs, stimulusSceneTemporal7Degs);

%% 4.3 Compute temporal 7 degrees mosaic responses (cone and mRGC)
% Compute the cone mosaic response
coneMosaicResponseTemporal7Degs = mRGCMosaicTemporal7Degs.inputConeMosaic.compute(...
    stimulusRetinalImageTemporal7Degs, ...
    'opticalImagePositionDegs', mRGCMosaicTemporal7Degs.eccentricityDegs);

% Compute the mRGC mosaic response using the default mRGC-RF gains
mRGCMosaicResponseDefaultGainTemporal7Degs = mRGCMosaicTemporal7Degs.compute( ...
    coneMosaicResponseTemporal7Degs, ...
    defaultConeMosaicResponseTemporalSupportSeconds);

toc  % Elapsed time is 70.474772 seconds.

%% 5. Compute temporal 10 degrees mosaic responses
tic

%% 5.1 Define temporal 10 degrees mosaic and stimulus computation
% rgcMosaicName = 'JCNpaperTemporal10DegsMosaic';
rgcMosaicIdx = 5;
rgcMosaicName = rgcMosaicNames{rgcMosaicIdx};

% Load the mRGCMosaic and the optics that were used to optimize it
% See t_mRGCMosaicBasic for why 'wavefrontSpatialSamples' is set below
% the default of 501.
[mRGCMosaicTemporal10Degs, OITemporal10Degs] = mRGCMosaic.loadPrebakedMosaic(...
    coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
    'computeTheMosaicOptics', true, ...
    'wavefrontSpatialSamples', 301);

% Noise-free responses
mRGCMosaicTemporal10Degs.inputConeMosaic.noiseFlag = 'none';
mRGCMosaicTemporal10Degs.noiseFlag = 'none';

%% 5.2 Compute temporal 10 degrees stimulus image
% Use the wavelength samples of the already-loaded optics.
waveTemporal10Degs = oiGet(OITemporal10Degs, 'wave');

% Convert the RGB photograph into an ISET scene.
stimulusSceneTemporal10Degs = sceneFromFile(imageFile, 'rgb', [], displayFile, waveTemporal10Degs);

% Keep the existing angular field-of-view setting.
stimulusSceneTemporal10Degs = sceneSet(stimulusSceneTemporal10Degs, 'fov', imageFOVDegs);

% Compute the retinal image
stimulusRetinalImageTemporal10Degs = oiCompute(OITemporal10Degs, stimulusSceneTemporal10Degs);

%% 5.3 Compute temporal 10 degrees mosaic responses (cone and mRGC)
% Compute the cone mosaic response
coneMosaicResponseTemporal10Degs = mRGCMosaicTemporal10Degs.inputConeMosaic.compute(...
    stimulusRetinalImageTemporal10Degs, ...
    'opticalImagePositionDegs', mRGCMosaicTemporal10Degs.eccentricityDegs);

% Compute the mRGC mosaic response using the default mRGC-RF gains
mRGCMosaicResponseDefaultGainTemporal10Degs = mRGCMosaicTemporal10Degs.compute( ...
    coneMosaicResponseTemporal10Degs, ...
    defaultConeMosaicResponseTemporalSupportSeconds);

toc  % Elapsed time is 57.610580 seconds.

%% 6. Compute temporal 14 degrees mosaic responses
tic

%% 6.1 Define temporal 14 degrees mosaic and stimulus computation
% rgcMosaicName = 'JCNpaperTemporal10DegsMosaic';
rgcMosaicIdx = 6;
rgcMosaicName = rgcMosaicNames{rgcMosaicIdx};

% Load the mRGCMosaic and the optics that were used to optimize it
% See t_mRGCMosaicBasic for why 'wavefrontSpatialSamples' is set below
% the default of 501.
[mRGCMosaicTemporal14Degs, OITemporal14Degs] = mRGCMosaic.loadPrebakedMosaic(...
    coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
    'computeTheMosaicOptics', true, ...
    'wavefrontSpatialSamples', 301);

% Noise-free responses
mRGCMosaicTemporal14Degs.inputConeMosaic.noiseFlag = 'none';
mRGCMosaicTemporal14Degs.noiseFlag = 'none';

%% 6.2 Compute temporal 14 degrees stimulus image
% Use the wavelength samples of the already-loaded optics.
waveTemporal14Degs = oiGet(OITemporal14Degs, 'wave');

% Convert the RGB photograph into an ISET scene.
stimulusSceneTemporal14Degs = sceneFromFile(imageFile, 'rgb', [], displayFile, waveTemporal14Degs);

% Keep the existing angular field-of-view setting.
stimulusSceneTemporal14Degs = sceneSet(stimulusSceneTemporal14Degs, 'fov', imageFOVDegs);

% Compute the retinal image
stimulusRetinalImageTemporal14Degs = oiCompute(OITemporal14Degs, stimulusSceneTemporal14Degs);

%% 6.3 Compute temporal 14 degrees mosaic responses (cone and mRGC)
% Compute the cone mosaic response
coneMosaicResponseTemporal14Degs = mRGCMosaicTemporal14Degs.inputConeMosaic.compute(...
    stimulusRetinalImageTemporal14Degs, ...
    'opticalImagePositionDegs', mRGCMosaicTemporal14Degs.eccentricityDegs);

% Compute the mRGC mosaic response using the default mRGC-RF gains
mRGCMosaicResponseDefaultGainTemporal14Degs = mRGCMosaicTemporal14Degs.compute( ...
    coneMosaicResponseTemporal14Degs, ...
    defaultConeMosaicResponseTemporalSupportSeconds);

toc  % Elapsed time is 69.794026 seconds.





%% ===== Visualizations =====
close;

% TODO:
% 1. Do this for all mosaics
%       - Only need to check if eccentricityDegs <= eccentricityMax for
%       last patch, but can keep it to later create an always working
%       function.
% 2. Determine if need to apply to all variables in mRGCMosaic structs or
% that we just want to keep the positions and responses

saveFigures = true;

alphaVal = 0.3;

fig = figure('Name','Wedge Mosaic', ...
             'WindowState', 'maximized');

%% 1.4 Visualize foveal cut
% Get the mRGC RF positions in degrees along a meridian
xyDegs = mRGCMosaicFovea.rgcRFpositionsDegs;

% Convert RF center positions to polar angle and radial eccentricity.
[~, eccentricityDegs] = cart2pol(xyDegs(:,1), xyDegs(:,2));

% Check what mRGC RF positions are in our defined wedge
inWedge = eccentricityDegs <= 1;

% Only keep mRGC RF positions that are in our defined wedge
xyDegsSelected = xyDegs(inWedge, :);

% Visualize cut
s1 = scatter(xyDegsSelected(:,1), xyDegsSelected(:,2), ...
             'filled', ...
             'DisplayName', 'Fovea');
s1.MarkerFaceAlpha = alphaVal;

%% 2.4 Determine if mRGC RF positions are in our wedge based on polar coordinates
% Get the mRGC RF positions in degrees along a meridian
xyDegs = mRGCMosaicTemporal2Degs.rgcRFpositionsDegs;

% Convert RF center positions to polar angle and radial eccentricity.
[thetaRads, eccentricityDegs] = cart2pol(xyDegs(:,1), xyDegs(:,2));
thetaDegs = rad2deg(thetaRads);

% Compute how for from the temporal meridian the mRGC RF positions are
angleFromCenter = temporalMeridianInDeg - abs(thetaDegs);

% Only keep cells that are not in the next patch
nonDuplicate = xyDegs(:,1) >= -2.5;

% Check what mRGC RF positions are in our defined wedge
inWedge = (angleFromCenter <= halfWedgeWidthDeg) & ...
          (eccentricityDegs <= eccentricityMax);

% Only keep mRGC RF positions that are in our defined wedge
xyDegsSelected = xyDegs(nonDuplicate & inWedge, :);

% Visualize cut
hold on;
s2 = scatter(xyDegsSelected(:,1), xyDegsSelected(:,2), ...
             'filled', ...
             'DisplayName', 'Temporal 2 degrees');
s2.MarkerFaceAlpha = alphaVal;
hold off;

%%
if saveFigures
    fig = gcf;
    
    if isMATLABReleaseOlderThan("R2025a")
        saveas(fig, "fovea-temp2deg.svg")
        exportgraphics(fig, "fovea-temp2deg.png", Resolution=300)
    else
        exportgraphics(fig, "fovea-temp2deg.svg", BackgroundColor="none")
        exportgraphics(fig, "fovea-temp2deg.png", Resolution=300, Padding=40)
    end
end

%% 3.4 Determine if mRGC RF positions are in our wedge based on polar coordinates
% Get the mRGC RF positions in degrees along a meridian
xyDegs = mRGCMosaicTemporal4Degs.rgcRFpositionsDegs;

% Convert RF center positions to polar angle and radial eccentricity.
[thetaRads, eccentricityDegs] = cart2pol(xyDegs(:,1), xyDegs(:,2));
thetaDegs = rad2deg(thetaRads);

% Compute how for from the temporal meridian the mRGC RF positions are
angleFromCenter = temporalMeridianInDeg - abs(thetaDegs);

% Only keep cells that are not in the next patch
nonDuplicate = xyDegs(:,1) >= -5.0;

% Check what mRGC RF positions are in our defined wedge
inWedge = (angleFromCenter <= halfWedgeWidthDeg) & ...
          (eccentricityDegs <= eccentricityMax);

% Only keep mRGC RF positions that are in our defined wedge
xyDegsSelected = xyDegs(nonDuplicate & inWedge, :);

% Visualize cut
hold on;
s2 = scatter(xyDegsSelected(:,1), xyDegsSelected(:,2), ...
             'filled', ...
             'DisplayName', 'Temporal 4 degrees');
s2.MarkerFaceAlpha = alphaVal;

%% 4.4 Determine if mRGC RF positions are in our wedge based on polar coordinates
% Get the mRGC RF positions in degrees along a meridian
xyDegs = mRGCMosaicTemporal7Degs.rgcRFpositionsDegs;

% Convert RF center positions to polar angle and radial eccentricity.
[thetaRads, eccentricityDegs] = cart2pol(xyDegs(:,1), xyDegs(:,2));
thetaDegs = rad2deg(thetaRads);

% Compute how for from the temporal meridian the mRGC RF positions are
angleFromCenter = temporalMeridianInDeg - abs(thetaDegs);

% Only keep cells that are not in the next patch
nonDuplicate = xyDegs(:,1) >= -8;

% Check what mRGC RF positions are in our defined wedge
inWedge = (angleFromCenter <= halfWedgeWidthDeg) & ...
          (eccentricityDegs <= eccentricityMax);

% Only keep mRGC RF positions that are in our defined wedge
xyDegsSelected = xyDegs(nonDuplicate & inWedge, :);

% Visualize cuts
hold on;
s3 = scatter(xyDegsSelected(:,1), xyDegsSelected(:,2), ...
             'filled', ...
             'DisplayName', 'Temporal 7 degrees');
s3.MarkerFaceAlpha = alphaVal;

%% 5.4 Determine if mRGC RF positions are in our wedge based on polar coordinates
% Get the mRGC RF positions in degrees along a meridian
xyDegs = mRGCMosaicTemporal10Degs.rgcRFpositionsDegs;

% Convert RF center positions to polar angle and radial eccentricity.
[thetaRads, eccentricityDegs] = cart2pol(xyDegs(:,1), xyDegs(:,2));
thetaDegs = rad2deg(thetaRads);

% Compute how for from the temporal meridian the mRGC RF positions are
angleFromCenter = temporalMeridianInDeg - abs(thetaDegs);

% Only keep cells that are not in the next patch
nonDuplicate = xyDegs(:,1) >= -11.5;

% Check what mRGC RF positions are in our defined wedge
inWedge = (angleFromCenter <= halfWedgeWidthDeg) & ...
          (eccentricityDegs <= eccentricityMax);

% Only keep mRGC RF positions that are in our defined wedge
xyDegsSelected = xyDegs(nonDuplicate & inWedge, :);

% Visualize cuts
hold on;
s4 = scatter(xyDegsSelected(:,1), xyDegsSelected(:,2), ...
             'filled', ...
             'DisplayName', 'Temporal 10 degrees');
s4.MarkerFaceAlpha = alphaVal;

%% 6.4 Determine if mRGC RF positions are in our wedge based on polar coordinates
% Get the mRGC RF positions in degrees along a meridian
xyDegs = mRGCMosaicTemporal14Degs.rgcRFpositionsDegs;

% Convert RF center positions to polar angle and radial eccentricity.
[thetaRads, eccentricityDegs] = cart2pol(xyDegs(:,1), xyDegs(:,2));
thetaDegs = rad2deg(thetaRads);

% Compute how for from the temporal meridian the mRGC RF positions are
angleFromCenter = temporalMeridianInDeg - abs(thetaDegs);

% Check what mRGC RF positions are in our defined wedge
inWedge = (angleFromCenter <= halfWedgeWidthDeg) & ...
          (eccentricityDegs <= eccentricityMax);

% Only keep mRGC RF positions that are in our defined wedge
xyDegsSelected = xyDegs(inWedge, :);

% Visualize cuts
hold on;
s5 = scatter(xyDegsSelected(:,1), xyDegsSelected(:,2), ...
             'filled', ...
             'DisplayName', 'Temporal 14 degrees');
s5.MarkerFaceAlpha = alphaVal;
hold off;

%%
title('Wedge''s ganglion cell mosaics')
xlim([-15.1,-0.9]);
xticks(-15:-1);
lgd = legend('Location', 'best', ...
             'Box', 'off', ...
             'FontSize', 12);
title(lgd, 'Retinal patches')

%%
if saveFigures
    fig = gcf;
    
    if isMATLABReleaseOlderThan("R2025a")
        saveas(fig, "wedge.svg")
        exportgraphics(fig, "wedge.png", Resolution=300)
    else
        exportgraphics(fig, "wedge.svg", BackgroundColor="none")
        exportgraphics(fig, "wedge.png", Resolution=300, Padding=40)
    end
end
