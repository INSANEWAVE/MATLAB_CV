close all; clear;
inputFile = 'C:\Users\Insanewave\Desktop\MATLAB_CV\Work\Lab2\izobr1.BMP';
outputDir=fullfile(fileparts(inputFile),'test_edge_4');
if ~exist(outputDir,'dir'), mkdir(outputDir); end
Image=imread(inputFile);
if size(Image,3)>1, Image=rgb2gray(Image); end
Image=im2double(Image);

% Combined reference image, formed exactly as in the original program.
ES=edge(Image,'sobel'); EP=edge(Image,'prewitt'); ER=edge(Image,'roberts');
EL=edge(Image,'log'); EC=edge(Image,'canny');
ET=(double(ES)+double(EP)+double(ER)+double(EL)+double(EC))>2;
saveImage(Image,outputDir,'edge_detection_original_input_image','Original image');
saveImage(ET,outputDir,'edge_detection_combined_reference_image','Combined reference contours');

methods={'sobel','prewitt','roberts','log','canny'};
ranges=[0.010 0.100; 0.010 0.100; 0.040 0.130; 0.002 0.020; 0.160 0.430];
nThresholds=10;

for k=1:numel(methods)
    method=methods{k}; p=linspace(ranges(k,1),ranges(k,2),nThresholds);
    quality=zeros(size(p)); edgeResults=cell(size(p));
    for i=1:numel(p)
        edgeResults{i}=edge(Image,method,p(i));
        intersection=nnz(edgeResults{i}&ET); unionCount=nnz(edgeResults{i}|ET);
        if unionCount>0, quality(i)=intersection/unionCount; end
    end

    % Select the best threshold according to the Jaccard score.
    [bestQuality,bestIndex]=max(quality);
    bestThreshold=p(bestIndex); bestEdges=edgeResults{bestIndex};
    bestTag=strrep(sprintf('%.4f',bestThreshold),'.','p');
    saveImage(bestEdges,outputDir, ...
        sprintf('%s_best_contour_result_threshold_%s_quality_%0.4f',method,bestTag,bestQuality), ...
        sprintf('Best %s result, threshold %.4f, quality %.4f',method,bestThreshold,bestQuality));

    % Keep the quality curve: it documents the parameter sweep and marks the selected result.
    fig=figure; plot(p,quality,'-o'); hold on;
    plot(bestThreshold,bestQuality,'r*','MarkerSize',10); hold off;
    xlabel('Threshold'); ylabel('Jaccard quality'); grid on;
    title(sprintf('%s: quality versus threshold; selected threshold %.4f',method,bestThreshold), ...
        'Interpreter','none');
    legend('Quality','Selected best threshold','Location','best');
    rangeTag=sprintf('threshold_%s_to_%s_n_%02d', ...
        strrep(sprintf('%.4f',ranges(k,1)),'.','p'), ...
        strrep(sprintf('%.4f',ranges(k,2)),'.','p'),nThresholds);
    savePng(fig,outputDir,[method '_quality_curve_' rangeTag '_best_' bestTag]);
    fprintf('%s: best threshold %.4f; Jaccard quality %.6f\n',method,bestThreshold,bestQuality);
end

function saveImage(A,folder,name,caption)
fig=figure; imshow(A); title(caption,'Interpreter','none'); savePng(fig,folder,name);
end
function savePng(fig,folder,name)
exportgraphics(fig,fullfile(folder,[name '.png']),'Resolution',300); close(fig);
end
