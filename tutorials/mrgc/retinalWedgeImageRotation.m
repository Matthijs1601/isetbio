%% 0. Select image and define default parameters 
close all;

showFigures = true;

% ===== 0.1 Select image =====
[scriptDir,~,~] = fileparts(which('retinalWedgeImageRotation.m'));
imageFileDir = fullfile(scriptDir,'input','Picture1.jpg');
fprintf('Loading input image... %s\n', imageFileDir)
sourceImageRGB = imread(imageFileDir);

clear scriptDir imageFileDir;

if showFigures, figure; imshow(sourceImageRGB); end

% preprocessImageRGB(imageRGB, upsampleScale)
imageRGB = preprocessImageRGB(sourceImageRGB, 2);

if showFigures
    figure; imshow(imageRGB);

    % imrotate(...) without upsampling first:
    %   - method: 'nearest', 'bilinear', 'bicubic'
    %       - 'nearest': jagged lines, but retains exact colors
    %       - 'bilinear': straighter lines, "intermediate" colors
    % If upsampled first, lines also look straight with 'nearest'
    rotatedImage = imrotate(imageRGB, 360/19, 'nearest', 'crop');
    figure; imshow(rotatedImage);
    clear rotatedImage;
end


%%
% ===== 0.2 Default display settings =====
% Example display calibration supplied with ISETCam.
% See ./isetcam/data/displays for other examples, 
% e.g. 'LCD-Apple.mat', 'LCD-Dell.mat', 'LCD-HP.mat', etc.
displayPresetName = 'LCD-Apple.mat';
displayCalibration = displayCreate(displayPresetName);

% ===== 0.3 Default mosaic specifiers for pre-baked mRGC mosaics =====
defaultMosaicSettings.coneMosaicSpecies = 'human';
defaultMosaicSettings.opticsSubjectName = 'JCNpaperDefaultSubject';
defaultMosaicSettings.targetVisualSTFdescriptor = 'default';

% ===== 0.4 Other default settings =====
defaultMosaicSettings.coneMosaicResponseTemporalSupportSeconds = [0];

%% Retina Simulation Settings
% ===== Define image Field-of-View (FOV) =====
imageFOVinDegs = 30.0;  % in degrees

% ===== Retina Simulation Settings =====
maxEccentricity = 15;  % Results in a 30 degree FOV.
rgcMosaicNames = {...
    'JCNpaperFovealMosaic'; ...
    'JCNpaperTemporal2DegsMosaic';  ...
    'JCNpaperTemporal4DegsMosaic'; ...
    'JCNpaperTemporal7DegsMosaic'; ...
    'JCNpaperTemporal10DegsMosaic'; ...
    'JCNpaperTemporal14DegsMosaic'
    };

%% 1. Load mosaics and optics
%   - 159.039459 seconds
tic
mRGCMosaicsInWedge = loadPrebakedMosaicsAndOptics(rgcMosaicNames, defaultMosaicSettings);
toc

% To unpack this again, do:
%   [mRGCMosaicPatch, OIPatch] = mRGCMosaicsInWedge{1, :};


%% 2. Compute mosaic responses for each image rotation

% Compute number of wedges
numberOfWedges = computeNumberOfWedges(rgcMosaicNames, maxEccentricity, defaultMosaicSettings);

% Compute angles of rotation for each wedge
wedgeWidthDeg = 360 / numberOfWedges;
rotationAnglesDeg = (0:(numberOfWedges - 1)) * wedgeWidthDeg;

% Get number of patches and number of wedge rotations
numPatches = size(mRGCMosaicsInWedge, 1);
numRotations = numel(rotationAnglesDeg);

%%
% TODO:
%   - Make this a function

coneMosaicResponses = cell(numPatches, numRotations);

tic
% Compute the foveal response once, using the unrotated image.
[fovealMosaic, fovealOptics] = mRGCMosaicsInWedge{1, :};
fovealCones = fovealMosaic.inputConeMosaic;

% Start from the native image. One argument gives a square crop only.
squareRGB = preprocessImageRGB(sourceImageRGB);
fullSidePixels = size(squareRGB, 2);

% Size the crop from the input cone mosaic and add 0.5° on each side.
% Include the full cone mosaic and a trial margin for optical blur.
marginDegs = 0.5;
halfCropFOVDegs = max(abs(fovealCones.coneRFpositionsDegs), [], 'all') + marginDegs;

