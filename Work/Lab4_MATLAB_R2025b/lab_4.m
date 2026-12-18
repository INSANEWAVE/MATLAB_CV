function results = lab_4()
% LAB_4  Лабораторная работа №4 для MATLAB R2025b.
% Исследование корреляционных алгоритмов измерения координат объекта.
%
% Запуск: откройте эту папку в MATLAB и выполните команду lab_4.
% Старое приложение GUIDE (f8.fig/f8.m) для выполнения работы не требуется.
%
% Автоматически выполняются:
%   1) Сравнение четырёх критериев для светлого, серого и тёмного объектов.
%   2) Подбор минимальной зоны поиска относительно контрольной траектории.
%   3) Сравнение постоянного, сменяемого и фильтруемого эталона.
%   4) Испытание гауссовского шума нескольких дисперсий.
%   5) Исследование метода последовательных испытаний (2/3 ступени, разные k).
%
% Требуется Image Processing Toolbox. Единственное обязательное действие
% пользователя — выделить эталонные прямоугольники в первых кадрах.

clc;
fprintf('\n============================================================\n');
fprintf(' Лабораторная работа №4 — MATLAB R2025b\n');
fprintf('============================================================\n\n');

projectDir = fileparts(mfilename('fullpath'));
if isempty(projectDir)
    projectDir = pwd;
end

checkRequiredFunctions();

seq1Dir = fullfile(projectDir, 'Seq1');
seq2Dir = fullfile(projectDir, 'Sec2');
if ~isfolder(seq1Dir)
    seq1Dir = chooseSequenceFolder(projectDir, 'Выберите первую последовательность (Seq1)');
end
if ~isfolder(seq2Dir)
    seq2Dir = chooseSequenceFolder(projectDir, 'Выберите вторую последовательность (Sec2)');
end

seq1Files = listFrames(seq1Dir);
seq2Files = listFrames(seq2Dir);
validateSequenceDimensions(seq1Files, 'Seq1');
validateSequenceDimensions(seq2Files, 'Sec2');
first1 = readGrayFrame(seq1Files{1});
first2 = readGrayFrame(seq2Files{1});

stamp = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
resultsRoot = fullfile(projectDir, 'Lab4_results');
if ~isfolder(resultsRoot)
    mkdir(resultsRoot);
end
outDir = fullfile(resultsRoot, ['Run_' stamp]);
runSuffix = 1;
while isfolder(outDir)
    outDir = fullfile(resultsRoot, sprintf('Run_%s_%02d', stamp, runSuffix));
    runSuffix = runSuffix + 1;
end
mkdir(outDir);

cfg.referenceTolerancePx = 2.0;
cfg.randomSeed = 20261218;
cfg.noiseType = 'gaussian';
cfg.noiseVariances = [0.001 0.005 0.01 0.02 0.05 0.10 0.15 0.20];
cfg.filterCoefficients = [1 0 0.5 0.7 0.9 0.95];
cfg.sequentialStages = [2 3];
cfg.sequentialK = [1 1.5 2 2.5 3 4];
cfg.saveEditableFigures = true;

fprintf('Первая последовательность: %s (%d кадров)\n', seq1Dir, numel(seq1Files));
fprintf('Вторая последовательность: %s (%d кадров)\n', seq2Dir, numel(seq2Files));
fprintf('Каталог результатов: %s\n\n', outDir);

% В первой последовательности методичка требует светлый, серый и тёмный объекты.
labels1 = {'Светлый объект', 'Серый объект', 'Тёмный объект'};
short1 = {'light', 'gray', 'dark'};
roiSeq1 = selectROIs(first1, labels1, short1, ...
    fullfile(outDir, '00_ROI_Seq1.png'), 'Последовательность Seq1');

% Во второй последовательности выбираем несколько автомобилей.
answer = inputdlg({'Сколько разных автомобилей использовать как эталоны? (рекомендуется 2)'}, ...
    'Эталоны для Sec2', 1, {'2'});
numberOfCars = 2;
if ~isempty(answer)
    candidateCount = str2double(answer{1});
    if ~isnan(candidateCount) && ~isinf(candidateCount)
        numberOfCars = max(2, min(4, round(candidateCount)));
    end
end
labels2 = cell(1, numberOfCars);
short2 = cell(1, numberOfCars);
for q = 1:numberOfCars
    labels2{q} = sprintf('Автомобиль %d', q);
    short2{q} = sprintf('car%d', q);
end
roiSeq2 = selectROIs(first2, labels2, short2, ...
    fullfile(outDir, '00_ROI_Sec2.png'), 'Последовательность Sec2');

save(fullfile(outDir, 'selected_templates.mat'), 'roiSeq1', 'roiSeq2', 'cfg');
writeDatasetInfo(outDir, seq1Dir, seq1Files, first1, seq2Dir, seq2Files, first2);

% Единая таблица всех измерений. Все графики и CSV создаются автоматически.
rows = cell(0, 22);

%% 1. Корреляционные критерии и минимальная зона поиска
fprintf('\n[1/3] Исследование корреляционных критериев...\n');
section1Dir = fullfile(outDir, '01_Correlation_methods');
mkdir(section1Dir);
criteria = {'classic', 'normalized', 'absdiff', 'sqdiff'};
criterionFolders = {'classic', 'normalized', 'absdiff', 'sqdiff'};

