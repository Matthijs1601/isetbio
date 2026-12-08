%% 0. Select image and define default parameters 
% ===== 0.1 Select image =====
[scriptDir,~,~] = fileparts(which('retinalWedgeImageRotation.m'));
imageFileDir = fullfile(scriptDir,'input','Picture1.jpg');
fprintf('Loading input image... %s\n', imageFileDir)
imageRGB = imread(imageFileDir);

% Make square image (solves issue with image rotation)
[numRows, numCols, ~] = size(imageRGB);
side = min(numRows, numCols);
cropWindow = centerCropWindow2d([numRows, numCols], [side, side]);
imageRGB = imcrop(imageRGB, cropWindow);


% Define image Field-of-View (FOV) in degrees
imageFOVDegs = 30.0;


% ===== 0.2 Default display settings =====
% Example display calibration supplied with ISETCam.
% See ./isetcam/data/displays for other examples, 
% e.g. 'LCD-Apple.mat', 'LCD-Dell.mat', 'LCD-HP.mat', etc.
displaySettings = 'LCD-Apple.mat';


% ===== 0.3 Default mosaic specifiers for pre-baked mRGC mosaics =====
coneMosaicSpecies = 'human';
opticsSubjectName = 'JCNpaperDefaultSubject';
targetVisualSTFdescriptor = 'default';


% ===== 0.4 Other default settings =====
defaultConeMosaicResponseTemporalSupportSeconds = [0];

rgcMosaicNames = {...
    'JCNpaperFovealMosaic'; ...
    'JCNpaperTemporal2DegsMosaic';  ...
    'JCNpaperTemporal4DegsMosaic'; ...
    'JCNpaperTemporal7DegsMosaic'; ...
    'JCNpaperTemporal10DegsMosaic'; ...
    'JCNpaperTemporal14DegsMosaic'
};


% ===== 0.5 Determine wedge size =====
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


%% 1. Load mosaics
mosaicLoadTimer = tic;

% Parallel (parfor-loop) load times:
%   - Elapsed time is 265.080038 seconds.
%   - Elapsed time is 255.175098 seconds.
% Sequential (for-loop) load times:
%   - Elapsed time is 149.959646 seconds.
%   - Elapsed time is 144.406469 seconds.
%   - Elapsed time is 140.107759 seconds.
% So, lets just use a regular for-loop for loading the mosaics + optics...

% TODO:
%   - Make this a function

mRGCMosaicsInWedge = cell(numel(rgcMosaicNames),2);

for i = 1:numel(rgcMosaicNames)
    rgcMosaicName = rgcMosaicNames{i};

    % Load pre-baked mosaic
    [mRGCMosaicPatch, OIPatch] = mRGCMosaic.loadPrebakedMosaic(...
        coneMosaicSpecies, opticsSubjectName, rgcMosaicName, targetVisualSTFdescriptor, ...
        'computeTheMosaicOptics', true, ...
        'wavefrontSpatialSamples', 301);
    
    % Noise-free responses
    mRGCMosaicPatch.inputConeMosaic.noiseFlag = 'none';
    mRGCMosaicPatch.noiseFlag = 'none';
    
    % Store patch mosaic and corresponding optics in wedge variable
    mRGCMosaicsInWedge(i, :) = {mRGCMosaicPatch, OIPatch};
end

% To unpack this again, do:
%   [mRGCMosaicFovea, OIFovea] = mRGCMosaicsInWedge{1, :};

toc(mosaicLoadTimer)

%% 2. Compute mosaic responses for each image rotation
% TODO:
%   - Only needs to be done once for foveal patch. Hence, should later move
%   this out of the loop.
%   - Make this a function

numPatches = size(mRGCMosaicsInWedge, 1);
rotationAnglesDeg = (0:(numberOfWedges - 1)) * wedgeWidthDeg;
numRotations = numel(rotationAnglesDeg);

coneMosaicResponses = cell(numPatches, numRotations);
mRGCMosaicResponses = cell(numPatches, numRotations);