% Convert the angular width to pixels and keep the crop exactly centered.
cropFactor = tand(halfCropFOVDegs) / tand(imageFOVinDegs / 2);
cropSidePixels = ceil(fullSidePixels * cropFactor);
cropSidePixels = cropSidePixels + mod(fullSidePixels - cropSidePixels, 2);

cropWindow = centerCropWindow2d([fullSidePixels, fullSidePixels], ...
    [cropSidePixels, cropSidePixels]);
fovealCropRGB = imcrop(squareRGB, cropWindow);

% Use the crop's actual width before upsampling to calculate its FOV.
cropFraction = size(fovealCropRGB, 2) / fullSidePixels;
fovealFOVDegs = 2 * atand(cropFraction * tand(imageFOVinDegs / 2));

% Upsample cropped image
fovealRGB = imresize(fovealCropRGB, 8, 'nearest');


fovealScene = sceneFromFile(fovealRGB, 'rgb', [], displayCalibration, oiGet(fovealOptics, 'wave'));
fovealScene = sceneSet(fovealScene, 'fov', fovealFOVDegs);
% fovealRetinalImage = oiComputeInWavelengthBlocks(fovealOptics, fovealScene, 4);
fovealRetinalImage = oiCompute(fovealOptics, fovealScene);

fovealPitchMicrons = 1e6 * oiGet(fovealRetinalImage, 'height spatial resolution');
coneMosaicResponses{1, 1} = fovealCones.compute(fovealRetinalImage, ...
    'opticalImagePositionDegs', [0 0]);

clear fovealScene fovealRetinalImage
toc
%%

% Timings normal (non-upsampled) image:
%   - Elapsed time is 449.310493 seconds.
%
% Timings 4x-upsampled image (with new oiCompute method to avoid 'out of
% memory' warnings):
%   - Out of memory error with every bandsPerCall number in: 
%       oiComputeInWavelengthBlocks(OIPatch, stimulusScenePatch, bandsPerCall)
sweepTimer = tic;

for rotationIdx = 1:numRotations
    fprintf("Running rotation %d... -> Image rotated for %.3f degrees\n", rotationIdx, rotationAnglesDeg(rotationIdx))

    % Rotate image based on precomputed wedge width
    rotatedImage = imrotate(imageRGB, rotationAnglesDeg(rotationIdx), 'nearest', 'crop');

    % The image changes at each angle, so the first patch needs a fresh scene.
    sceneWavelengthsNm = [];

    for patchIdx = 2:numPatches
        % Calculate response of full foveal patch from unrotated image once
        if patchIdx == 1 && rotationIdx > 1
            continue
        end
        fprintf("\tPatch %d...\n", patchIdx)

        [mRGCMosaicPatch, OIPatch] = mRGCMosaicsInWedge{patchIdx, :};   % Unpack patch mosaic and optics
        patchOpticsWavelengthsNm = oiGet(OIPatch, 'wave');              % Use wavelength samples of pre-loaded optics

        % Within this rotation, reuse the scene if its wavelength samples match.
        if ~isequal(patchOpticsWavelengthsNm, sceneWavelengthsNm)
            fprintf("\t\t(Re)computing stimulus scene for patch %d...\n", patchIdx)

            % Convert RGB image into an ISET scene, and apply FOV setting
            stimulusScenePatch = sceneFromFile(rotatedImage, 'rgb', [], displayCalibration, patchOpticsWavelengthsNm);
            stimulusScenePatch = sceneSet(stimulusScenePatch, 'fov', imageFOVinDegs);

            sceneWavelengthsNm = patchOpticsWavelengthsNm;
        end
        
        fprintf("\t\tComputing stimulus scene for patch %d...\n", patchIdx)

        % Apply patch's optics and compute mosaic responses
        retinalImage = oiComputeInWavelengthBlocks(OIPatch, stimulusScenePatch, 4);

        % retinalImage = oiCompute(OIPatch, stimulusScenePatch);
        coneMosaicResponse = mRGCMosaicPatch.inputConeMosaic.compute( ...
            retinalImage, ...
            'opticalImagePositionDegs', mRGCMosaicPatch.eccentricityDegs);

        coneMosaicResponses{patchIdx, rotationIdx} = coneMosaicResponse;
        
        clear retinalImage;
    end
end
toc(sweepTimer)

%%

% Approach 1
fprintf("Approach 1:\n-----------\n")

% Timings:
%   - Elapsed time is 214.424840 seconds.
%   - Elapsed time is 211.866197 seconds.
mRGCTimer = tic;
mRGCMosaicResponses = cell(numPatches, numRotations);

for rotationIdx = 1:numRotations
    fprintf("Rotation %d...\n", rotationIdx)
    for patchIdx = 1:numPatches
        % Calculate response of full foveal patch from unrotated image once
        if patchIdx == 1 && rotationIdx > 1
            continue
        end
        fprintf("\tPatch %d...\n", patchIdx)

        mRGCMosaicPatch = mRGCMosaicsInWedge{patchIdx, 1};   % Get patch mosaic

        coneMosaicResponse = coneMosaicResponses{patchIdx, rotationIdx};
        mRGCMosaicResponses{patchIdx, rotationIdx} = mRGCMosaicPatch.compute( ...
            coneMosaicResponse, defaultMosaicSettings.coneMosaicResponseTemporalSupportSeconds);
    end
end
toc(mRGCTimer)


% Approach 2
fprintf("Approach 2:\n-----------\n")

% Timings:
%   - Elapsed time is 16.475245 seconds.
%   - Elapsed time is 16.490339 seconds.
mRGCTimer2 = tic;
mRGCMosaicResponses2 = cell(numPatches, numRotations);

for patchIdx = 1:numPatches
    fprintf("\tPatch %d...\n", patchIdx)
    % The foveal row contains only the unrotated response.
    computedRotationIndices = find(~cellfun(@isempty, coneMosaicResponses(patchIdx, :)));
    if isempty(computedRotationIndices)
        continue
    end

    mRGCMosaicPatch = mRGCMosaicsInWedge{patchIdx, 1};

    % Stack the rotations as independent instances with one time point each.
    coneResponsesForPatch = cat(1, coneMosaicResponses{patchIdx, computedRotationIndices});
    mRGCResponsesForPatch = mRGCMosaicPatch.compute( ...
        coneResponsesForPatch, defaultMosaicSettings.coneMosaicResponseTemporalSupportSeconds);

    for instanceIdx = 1:numel(computedRotationIndices)
        rotationIdx = computedRotationIndices(instanceIdx);
        mRGCMosaicResponses2{patchIdx, rotationIdx} = ...
            mRGCResponsesForPatch(instanceIdx, :, :);
    end
end
toc(mRGCTimer2)

% Check if responses are the same
absTol = 1e-12;
sameResponse = cellfun(@(a, b) isequal(size(a), size(b)) && ...
    all(abs(a(:) - b(:)) <= absTol), ...
    mRGCMosaicResponses, mRGCMosaicResponses2);

allResponsesAgree = all(sameResponse(:));

%%
rfPositionsInOriginalImageDegs = mapRFPositionsToOriginalImage( ...
    mRGCMosaicsInWedge(:, 1), mRGCMosaicResponses, rotationAnglesDeg);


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
% theConeMosaicResponse, defaultMosaicSettings.coneMosaicResponseTemporalSupportSeconds);