for q = 1:numel(roiSeq1)
    roi = roiSeq1(q);
    objectDir = fullfile(section1Dir, roi.shortName);
    mkdir(objectDir);

    baseRadius = max(1, round(max(roi.rect(3:4)) / 3));
    opts = defaultTrackOptions();
    opts.saveEditableFigures = cfg.saveEditableFigures;
    opts.criterion = 'absdiff';
    opts.searchRadius = baseRadius;
    opts.blend = 1.0;
    opts.noiseType = 'none';
    opts.noiseVariance = 0;
    opts.seqStages = 1;
    opts.seqK = 2;
    opts.seed = cfg.randomSeed;

    % Контрольная траектория: разностный критерий, зона = 1/3 размера эталона.
    reference = runTracking(seq1Files, roi, opts);
    referenceDir = makeRunDirectory(objectDir, 'reference_absdiff');
    saveRunArtifacts(reference, seq1Files, roi, opts, referenceDir);
    rows = addResultRow(rows, '1.1_reference', 'Seq1', roi, opts, reference, ...
        0, reference.suspectedLossFrame == 0, referenceDir);

    % Уменьшаем радиус поиска ступенчато. Стабильность оцениваем относительно
    % контрольного запуска; допустимое максимальное расхождение задаётся в cfg.
    stepRadius = max(1, ceil(baseRadius / 5));
    radiusGrid = unique([baseRadius:-stepRadius:1, 1], 'stable');
    minimumRadius = baseRadius;
    minimumRadiusResult = reference;
    firstFailedRadius = NaN;

    % Сначала грубый проход, затем уточнение границы с точностью 1 пиксель.
    for rIndex = 2:numel(radiusGrid)
        testRadius = radiusGrid(rIndex);
        [testResult, deviation, stable] = runRadiusTrial( ...
            seq1Files, roi, opts, testRadius, reference, cfg.referenceTolerancePx);
        testOpts = opts;
        testOpts.searchRadius = testRadius;
        runDir = makeRunDirectory(objectDir, sprintf('search_radius_%02d', testRadius));
        saveRunArtifacts(testResult, seq1Files, roi, testOpts, runDir);
        rows = addResultRow(rows, '1.2_search_zone', 'Seq1', roi, testOpts, ...
            testResult, deviation, stable, runDir);
        if stable
            minimumRadius = testRadius;
            minimumRadiusResult = testResult;
        else
            firstFailedRadius = testRadius;
            break;
        end
    end

    if ~isnan(firstFailedRadius) && minimumRadius - firstFailedRadius > 1
        for testRadius = (minimumRadius - 1):-1:(firstFailedRadius + 1)
            [testResult, deviation, stable] = runRadiusTrial( ...
                seq1Files, roi, opts, testRadius, reference, cfg.referenceTolerancePx);
            testOpts = opts;
            testOpts.searchRadius = testRadius;
            runDir = makeRunDirectory(objectDir, sprintf('search_radius_%02d', testRadius));
            saveRunArtifacts(testResult, seq1Files, roi, testOpts, runDir);
            rows = addResultRow(rows, '1.2_search_zone_refinement', 'Seq1', roi, ...
                testOpts, testResult, deviation, stable, runDir);
            if stable
                minimumRadius = testRadius;
                minimumRadiusResult = testResult;
            else
                break;
            end
        end
    end

    fprintf('  %s: базовый радиус %d px, минимальный испытанный устойчивый радиус %d px\n', ...
        roi.label, baseRadius, minimumRadius);

    % Сравнение всех четырёх критериев при найденной минимальной зоне.
    for c = 1:numel(criteria)
        testOpts = opts;
        testOpts.criterion = criteria{c};
        testOpts.searchRadius = minimumRadius;
        if strcmp(criteria{c}, 'absdiff')
            testResult = minimumRadiusResult;
        else
            testResult = runTracking(seq1Files, roi, testOpts);
        end
        deviation = trajectoryDeviation(testResult, reference);
        stable = deviation <= cfg.referenceTolerancePx && testResult.suspectedLossFrame == 0;
        runDir = makeRunDirectory(objectDir, ['criterion_' criterionFolders{c}]);
        saveRunArtifacts(testResult, seq1Files, roi, testOpts, runDir);
        rows = addResultRow(rows, '1.3_criteria_at_min_zone', 'Seq1', roi, ...
            testOpts, testResult, deviation, stable, runDir);
    end
end

%% 2. Межкадровая фильтрация эталона и шумоустойчивость
fprintf('\n[2/3] Исследование межкадровой фильтрации и шума...\n');
section2Dir = fullfile(outDir, '02_Template_filtering_and_noise');
mkdir(section2Dir);
filterResults = cell(numel(roiSeq2), numel(cfg.filterCoefficients));

for q = 1:numel(roiSeq2)
    roi = roiSeq2(q);
    objectDir = fullfile(section2Dir, roi.shortName);
    mkdir(objectDir);
    searchRadius = max(1, round(max(roi.rect(3:4)) / 2));
    fixedReference = [];

    for a = 1:numel(cfg.filterCoefficients)
        alpha = cfg.filterCoefficients(a);
        opts = defaultTrackOptions();
        opts.saveEditableFigures = cfg.saveEditableFigures;
        opts.criterion = 'absdiff';
        opts.searchRadius = searchRadius;
        opts.blend = alpha;
        opts.noiseType = 'none';
        opts.noiseVariance = 0;
        opts.seqStages = 1;
        opts.seqK = 2;
        opts.seed = cfg.randomSeed;
        testResult = runTracking(seq2Files, roi, opts);
        filterResults{q, a} = testResult;

        if a == 1
            fixedReference = testResult;
        end
        deviation = trajectoryDeviation(testResult, fixedReference);
        stable = deviation <= cfg.referenceTolerancePx && testResult.suspectedLossFrame == 0;
        runDir = makeRunDirectory(objectDir, sprintf('filter_alpha_%s', numberTag(alpha)));
        saveRunArtifacts(testResult, seq2Files, roi, opts, runDir);
        rows = addResultRow(rows, '2.1_filter_modes', 'Sec2', roi, opts, ...
            testResult, deviation, stable, runDir);
    end
end

% Испытание гауссовского шума выполняется для первого эталона Sec2 при alpha=0.9.
noiseRoi = roiSeq2(1);
noiseReferenceIndex = find(abs(cfg.filterCoefficients - 0.9) < 1e-9, 1);
noiseReference = filterResults{1, noiseReferenceIndex};
noiseDir = fullfile(section2Dir, 'noise_sweep');
mkdir(noiseDir);
for v = 1:numel(cfg.noiseVariances)
    variance = cfg.noiseVariances(v);
    opts = defaultTrackOptions();
    opts.saveEditableFigures = cfg.saveEditableFigures;
    opts.criterion = 'absdiff';
    opts.searchRadius = max(1, round(max(noiseRoi.rect(3:4)) / 2));
    opts.blend = 0.9;
    opts.noiseType = cfg.noiseType;
    opts.noiseVariance = variance;
    opts.seqStages = 1;
    opts.seqK = 2;
    opts.seed = cfg.randomSeed;
    testResult = runTracking(seq2Files, noiseRoi, opts);
    deviation = trajectoryDeviation(testResult, noiseReference);
    stable = deviation <= cfg.referenceTolerancePx && testResult.suspectedLossFrame == 0;
    runDir = makeRunDirectory(noiseDir, ['gaussian_var_' numberTag(variance)]);
    saveRunArtifacts(testResult, seq2Files, noiseRoi, opts, runDir);
    rows = addResultRow(rows, '2.2_gaussian_noise', 'Sec2', noiseRoi, ...
        opts, testResult, deviation, stable, runDir);
end

%% 3. Метод последовательных испытаний
fprintf('\n[3/3] Исследование метода последовательных испытаний...\n');
section3Dir = fullfile(outDir, '03_Sequential_tests');
mkdir(section3Dir);
seqRoi = roiSeq2(1);
seqReference = filterResults{1, noiseReferenceIndex}; % alpha=0.9, без шума, без отсева.