sweepTimer = tic;
for rotationIdx = 1:numRotations
    fprintf("Running rotation %d...\n   -> Image rotated for %.3f degrees\n", rotationIdx, rotationAnglesDeg(rotationIdx))
    % Rotate image based on precomputed wedge width
    rotatedImage = imrotate(imageRGB, rotationAnglesDeg(rotationIdx), 'bilinear', 'crop');

    % The image changes at each angle, so the first patch needs a fresh scene.
    sceneWavelengthsNm = [];

    for patchIdx = 1:numPatches
        % Calculate response of full foveal patch from unrotated image once
        if patchIdx == 1 && rotationIdx > 1
            continue
        end

        [mRGCMosaicPatch, OIPatch] = mRGCMosaicsInWedge{i, :};  % Unpack patch mosaic and optics
        patchOpticsWavelengthsNm = oiGet(OIPatch, 'wave');      % Use wavelength samples of pre-loaded optics
    
        % Within this rotation, reuse the scene if its wavelength samples match.
        if ~isequal(patchOpticsWavelengthsNm, sceneWavelengthsNm)
            % Convert RGB image into an ISET scene, and apply FOV setting
            stimulusScenePatch = sceneFromFile(rotatedImage, 'rgb', [], displaySettings, patchOpticsWavelengthsNm);
            stimulusScenePatch = sceneSet(stimulusScenePatch, 'fov', imageFOVDegs);
            
            sceneWavelengthsNm = patchOpticsWavelengthsNm;
        end
    
        % Apply patch's optics and compute mosaic responses
        retinalImage = oiCompute(OIPatch, stimulusScenePatch);
        coneMosaicResponse = mRGCMosaicPatch.inputConeMosaic.compute( ...
            retinalImage, ...
            'opticalImagePositionDegs', mRGCMosaicPatch.eccentricityDegs);

        coneMosaicResponses{patchIdx, rotationIdx} = coneMosaicResponse;
        mRGCMosaicResponses{patchIdx, rotationIdx} = mRGCMosaicPatch.compute( ...
            coneMosaicResponse, defaultConeMosaicResponseTemporalSupportSeconds);
    end
    toc(sweepTimer)
    fprintf("\n")
end
toc(sweepTimer)

%% 3. Compute mosaic responses (cone and mRGC)
tic

% Parallel (parfor-loop) load times:
%   - Elapsed time is 30.143466 seconds.
%   - Elapsed time is 28.631163 seconds.
% Sequential (for-loop) load times:
%   - Elapsed time is 40.099809 seconds.
%   - Elapsed time is 42.382073 seconds.
%   - Elapsed time is 29.666029 seconds.

% TODO:
%   - Make this a function


coneMosaicResponses = cell(numel(rgcMosaicNames),1);
mRGCMosaicResponses = cell(numel(rgcMosaicNames),1);

for i = 1:numel(rgcMosaicNames)
    % Unpack patch mosaic and optics
    [mRGCMosaicPatch, OIPatch] = mRGCMosaicsInWedge{i, :};
    stimulusRetinalImagePatch = stimulusRetinalImagePatches{i,1};

    % Compute the cone mosaic response
    coneMosaicResponse = mRGCMosaicPatch.inputConeMosaic.compute(...
        stimulusRetinalImagePatch, ...
        'opticalImagePositionDegs', mRGCMosaicPatch.eccentricityDegs);
    
    % Compute the mRGC mosaic response using the default mRGC-RF gains
    mRGCMosaicResponseDefaultGain = mRGCMosaicPatch.compute( ...
        coneMosaicResponse, defaultConeMosaicResponseTemporalSupportSeconds);
    
    % Store responses
    coneMosaicResponses{i,1} = coneMosaicResponse;
    mRGCMosaicResponses{i,1} = mRGCMosaicResponseDefaultGain;
end

toc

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

%% TODO - Image rotation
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

%% 4. Visualizations
% First, it is determined whether the mRGC RF positions are in our defined
% wedge based on their polar coordinates.
% Then, the different cuts of the mRGC mosaics to visualize our wedge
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

% ===== 4.1 Visualizing foveal cut =====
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


% ===== 4.2 Visualizing temporal 2 degrees cut =====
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

% Save figure with foveal mosaic and temporal 2 degrees mosaic 
if false
    fig = gcf;
    
    if isMATLABReleaseOlderThan("R2025a")
        saveas(fig, "fovea-temp2deg.svg")
        exportgraphics(fig, "fovea-temp2deg.png", Resolution=300)
    else
        exportgraphics(fig, "fovea-temp2deg.svg", BackgroundColor="none")
        exportgraphics(fig, "fovea-temp2deg.png", Resolution=300, Padding=40)
    end
end


% ===== 4.3 Visualizing temporal 4 degrees cut =====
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


% % ===== 4.4 Visualizing temporal 7 degrees cut =====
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


% ===== 4.5 Visualizing temporal 10 degrees cut =====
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


% ===== 4.6 Visualizing temporal 14 degrees cut =====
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


% Figure improvements
title('Wedge''s ganglion cell mosaics')
xlim([-15.1,-0.9]);
xticks(-15:-1);
lgd = legend('Location', 'best', ...
             'Box', 'off', ...
             'FontSize', 12);
title(lgd, 'Retinal patches')

% Save wedge figure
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