%% Image rotation
% 1-2. DONE -> image rotation preserving original image dimensions. This
% ensures that dimensions and pixel locations should stay the same.

%% TODO - Response mapping to original pixel locations
% 3. Vice versa, we need to apply a counter rotation to the mosaic
% locations of the mRGC receptive field centers. By doing so, the mRGC
% receptive field center locations can be mapped back to the original image

%% 4. Visualizations
% First, it is determined whether the mRGC RF positions are in our defined
% wedge based on their polar coordinates.
% Then, the different cuts of the mRGC mosaics to visualize our wedge
close;

% TODO:
% 1. Do this for all mosaics
%       - Only need to check if eccentricityDegs <= maxEccentricity for
%       last patch, but can keep it to later create an always working
%       function.
% 2. Determine if need to apply to all variables in mRGCMosaic structs or
% that we just want to keep the positions and responses

if false

    saveFigures = true;
    
    % Temporal meridian is along the negative x-axis
    temporalMeridianInDeg = 180;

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
              (eccentricityDegs <= maxEccentricity);
    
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
              (eccentricityDegs <= maxEccentricity);
    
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
              (eccentricityDegs <= maxEccentricity);
    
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
              (eccentricityDegs <= maxEccentricity);
    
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
              (eccentricityDegs <= maxEccentricity);
    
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

end


%% FUNCTIONS

%% 
function imageRGB = preprocessImageRGB(imageRGB, upsampleScale)

arguments
    imageRGB
    upsampleScale (1,1) double {mustBeReal, mustBeFinite, mustBeGreaterThanOrEqual(upsampleScale, 1)} = 1