for stages = cfg.sequentialStages
    for kValue = cfg.sequentialK
        opts = defaultTrackOptions();
        opts.saveEditableFigures = cfg.saveEditableFigures;
        opts.criterion = 'absdiff';
        opts.searchRadius = max(1, round(max(seqRoi.rect(3:4)) / 2));
        opts.blend = 0.9;
        opts.noiseType = 'none';
        opts.noiseVariance = 0;
        opts.seqStages = stages;
        opts.seqK = kValue;
        opts.seed = cfg.randomSeed;
        testResult = runTracking(seq2Files, seqRoi, opts);
        deviation = trajectoryDeviation(testResult, seqReference);
        stable = deviation <= cfg.referenceTolerancePx && testResult.suspectedLossFrame == 0;
        runDir = makeRunDirectory(section3Dir, ...
            sprintf('stages_%d_k_%s', stages, numberTag(kValue)));
        saveRunArtifacts(testResult, seq2Files, seqRoi, opts, runDir);
        rows = addResultRow(rows, '3.1_sequential_tests', 'Sec2', seqRoi, ...
            opts, testResult, deviation, stable, runDir);
    end
end

%% Сохранение общей сводки и всех численных результатов
variableNames = {'Section','Sequence','Object','Criterion','SearchRadius_px', ...
    'TemplateCoefficient','NoiseType','NoiseVariance','Stages','SequentialK', ...
    'MeanFrameTime_s','MaxAbsDx_px','MaxAbsDy_px','MaxStep_px','MeanStep_px', ...
    'MeanRejected_pct','FallbackCount','BoundaryHits','SuspectedLossFrame', ...
    'MaxDeviationFromReference_px','StableVsReference','OutputFolder'};
resultsTable = cell2table(rows, 'VariableNames', variableNames);
writetable(resultsTable, fullfile(outDir, 'results_summary.csv'));
save(fullfile(outDir, 'results_all.mat'), 'resultsTable', 'roiSeq1', 'roiSeq2', 'cfg', '-v7.3');
writeRunSummary(outDir, resultsTable, cfg, seq1Dir, seq2Dir, numel(seq1Files), numel(seq2Files));
saveOverviewFigure(outDir, resultsTable);

results = struct();
results.outputDirectory = outDir;
results.summaryTable = resultsTable;
results.roiSeq1 = roiSeq1;
results.roiSeq2 = roiSeq2;
results.configuration = cfg;

fprintf('\n============================================================\n');
fprintf(' ГОТОВО. Результаты сохранены в:\n%s\n', outDir);
fprintf(' Главная таблица: results_summary.csv\n');
fprintf(' Подробная сводка: run_summary.txt\n');
fprintf(' Графики и снимки окон: подпапки 01, 02 и 03\n');
fprintf('============================================================\n\n');
end

%% ------------------------------------------------------------------------
function checkRequiredFunctions()
required = {'imread','imnoise','im2col','im2double','im2gray','exportgraphics','drawrectangle','tiledlayout'};
missing = {};
for i = 1:numel(required)
    if exist(required{i}, 'file') == 0 && exist(required{i}, 'builtin') == 0
        missing{end + 1} = required{i}; %#ok<AGROW>
    end
end
if ~isempty(missing)
    error('Lab4:MissingToolboxFunctions', ...
        'Не найдены функции: %s. Установите/активируйте Image Processing Toolbox.', ...
        strjoin(missing, ', '));
end
end



function validateSequenceDimensions(frameFiles, sequenceLabel)
referenceInfo = imfinfo(frameFiles{1});
referenceWidth = referenceInfo.Width;
referenceHeight = referenceInfo.Height;
for i = 2:numel(frameFiles)
    frameInfo = imfinfo(frameFiles{i});
    if frameInfo.Width ~= referenceWidth || frameInfo.Height ~= referenceHeight
        error('Lab4:FrameSizeMismatch', ...
            '%s: кадр %d имеет размер %dx%d, ожидался %dx%d. Файл: %s', ...
            sequenceLabel, i, frameInfo.Width, frameInfo.Height, ...
            referenceWidth, referenceHeight, frameFiles{i});
    end
end
fprintf('%s: проверены %d кадров, размер %d x %d пикселей.\n', ...
    sequenceLabel, numel(frameFiles), referenceWidth, referenceHeight);
end

function [result, deviation, stable] = runRadiusTrial(frameFiles, roi, baseOpts, radius, reference, tolerancePx)
opts = baseOpts;
opts.searchRadius = radius;
result = runTracking(frameFiles, roi, opts);
deviation = trajectoryDeviation(result, reference);
stable = deviation <= tolerancePx && result.suspectedLossFrame == 0;
end

function folder = chooseSequenceFolder(startFolder, dialogTitle)
folder = uigetdir(startFolder, dialogTitle);
if isequal(folder, 0)
    error('Lab4:FolderSelectionCancelled', 'Выбор папки последовательности отменён.');
end
end

function files = listFrames(folder)
if ~isfolder(folder)
    error('Lab4:FolderNotFound', 'Не найдена папка последовательности: %s', folder);
end
entries = dir(folder);
entries = entries(~[entries.isdir]);
keep = false(size(entries));
for i = 1:numel(entries)
    [~, ~, extension] = fileparts(entries(i).name);
    keep(i) = strcmpi(extension, '.bmp');
end
entries = entries(keep);
if isempty(entries)
    error('Lab4:NoFrames', 'В папке нет BMP-кадров: %s', folder);
end
names = {entries.name};
numericKeys = nan(numel(names), 1);
for i = 1:numel(names)
    token = regexp(names{i}, '\d+', 'match', 'once');
    if ~isempty(token)
        numericKeys(i) = str2double(token);
    else
        numericKeys(i) = i;
    end
