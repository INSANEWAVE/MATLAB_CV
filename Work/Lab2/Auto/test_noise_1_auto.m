close all; clear;
inputFile = 'C:\Users\Insanewave\Desktop\MATLAB_CV\Work\Lab2\izobr1.BMP';
outputDir = fullfile(fileparts(inputFile), 'test_noise_1');
if ~exist(outputDir,'dir'), mkdir(outputDir); end
Image = imread(inputFile);
if size(Image,3) ~= 1, Image = rgb2gray(Image); end
Image = im2double(Image);

noiseTypes = {'gaussian','salt & pepper','speckle'};
initialParameters = [0 0 0]; stepParameters = [0.002 0.04 0.004];
finalParameters = [0.01 0.2 0.02];
h1 = ones(3)/9; h2 = [1 1 1;1 2 1;1 1 1]/10;
h3 = [1 2 1;2 4 2;1 2 1]/16;

for k = 1:numel(noiseTypes)
    noise_type = noiseTypes{k};
    p0 = initialParameters(k); dp = stepParameters(k); pf = finalParameters(k);
    p = p0:dp:pf;
    e1=zeros(size(p)); e2=e1; e3=e1; ew=e1; em=e1;
    for i=1:numel(p)
        if strcmp(noise_type,'gaussian')
            Noised = imnoise(Image,'gaussian',0,p(i));
        else
            Noised = imnoise(Image,noise_type,p(i));
        end
        Smoothed1=imfilter(Noised,h1); Smoothed2=imfilter(Noised,h2);
        Smoothed3=imfilter(Noised,h3); Smoothed4=wiener2(Noised,[3 3]);
        Smoothed5=medfilt2(Noised,[3 3]);
        e1(i)=rmse(Image,Smoothed1); e2(i)=rmse(Image,Smoothed2);
        e3(i)=rmse(Image,Smoothed3); ew(i)=rmse(Image,Smoothed4);
        em(i)=rmse(Image,Smoothed5);
    end

    % The original script displays the images from the final parameter only.
    v=p(end); tag=strrep(sprintf('%.3f',v),'.','p');
    prefix=strrep(strrep(noise_type,' ','_'),'&','and');
    if strcmp(noise_type,'gaussian'), pName='variance'; pLabel='Gaussian noise variance';
    elseif strcmp(noise_type,'salt & pepper'), pName='density'; pLabel='Salt-and-pepper noise density';
    else, pName='variance'; pLabel='Speckle noise parameter'; end
    common=sprintf('%s_%s_%s',prefix,pName,tag);

    saveImage(Image,outputDir,[prefix '_original_input_image'],'Original image');
    saveImage(Noised,outputDir,[common '_noisy_input_image'],'Noisy image');
    saveImage(Smoothed1,outputDir,[common '_smoothed_image_mean_mask_1'],'Mean mask 1');
    saveImage(Smoothed2,outputDir,[common '_smoothed_image_weighted_mask_2'],'Weighted mask 2');
    saveImage(Smoothed3,outputDir,[common '_smoothed_image_gaussian_mask_3'],'Gaussian mask 3');
    saveImage(Smoothed4,outputDir,[common '_smoothed_image_wiener_filter_3x3'],'Wiener filter');
    saveImage(Smoothed5,outputDir,[common '_smoothed_image_median_filter_3x3'],'Median filter');

    fig=figure;
    plot(p,e1,p,e2,p,e3,p,ew,p,em);
    legend('mask 1','mask 2','mask 3','Wiener','Median','Location','best');
    ylabel('Root mean square error (RMSE)'); xlabel(pLabel);
    title(['Noise suppression: ' noise_type]); grid on;
    range=sprintf('range_%s_to_%s_step_%s', ...
        strrep(sprintf('%.3f',p0),'.','p'),strrep(sprintf('%.3f',pf),'.','p'), ...
        strrep(sprintf('%.3f',dp),'.','p'));
    savePng(fig,outputDir,[prefix '_RMSE_comparison_plot_' range]);
end

function value=rmse(A,B)
value=sqrt(sum((A(:)-B(:)).^2)/numel(A));
end
function saveImage(A,folder,name,caption)
fig=figure; imshow(A); title(caption,'Interpreter','none'); savePng(fig,folder,name);
end
function savePng(fig,folder,name)
exportgraphics(fig,fullfile(folder,[name '.png']),'Resolution',300); close(fig);
end