end

% Center-crop image to a square for rotation
%   - (Solves issue with image rotation)
[numRows, numCols, ~] = size(imageRGB);
side = min(numRows, numCols);
cropWindow = centerCropWindow2d([numRows, numCols], [side, side]);
imageRGB = imcrop(imageRGB, cropWindow);

% Upsample image
%   - method: 'nearest', 'bilinear', 'bicubic'
%       - 'nearest': "duplicates" pixels with exact same color
%       - 'bilinear': "duplicates" pixels with blended colors
if upsampleScale > 1
    imageRGB = imresize(imageRGB, upsampleScale, 'nearest');
end

end

%%
function mRGCMosaicsInWedge = loadPrebakedMosaicsAndOptics(rgcMosaicNames, defaultMosaicSettings)
mRGCMosaicsInWedge = cell(numel(rgcMosaicNames),2);

for i = 1:numel(rgcMosaicNames)
    % Load pre-baked mosaic
    [mRGCMosaicPatch, OIPatch] = mRGCMosaic.loadPrebakedMosaic(...
        defaultMosaicSettings.coneMosaicSpecies, ...
        defaultMosaicSettings.opticsSubjectName, ...
        rgcMosaicNames{i}, ...
        defaultMosaicSettings.targetVisualSTFdescriptor, ...
        'computeTheMosaicOptics', true, ...
        'wavefrontSpatialSamples', 301);

    % Noise-free responses
    mRGCMosaicPatch.inputConeMosaic.noiseFlag = 'none';
    mRGCMosaicPatch.noiseFlag = 'none';

    % Store patch mosaic and corresponding optics in wedge variable
    mRGCMosaicsInWedge(i, :) = {mRGCMosaicPatch, OIPatch};
end

end

%%
function numberOfWedges = computeNumberOfWedges(rgcMosaicNames, maxEccentricity, mosaicSettings)
% Comments assume the outer patch (mosaic) is the Temporal14Degs patch

% Get outer patch location and size
mRGCMosaicParams = RGCMosaicConstructor.helper.utils.initializeRGCMosaicGenerationParameters( ...
    mosaicSettings.coneMosaicSpecies, ...
    mosaicSettings.opticsSubjectName, ...
    rgcMosaicNames{end}, ...
    mosaicSettings.targetVisualSTFdescriptor);
eccentricityDegs = mRGCMosaicParams.rgcMosaicSurroundOptimization.mosaicEccDegs;  % [-14 0]
patchSizeDegs = mRGCMosaicParams.rgcMosaicSurroundOptimization.mosaicSizeDegs;    % [  5 5]

% Check if maxEccentricity falls within the outer patch
maxOuterPatchEccentricity = abs(eccentricityDegs(1)) + patchSizeDegs(1) / 2;
if ~(abs(maxEccentricity) < maxOuterPatchEccentricity)
    maxEccentricity = maxOuterPatchEccentricity;
end

% Ensure that outerPatchHalfHeightDeg is half the height of the mosaic
% height of the outermost patch.
outerPatchHalfHeightDeg = patchSizeDegs(2) / 2;  % = 2.5

% Calculate maximum number of whole wedges
maxWedgeWidthDeg = 2 * asind(outerPatchHalfHeightDeg / maxEccentricity);
unroundedWedgeCount = 360 / maxWedgeWidthDeg;   % About 18.7616 wedges before rounding up
numberOfWedges = ceil(unroundedWedgeCount);     % 19

end
%%
function rfPositionsInOriginalImageDegs = mapRFPositionsToOriginalImage( ...
    mosaicPatches, mRGCMosaicResponses, rotationAnglesDeg)

[numPatches, numRotations] = size(mRGCMosaicResponses);
rfPositionsInOriginalImageDegs = cell(numPatches, numRotations);

for rotationIdx = 1:numRotations
    % Use the angle passed to imrotate to get geometric transformation.
    imageRotation = rigidtform2d(rotationAnglesDeg(rotationIdx), [0 0]);

    for patchIdx = 1:numPatches
        % Map only patch-angle pairs with computed responses.
        if isempty(mRGCMosaicResponses{patchIdx, rotationIdx})
            continue
        end

        % Apply inverse geometric transformation to compute coordinates
        % of RGCs respective to original image.
        rfPositionsDegs = mosaicPatches{patchIdx}.rgcRFpositionsDegs;
        rfPositionsInOriginalImageDegs{patchIdx, rotationIdx} = ...
            transformPointsInverse(imageRotation, rfPositionsDegs);
    end