end
[~, order] = sortrows([numericKeys (1:numel(names))']);
files = cell(numel(order), 1);
for i = 1:numel(order)
    files{i} = fullfile(folder, entries(order(i)).name);
end
end

function image = readGrayFrame(fileName)
[A, map] = imread(fileName);
if ~isempty(map)
    A = ind2rgb(A, map);
end
if ndims(A) == 3
    A = im2gray(A);
end
if isinteger(A) || islogical(A)
    image = im2double(A);
else
    image = double(A);
    if ~isempty(image) && max(image(:)) > 1
        image = image / 255;
    end
end
image = min(max(image, 0), 1);
end

function rois = selectROIs(firstFrame, labels, shortNames, outputFile, sequenceTitle)
fig = figure('Name', ['Выбор эталонов: ' sequenceTitle], ...
    'NumberTitle', 'off', 'Color', 'w', 'Position', [80 80 1100 760]);
ax = axes('Parent', fig);
imshow(firstFrame, 'Parent', ax);
hold(ax, 'on');
rois = repmat(struct('label', '', 'shortName', '', 'rect', [], 'template', []), numel(labels), 1);
colors = [1 1 0; 0 1 1; 1 0.5 0; 1 0 1];
H = size(firstFrame, 1);
W = size(firstFrame, 2);

for i = 1:numel(labels)
    title(ax, sprintf('%s — выделите область: %s (%d/%d)', ...
        sequenceTitle, labels{i}, i, numel(labels)), 'Interpreter', 'none');
    drawnow;
    if exist('drawrectangle', 'file') == 2
        roiHandle = drawrectangle(ax, 'Color', colors(mod(i - 1, size(colors, 1)) + 1, :));
        wait(roiHandle);
        if ~isgraphics(fig) || ~isvalid(roiHandle)
            error('Lab4:ROIWindowClosed', 'Окно выбора эталонов было закрыто или выделение отменено.');
        end
        position = roiHandle.Position;
    else
        roiHandle = imrect(ax);
        wait(roiHandle);
        if ~isgraphics(fig) || ~isgraphics(roiHandle)
            error('Lab4:ROIWindowClosed', 'Окно выбора эталонов было закрыто или выделение отменено.');
        end
        position = getPosition(roiHandle);
    end
    x1 = max(1, floor(position(1)));
    y1 = max(1, floor(position(2)));
    x2 = min(W, ceil(position(1) + position(3)));
    y2 = min(H, ceil(position(2) + position(4)));
    if (x2 - x1 + 1) < 3 || (y2 - y1 + 1) < 3
        error('Lab4:ROITooSmall', 'Эталон %s слишком мал. Выделите область минимум 3x3 пикселя.', labels{i});
    end
    rect = [x1 y1 (x2 - x1 + 1) (y2 - y1 + 1)];
    rois(i).label = labels{i};
    rois(i).shortName = shortNames{i};
    rois(i).rect = rect;
    rois(i).template = firstFrame(y1:y2, x1:x2);
    try
        delete(roiHandle);
    catch
    end
    rectangle(ax, 'Position', rect, 'EdgeColor', colors(mod(i - 1, size(colors, 1)) + 1, :), ...
        'LineWidth', 2);
    text(ax, x1, max(1, y1 - 5), labels{i}, 'Color', 'y', ...
        'FontWeight', 'bold', 'BackgroundColor', 'k', 'Interpreter', 'none');
    drawnow;
end

title(ax, [sequenceTitle ' — выбранные эталоны'], 'Interpreter', 'none');
exportgraphics(fig, outputFile, 'Resolution', 200);
close(fig);
end

function writeDatasetInfo(outDir, seq1Dir, seq1Files, first1, seq2Dir, seq2Files, first2)
fileName = fullfile(outDir, 'dataset_info.txt');
fid = fopen(fileName, 'w', 'n', 'UTF-8');
if fid < 0
    warning('Lab4:CannotWriteDatasetInfo', 'Не удалось создать %s', fileName);
    return;
end
fprintf(fid, 'Лабораторная работа №4 — сведения об исходных данных\n\n');
fprintf(fid, 'Seq1: %s\n', seq1Dir);
fprintf(fid, 'Число кадров: %d\n', numel(seq1Files));
fprintf(fid, 'Размер кадра: %d x %d пикселей\n\n', size(first1, 2), size(first1, 1));
fprintf(fid, 'Sec2: %s\n', seq2Dir);
fprintf(fid, 'Число кадров: %d\n', numel(seq2Files));
fprintf(fid, 'Размер кадра: %d x %d пикселей\n', size(first2, 2), size(first2, 1));
fclose(fid);
end

function opts = defaultTrackOptions()
opts.criterion = 'absdiff';
opts.searchRadius = 10;
opts.blend = 1.0;
opts.noiseType = 'none';
opts.noiseVariance = 0;
opts.seqStages = 1;
opts.seqK = 2;
opts.seed = 20261218;
opts.saveEditableFigures = true;
end

function result = runTracking(frameFiles, roi, opts)
numberOfFrames = numel(frameFiles);
if numberOfFrames < 2
    error('Lab4:TooFewFrames', 'Для слежения требуется не менее двух кадров.');
end

firstFrame = readGrayFrame(frameFiles{1});
height = size(roi.template, 1);
width = size(roi.template, 2);
initialX = roi.rect(1);
initialY = roi.rect(2);

if initialX + width - 1 > size(firstFrame, 2) || initialY + height - 1 > size(firstFrame, 1)
    error('Lab4:InvalidTemplate', 'Эталон выходит за границы первого кадра.');
end

rng(opts.seed, 'twister');
template = double(roi.template);
locations = zeros(numberOfFrames, 2);
locations(1, :) = [initialX initialY];
scores = nan(numberOfFrames, 1);
deltaX = zeros(numberOfFrames, 1);
deltaY = zeros(numberOfFrames, 1);
frameTimes = zeros(numberOfFrames, 1);
rejectedPct = zeros(numberOfFrames, 1);
boundaryHit = false(numberOfFrames, 1);
fallbackUsed = false(numberOfFrames, 1);
lastScoreMap = [];
lastBestRC = [NaN NaN];
lastSearchOrigin = [NaN NaN];
previousScore = NaN;
previousXY = [initialX initialY];
consecutiveBoundaryHits = 0;
suspectedLossFrame = 0;

fprintf('      %s | R=%d | alpha=%.2f | stages=%d | k=%.2f', ...
    criterionLabel(opts.criterion), opts.searchRadius, opts.blend, opts.seqStages, opts.seqK);
for frameIndex = 2:numberOfFrames
    if mod(frameIndex - 1, 30) == 0
        fprintf('  %d/%d', frameIndex, numberOfFrames);
    end
    timer = tic;
    currentFrame = readGrayFrame(frameFiles{frameIndex});
    if size(currentFrame, 1) ~= size(firstFrame, 1) || size(currentFrame, 2) ~= size(firstFrame, 2)
        error('Lab4:FrameSizeMismatch', 'Размер кадра %d отличается от первого: %s', ...
            frameIndex, frameFiles{frameIndex});
    end
    if opts.noiseVariance > 0
        currentFrame = addConfiguredNoise(currentFrame, opts.noiseType, opts.noiseVariance);
    end

    [newXY, bestScore, info] = findBestPosition(currentFrame, template, previousXY, ...
        opts.searchRadius, opts.criterion, opts.seqStages, opts.seqK, previousScore);
    frameTimes(frameIndex) = toc(timer);

    locations(frameIndex, :) = newXY;
    scores(frameIndex) = bestScore;
    deltaX(frameIndex) = newXY(1) - previousXY(1);
    deltaY(frameIndex) = newXY(2) - previousXY(2);
    rejectedPct(frameIndex) = info.rejectedPct;
    boundaryHit(frameIndex) = info.boundaryHit;
    fallbackUsed(frameIndex) = info.fallbackUsed;
    lastScoreMap = info.scoreMap;
    lastBestRC = info.bestRC;
    lastSearchOrigin = info.searchOrigin;

    if info.boundaryHit
        consecutiveBoundaryHits = consecutiveBoundaryHits + 1;
    else
        consecutiveBoundaryHits = 0;
    end
    if consecutiveBoundaryHits >= 2 && suspectedLossFrame == 0
        suspectedLossFrame = frameIndex - 1;
    end

    x = round(newXY(1));
    y = round(newXY(2));
    if opts.blend < 1
        currentPatch = currentFrame(y:y + height - 1, x:x + width - 1);
        template = opts.blend * template + (1 - opts.blend) * currentPatch;
    end
    previousXY = newXY;
    previousScore = bestScore;
end
fprintf('  готово\n');

steps = hypot(deltaX(2:end), deltaY(2:end));
result = struct();
result.locations = locations;
result.scores = scores;
result.deltaX = deltaX;
result.deltaY = deltaY;
result.frameTimes = frameTimes;
result.rejectedPct = rejectedPct;
result.boundaryHit = boundaryHit;
result.fallbackUsed = fallbackUsed;
result.scoreMapLast = lastScoreMap;
result.bestRCLast = lastBestRC;
result.searchOriginLast = lastSearchOrigin;
result.initialRect = roi.rect;
result.finalTemplate = template;
result.suspectedLossFrame = suspectedLossFrame;
result.boundaryHits = sum(boundaryHit);
result.fallbackCount = sum(fallbackUsed);
result.meanFrameTime = mean(frameTimes(2:end));
result.maxAbsDx = max(abs(deltaX(2:end)));
result.maxAbsDy = max(abs(deltaY(2:end)));
result.maxStep = max(steps);
result.meanStep = mean(steps);
result.meanRejectedPct = mean(rejectedPct(2:end));
result.totalRejectedPct = mean(rejectedPct(2:end));
end

function noisy = addConfiguredNoise(image, noiseType, variance)
switch lower(noiseType)
    case 'gaussian'
        noisy = imnoise(image, 'gaussian', 0, variance);
    case {'salt & pepper', 'salt-and-pepper'}
        noisy = imnoise(image, 'salt & pepper', variance);
    case 'speckle'
        noisy = imnoise(image, 'speckle', variance);
    otherwise
        noisy = image;
end
end

function [bestXY, bestScore, info] = findBestPosition(image, template, previousXY, ...
    searchRadius, criterion, numberOfStages, sequentialK, previousScore)
imageHeight = size(image, 1);
imageWidth = size(image, 2);
templateHeight = size(template, 1);
templateWidth = size(template, 2);

xMin = max(1, round(previousXY(1)) - searchRadius);
yMin = max(1, round(previousXY(2)) - searchRadius);
xMax = min(imageWidth - templateWidth + 1, round(previousXY(1)) + searchRadius);
yMax = min(imageHeight - templateHeight + 1, round(previousXY(2)) + searchRadius);
if xMin > xMax
    xMin = min(max(1, round(previousXY(1))), imageWidth - templateWidth + 1);
    xMax = xMin;
end
if yMin > yMax
    yMin = min(max(1, round(previousXY(2))), imageHeight - templateHeight + 1);
    yMax = yMin;
end

numberOfRows = yMax - yMin + 1;
numberOfColumns = xMax - xMin + 1;
searchRegion = image(yMin:yMax + templateHeight - 1, xMin:xMax + templateWidth - 1);
numberOfCandidates = numberOfRows * numberOfColumns;
aliveGrid = true(numberOfRows, numberOfColumns);
rejectedCount = 0;
fallback = false;
lastPartialScoresGrid = [];
lastAliveGrid = aliveGrid;
scoreMap = inf(numberOfRows, numberOfColumns);

% Ограничиваем объём временной матрицы im2col примерно 2 млн элементов.
% Это предотвращает резкий рост потребления памяти на больших эталонах.
patchArea = templateHeight * templateWidth;
batchRows = max(1, min(numberOfRows, ...
    floor(2e6 / max(1, patchArea * numberOfColumns))));

% Метод последовательных испытаний применяется только к модулю разности.
% Полный критерий будет вычислен только для кандидатов, прошедших частичные тесты.
useSequential = numberOfStages > 1 && strcmp(criterion, 'absdiff') && ...
    ~isnan(previousScore) && ~isinf(previousScore);
if useSequential
    for stage = 1:(numberOfStages - 1)
        areaFractionTarget = 1 / (2 ^ (numberOfStages - stage));
        partialHeight = max(1, min(templateHeight, ceil(sqrt(areaFractionTarget) * templateHeight)));
        partialWidth = max(1, min(templateWidth, ceil(sqrt(areaFractionTarget) * templateWidth)));
        offsetY = floor((templateHeight - partialHeight) / 2);
        offsetX = floor((templateWidth - partialWidth) / 2);
        partialTemplate = template(offsetY + (1:partialHeight), offsetX + (1:partialWidth));
        partialAreaFraction = (partialHeight * partialWidth) / patchArea;
        threshold = previousScore * sequentialK * partialAreaFraction;
        lastPartialScoresGrid = zeros(numberOfRows, numberOfColumns);

        for rowStart = 1:batchRows:numberOfRows
            rowEnd = min(numberOfRows, rowStart + batchRows - 1);
            rowsInBatch = rowEnd - rowStart + 1;
            partialRegion = searchRegion(offsetY + (rowStart:(rowEnd + partialHeight - 1)), ...
                offsetX + (1:(numberOfColumns + partialWidth - 1)));
            partialPatches = im2col(partialRegion, [partialHeight partialWidth], 'sliding');
            partialScores = sum(abs(partialPatches - partialTemplate(:)), 1);
            lastPartialScoresGrid(rowStart:rowEnd, :) = reshape(partialScores, rowsInBatch, numberOfColumns);
        end

        lastAliveGrid = aliveGrid;
        rejectMask = aliveGrid & (lastPartialScoresGrid >= threshold);
        rejectedCount = rejectedCount + sum(rejectMask(:));
        aliveGrid(rejectMask) = false;
        if ~any(aliveGrid(:))
            break;
        end
    end
end

if ~any(aliveGrid(:))
    % Защитный fallback: сохраняем лучший из кандидатов последней ступени,
    % чтобы слишком строгий k не оставлял алгоритм без координат.
    eligibleScores = lastPartialScoresGrid;
    eligibleScores(~lastAliveGrid) = inf;
    [~, fallbackIndex] = min(eligibleScores(:));
    aliveGrid(fallbackIndex) = true;
    rejectedCount = max(0, rejectedCount - 1);
    fallback = true;
end

% Вычисляем полный критерий блоками, только для неотсеянных кандидатов.
for rowStart = 1:batchRows:numberOfRows
    rowEnd = min(numberOfRows, rowStart + batchRows - 1);
    rowsInBatch = rowEnd - rowStart + 1;
    localAlive = aliveGrid(rowStart:rowEnd, :);
    if ~any(localAlive(:))
        continue;
    end
    fullRegion = searchRegion(rowStart:(rowEnd + templateHeight - 1), ...
        1:(numberOfColumns + templateWidth - 1));
    fullPatches = im2col(fullRegion, [templateHeight templateWidth], 'sliding');
    selectedPatches = fullPatches(:, localAlive(:));
    selectedScores = calculateCriterion(selectedPatches, template, criterion);
    localScoreMap = inf(rowsInBatch, numberOfColumns);
    localScoreMap(localAlive) = selectedScores;
    scoreMap(rowStart:rowEnd, :) = localScoreMap;
end

[bestScore, bestIndex] = min(scoreMap(:));
[bestRow, bestColumn] = ind2sub(size(scoreMap), bestIndex);
bestXY = [xMin + bestColumn - 1, yMin + bestRow - 1];
boundaryHit = bestRow == 1 || bestRow == numberOfRows || ...
    bestColumn == 1 || bestColumn == numberOfColumns;

info = struct();
info.scoreMap = scoreMap;
info.bestRC = [bestRow bestColumn];
info.searchOrigin = [xMin yMin];
info.rejectedPct = 100 * rejectedCount / max(1, numberOfCandidates);
info.boundaryHit = boundaryHit;
info.fallbackUsed = fallback;
end

function scores = calculateCriterion(patches, template, criterion)
templateVector = double(template(:));
patches = double(patches);
switch criterion
    case 'classic'
        % Минимизация отрицательного скалярного произведения эквивалентна
        % максимизации классической корреляционной функции.
        scores = -(templateVector' * patches);
    case 'normalized'
        numerator = templateVector' * patches;
        denominator = sqrt(sum(templateVector .^ 2) * sum(patches .^ 2, 1));
        scores = -numerator ./ max(denominator, eps);
    case 'absdiff'
        scores = sum(abs(patches - templateVector), 1);
    case 'sqdiff'
        difference = patches - templateVector;
        scores = sum(difference .^ 2, 1);
    otherwise
        error('Lab4:UnknownCriterion', 'Неизвестный критерий: %s', criterion);
end
end

function runDir = makeRunDirectory(parentFolder, runName)
runDir = fullfile(parentFolder, runName);
if ~isfolder(runDir)
    mkdir(runDir);
end
end

function saveRunArtifacts(result, frameFiles, roi, opts, outputFolder)
% 1) Снимок последовательности с рамками на начальном, среднем и последнем кадрах.
numberOfFrames = numel(frameFiles);
keyFrames = unique([1, max(1, round((numberOfFrames + 1) / 2)), numberOfFrames]);
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [40 40 1500 900], ...
    'Name', 'Результат слежения');
layout = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for i = 1:numel(keyFrames)
    frameIndex = keyFrames(i);
    ax = nexttile(layout, i);
    frame = readGrayFrame(frameFiles{frameIndex});
    imshow(frame, 'Parent', ax);
    hold(ax, 'on');
    rect = [result.locations(frameIndex, 1), result.locations(frameIndex, 2), ...
        roi.rect(3), roi.rect(4)];
    rectangle(ax, 'Position', rect, 'EdgeColor', 'y', 'LineWidth', 2);
    title(ax, sprintf('Кадр %d', frameIndex), 'Interpreter', 'none');
    hold(ax, 'off');
end
ax = nexttile(layout, 4);
plot(ax, result.locations(:, 1), result.locations(:, 2), '-o', ...
    'LineWidth', 1.4, 'MarkerSize', 3);
set(ax, 'YDir', 'reverse');
grid(ax, 'on');
xlabel(ax, 'X, пиксели');
ylabel(ax, 'Y, пиксели');
title(ax, 'Траектория координат');
title(layout, sprintf('%s | %s | R=%d | alpha=%.2f', roi.label, ...
    criterionLabel(opts.criterion), opts.searchRadius, opts.blend), 'Interpreter', 'none');
exportgraphics(fig, fullfile(outputFolder, 'tracking_screenshot.png'), 'Resolution', 200);
if opts.saveEditableFigures
    savefig(fig, fullfile(outputFolder, 'tracking_screenshot.fig'));
end
close(fig);

% 2) Графики Fкр, межкадровых смещений и последней карты критерия.
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [40 40 1600 950], ...
    'Name', 'Критериальные функции и смещения');
layout = tiledlayout(fig, 2, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
frameAxis = 2:numberOfFrames;
ax = nexttile(layout, 1);
plot(ax, frameAxis, result.scores(2:end), 'LineWidth', 1.5);
grid(ax, 'on');
xlabel(ax, 'Номер кадра');
ylabel(ax, 'F_{кр}');
title(ax, 'Критериальная функция');
ax = nexttile(layout, 2);
plot(ax, frameAxis, abs(result.deltaX(2:end)), 'r', 'LineWidth', 1.3);
hold(ax, 'on');
plot(ax, frameAxis, abs(result.deltaY(2:end)), 'b', 'LineWidth', 1.3);
hold(ax, 'off');
grid(ax, 'on');
xlabel(ax, 'Номер кадра');
ylabel(ax, 'Смещение, пиксели');
legend(ax, '|Delta X|', '|Delta Y|', 'Location', 'best');
title(ax, 'Смещение объекта за кадр');
ax = nexttile(layout, 3);
plot(ax, frameAxis, result.frameTimes(2:end), 'LineWidth', 1.3);
grid(ax, 'on');
xlabel(ax, 'Номер кадра');
ylabel(ax, 'Время, с');
title(ax, sprintf('Время обработки, среднее %.5f с/кадр', result.meanFrameTime));
ax = nexttile(layout, 4);
plot(ax, frameAxis, result.rejectedPct(2:end), 'LineWidth', 1.3);
grid(ax, 'on');
xlabel(ax, 'Номер кадра');
ylabel(ax, 'Отсеяно точек, %');
title(ax, sprintf('Отсеивание, среднее %.2f %%', result.meanRejectedPct));
ax = nexttile(layout, 5);
if ~isempty(result.scoreMapLast)
    imagesc(ax, result.scoreMapLast);
    set(ax, 'YDir', 'reverse');
    axis(ax, 'image');
    colorbar(ax);
    hold(ax, 'on');
    plot(ax, result.bestRCLast(2), result.bestRCLast(1), 'r+', 'MarkerSize', 12, 'LineWidth', 2);
    hold(ax, 'off');
    title(ax, 'Карта критерия в последнем кадре');
    xlabel(ax, 'X в зоне поиска');
    ylabel(ax, 'Y в зоне поиска');
else
    axis(ax, 'off');
    text(ax, 0.1, 0.5, 'Карта критерия недоступна', 'Parent', ax);
end
ax = nexttile(layout, 6);
stairs(ax, frameAxis, double(result.boundaryHit(2:end)), 'LineWidth', 1.3);
hold(ax, 'on');
stairs(ax, frameAxis, double(result.fallbackUsed(2:end)) + 1.1, 'LineWidth', 1.3);
hold(ax, 'off');
set(ax, 'YTick', [0 1 1.1 2.1], 'YTickLabel', {'нет','граница','нет','fallback'});
grid(ax, 'on');
xlabel(ax, 'Номер кадра');
ylabel(ax, 'Событие');
title(ax, 'Граничные попадания и fallback');
title(layout, sprintf('%s | %s | R=%d | alpha=%.2f | stages=%d | k=%.2f', ...
    roi.label, criterionLabel(opts.criterion), opts.searchRadius, opts.blend, ...
    opts.seqStages, opts.seqK), 'Interpreter', 'none');
exportgraphics(fig, fullfile(outputFolder, 'metrics_screenshot.png'), 'Resolution', 200);
if opts.saveEditableFigures
    savefig(fig, fullfile(outputFolder, 'metrics_screenshot.fig'));
end
close(fig);

% 3) Сравнение исходного и итогового эталонов для оценки его сползания.
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [80 80 1200 430], ...
    'Name', 'Сравнение эталонов');