end

end

%%
function retinalImage = oiComputeInWavelengthBlocks(patchOptics, scene, bandsPerCall)
fullSpectrum = sceneGet(scene, 'spectrum');
wavelengthsNm = fullSpectrum.wave(:);
numBands = numel(wavelengthsNm);
blockSpectrum = fullSpectrum;

for firstBand = 1:bandsPerCall:numBands
    bandIndices = firstBand:min(firstBand + bandsPerCall - 1, numBands);
    blockSpectrum.wave = wavelengthsNm(bandIndices);

    % Take the already-calibrated photons for these wavelengths.
    blockScene = sceneSet(scene, 'spectrum', blockSpectrum);
    blockScene = sceneSet(blockScene, 'photons', ...
        sceneGet(scene, 'photons', blockSpectrum.wave));

    blockOI = oiCompute(patchOptics, blockScene);
    blockPhotons = blockOI.data.photons;

    if firstBand == 1
        retinalImage = blockOI;
        allPhotons = zeros(size(blockPhotons, 1), size(blockPhotons, 2), ...
            numBands, 'like', blockPhotons);
    end

    allPhotons(:, :, bandIndices) = blockPhotons;
    clear blockOI blockPhotons blockScene
end

% Restore the complete spectrum before the cone computation.
retinalImage = oiSet(retinalImage, 'spectrum', fullSpectrum);
retinalImage = oiSet(retinalImage, 'photons', allPhotons);
end

%%
% numPatches = size(mRGCMosaicsInWedge, 1);
% rotationAnglesDeg = (0:(numberOfWedges - 1)) * wedgeWidthDeg;
% numRotations = numel(rotationAnglesDeg);
% 
% coneMosaicResponses = cell(numPatches, numRotations);
% mRGCMosaicResponses = cell(numPatches, numRotations);
% 
% sweepTimer = tic;
% for rotationIdx = 1:numRotations
%     fprintf("Running rotation %d... -> Image rotated for %.3f degrees\n", rotationIdx, rotationAnglesDeg(rotationIdx))
%     % Rotate image based on precomputed wedge width
%     rotatedImage = imrotate(imageRGB, rotationAnglesDeg(rotationIdx), 'bilinear', 'crop');
% 
%     % The image changes at each angle, so the first patch needs a fresh scene.
%     sceneWavelengthsNm = [];
% 
%     for patchIdx = 1:numPatches
%         % Calculate response of full foveal patch from unrotated image once
%         if patchIdx == 1 && rotationIdx > 1
%             continue
%         end
%         fprintf("\tPatch %d...\n", patchIdx)
% 
%         [mRGCMosaicPatch, OIPatch] = mRGCMosaicsInWedge{patchIdx, :};   % Unpack patch mosaic and optics
%         patchOpticsWavelengthsNm = oiGet(OIPatch, 'wave');              % Use wavelength samples of pre-loaded optics
% 
%         % Within this rotation, reuse the scene if its wavelength samples match.
%         if ~isequal(patchOpticsWavelengthsNm, sceneWavelengthsNm)
%             fprintf("\t\t(Re)computing stimulus scene for patch %d...\n", patchIdx)
% 
%             % Convert RGB image into an ISET scene, and apply FOV setting
%             stimulusScenePatch = sceneFromFile(rotatedImage, 'rgb', [], displayCalibration, patchOpticsWavelengthsNm);
%             stimulusScenePatch = sceneSet(stimulusScenePatch, 'fov', imageFOVinDegs);
% 
%             sceneWavelengthsNm = patchOpticsWavelengthsNm;
%         end
% 
%         % Apply patch's optics and compute mosaic responses
%         retinalImage = oiCompute(OIPatch, stimulusScenePatch);
%         coneMosaicResponse = mRGCMosaicPatch.inputConeMosaic.compute( ...
%             retinalImage, ...
%             'opticalImagePositionDegs', mRGCMosaicPatch.eccentricityDegs);
% 
%         coneMosaicResponses{patchIdx, rotationIdx} = coneMosaicResponse;
%         mRGCMosaicResponses{patchIdx, rotationIdx} = mRGCMosaicPatch.compute( ...
%             coneMosaicResponse, defaultMosaicSettings.coneMosaicResponseTemporalSupportSeconds);
%     end
%     toc(sweepTimer)
%     fprintf("\n")
% end