layout = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
ax = nexttile(layout, 1);
imshow(roi.template, 'Parent', ax);
title(ax, 'Исходный эталон');
ax = nexttile(layout, 2);
imshow(result.finalTemplate, 'Parent', ax);
title(ax, 'Итоговый эталон');
ax = nexttile(layout, 3);
imshow(abs(double(result.finalTemplate) - double(roi.template)), [], 'Parent', ax);
title(ax, 'Модуль разности');
title(layout, sprintf('%s | alpha=%.2f', roi.label, opts.blend), 'Interpreter', 'none');
exportgraphics(fig, fullfile(outputFolder, 'template_comparison.png'), 'Resolution', 200);
if opts.saveEditableFigures
    savefig(fig, fullfile(outputFolder, 'template_comparison.fig'));
end
close(fig);

% 4) Численные массивы каждого опыта, чтобы графики можно было перестроить.
save(fullfile(outputFolder, 'tracking_data.mat'), 'result', 'opts', 'roi', '-v7.3');
frameNumbers = (1:numberOfFrames)';
frameTable = table(frameNumbers, result.locations(:, 1), result.locations(:, 2), ...
    result.scores, result.deltaX, result.deltaY, result.frameTimes, ...
    result.rejectedPct, result.boundaryHit, result.fallbackUsed, ...
    'VariableNames', {'Frame','X_px','Y_px','Fcrit','DeltaX_px','DeltaY_px', ...
    'FrameTime_s','Rejected_pct','BoundaryHit','FallbackUsed'});
writetable(frameTable, fullfile(outputFolder, 'tracking_per_frame.csv'));
end

function label = criterionLabel(criterion)
switch criterion
    case 'classic'
        label = 'Классическая корреляция';
    case 'normalized'
        label = 'Нормированная корреляция';
    case 'absdiff'
        label = 'Модуль разности';
    case 'sqdiff'
        label = 'Квадрат разности';
    otherwise
        label = criterion;
end
end

function deviation = trajectoryDeviation(candidate, reference)
if size(candidate.locations, 1) ~= size(reference.locations, 1)
    deviation = inf;
    return;
end
distance = hypot(candidate.locations(:, 1) - reference.locations(:, 1), ...
    candidate.locations(:, 2) - reference.locations(:, 2));
deviation = max(distance);
end

function rows = addResultRow(rows, section, sequenceName, roi, opts, result, ...
    deviation, stable, runDir)
if opts.noiseVariance > 0
    noiseType = opts.noiseType;
else
    noiseType = 'none';
end
if isempty(deviation) || isnan(deviation)
    deviation = 0;
end
rows(end + 1, :) = {section, sequenceName, roi.label, criterionLabel(opts.criterion), ...
    opts.searchRadius, opts.blend, noiseType, opts.noiseVariance, opts.seqStages, ...
    opts.seqK, result.meanFrameTime, result.maxAbsDx, result.maxAbsDy, ...
    result.maxStep, result.meanStep, result.meanRejectedPct, result.fallbackCount, ...
    result.boundaryHits, result.suspectedLossFrame, deviation, logical(stable), runDir};
end

function tag = numberTag(value)
tag = strrep(sprintf('%.3f', value), '.', 'p');
end

function writeRunSummary(outDir, resultsTable, cfg, seq1Dir, seq2Dir, count1, count2)
fileName = fullfile(outDir, 'run_summary.txt');
fid = fopen(fileName, 'w', 'n', 'UTF-8');
if fid < 0
    warning('Lab4:CannotWriteSummary', 'Не удалось создать файл сводки.');
    return;
end
fprintf(fid, 'ЛАБОРАТОРНАЯ РАБОТА №4 — ИССЛЕДОВАНИЕ КОРРЕЛЯЦИОННЫХ АЛГОРИТМОВ\n');
fprintf(fid, 'Среда выполнения: MATLAB R2025b\n\n');
fprintf(fid, 'ИСХОДНЫЕ ПОСЛЕДОВАТЕЛЬНОСТИ\n');
fprintf(fid, 'Seq1: %s (%d кадров)\n', seq1Dir, count1);
fprintf(fid, 'Sec2: %s (%d кадров)\n\n', seq2Dir, count2);
fprintf(fid, 'ПАРАМЕТРЫ АВТОМАТИЗИРОВАННОГО ИССЛЕДОВАНИЯ\n');
fprintf(fid, 'Допустимое расхождение с контрольной траекторией: %.1f пикс.\n', cfg.referenceTolerancePx);
fprintf(fid, 'Коэффициенты межкадровой фильтрации: %s\n', mat2str(cfg.filterCoefficients));
fprintf(fid, 'Дисперсии гауссовского шума: %s\n', mat2str(cfg.noiseVariances));
fprintf(fid, 'Количество ступеней последовательных испытаний: %s\n', mat2str(cfg.sequentialStages));
fprintf(fid, 'Значения коэффициента k: %s\n\n', mat2str(cfg.sequentialK));
fprintf(fid, 'ВАЖНО О МЕТОДИКЕ АВТОМАТИЧЕСКОЙ ОЦЕНКИ\n');
fprintf(fid, ['В исходной методичке нет размеченной эталонной траектории объекта. ' ...
    'Поэтому минимальная зона поиска и устойчивость автоматически оцениваются ' ...
    'относительно контрольного запуска с исходной зоной поиска. Допуск задан ' ...
    'равным %.1f пикс. Это сравнительная, а не абсолютная ошибка относительно ' ...
    'истинных координат.\n'], cfg.referenceTolerancePx);
fprintf(fid, ['Повторяющиеся попадания найденного положения на границу зоны поиска ' ...
    'помечаются как возможный признак срыва. Это предупреждение для визуальной ' ...
    'проверки, а не безусловное доказательство потери объекта.\n\n']);
fprintf(fid, 'ПЕРЕЧЕНЬ ОПЫТОВ И ЧИСЛЕННЫХ РЕЗУЛЬТАТОВ\n');
fprintf(fid, ['CSV-файл results_summary.csv содержит одну строку на каждый опыт: ' ...
    'среднее время кадра, максимальные смещения, процент отсева, число fallback, ' ...
    'число попаданий на границу поиска, предполагаемый кадр срыва и расхождение ' ...
    'с контрольной траекторией.\n']);
fprintf(fid, 'Для каждого опыта сохранены tracking_screenshot.png, metrics_screenshot.png и template_comparison.png.\n');
fprintf(fid, 'Редактируемые MATLAB-фигуры сохранены в формате FIG.\n\n');
noiseMask = strcmp(resultsTable.Section, '2.2_gaussian_noise');
if any(noiseMask)
    noiseResults = resultsTable(noiseMask, :);
    stableNoise = noiseResults.StableVsReference & (noiseResults.SuspectedLossFrame == 0);
    if any(stableNoise)
        maxStableVariance = max(noiseResults.NoiseVariance(stableNoise));
        fprintf(fid, 'Максимальная испытанная устойчивая дисперсия гауссовского шума: %.4g\n', maxStableVariance);
    else
        fprintf(fid, 'Устойчивого режима при испытанных дисперсиях шума не обнаружено.\n');
    end
    failedNoise = noiseResults(~stableNoise, :);
    if ~isempty(failedNoise)
        fprintf(fid, 'Первая испытанная неустойчивая дисперсия: %.4g\n', min(failedNoise.NoiseVariance));
    else
        fprintf(fid, 'Потеря устойчивости в заданном диапазоне дисперсий не обнаружена; верхняя граница эксперимента не достигнута.\n');
    end
end
fprintf(fid, '\nЧИСЛО ОПЫТОВ: %d\n', height(resultsTable));
fprintf(fid, 'Каталог результатов: %s\n', outDir);
fclose(fid);
end

function saveOverviewFigure(outDir, resultsTable)
% Компактный обзор результатов для приложения к отчёту.
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [80 80 1500 850], ...
    'Name', 'Сводка лабораторной работы №4');
layout = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

% Сравнение критериев на минимальных зонах поиска.
ax = nexttile(layout, 1);
mask = strcmp(resultsTable.Section, '1.3_criteria_at_min_zone');
if any(mask)
    selected = resultsTable(mask, :);
    labels = strcat(selected.Object, ' / ', selected.Criterion);
    bar(ax, selected.MaxStep_px);
    ax.XTick = 1:numel(labels);
    ax.XTickLabel = labels;
    ax.XTickLabelRotation = 45;
    ylabel(ax, 'Максимальное смещение, пикс.');
    title(ax, 'Критерии при минимальной испытанной зоне');
    grid(ax, 'on');
else
    axis(ax, 'off');
end

% Межкадровая фильтрация для первого автомобиля.
ax = nexttile(layout, 2);
mask = strcmp(resultsTable.Section, '2.1_filter_modes') & strcmp(resultsTable.Object, 'Автомобиль 1');
if any(mask)
    selected = sortrows(resultsTable(mask, :), 'TemplateCoefficient');
    plot(ax, selected.TemplateCoefficient, selected.MaxStep_px, '-o', 'LineWidth', 1.5);
    grid(ax, 'on');
    xlabel(ax, 'Коэффициент фильтрации alpha');
    ylabel(ax, 'Максимальное смещение, пикс.');
    title(ax, 'Влияние способа обновления эталона');
else
    axis(ax, 'off');
end

% Гауссовский шум.
ax = nexttile(layout, 3);
mask = strcmp(resultsTable.Section, '2.2_gaussian_noise');
if any(mask)
    selected = resultsTable(mask, :);
    plot(ax, selected.NoiseVariance, selected.MaxStep_px, '-s', 'LineWidth', 1.5);
    grid(ax, 'on');
    xlabel(ax, 'Дисперсия шума');
    ylabel(ax, 'Максимальное смещение, пикс.');
    title(ax, 'Влияние гауссовского шума');
else
    axis(ax, 'off');
end

% Последовательные испытания.
ax = nexttile(layout, 4);
mask = strcmp(resultsTable.Section, '3.1_sequential_tests');
if any(mask)
    selected = resultsTable(mask, :);
    scatter(ax, selected.MaxDeviationFromReference_px, selected.MeanRejected_pct, ...
        55, selected.Stages, 'filled');
    grid(ax, 'on');
    xlabel(ax, 'Максимальное расхождение с контрольной траекторией, пикс.');
    ylabel(ax, 'Средний процент отсева, %');
    title(ax, 'Компромисс: отсеивание и устойчивость');
    colorbar(ax);
else
    axis(ax, 'off');
end

title(layout, 'Лабораторная работа №4 — сводка автоматизированных экспериментов');
exportgraphics(fig, fullfile(outDir, 'overview_screenshot.png'), 'Resolution', 220);
savefig(fig, fullfile(outDir, 'overview_screenshot.fig'));
close(fig);
end
