close all; clear;
inputFile = 'C:\Users\Insanewave\Desktop\MATLAB_CV\Work\Lab2\izobr1.BMP';
outputDir = fullfile(fileparts(inputFile),'test_restore_2');
if ~exist(outputDir,'dir'), mkdir(outputDir); end
Image=imread(inputFile);
if size(Image,3)~=1, Image=rgb2gray(Image); end
Image=im2double(Image);

[nr,nc]=size(Image); newRows=256; newCols=256;
if nr>newRows, r1=round((nr-newRows)/2); r2=r1+newRows-1; else, r1=1; r2=nr; end
if nc>newCols, c1=round((nc-newCols)/2); c2=c1+newCols-1; else, c1=1; c2=nc; end
Image=Image(r1:r2,c1:c2);

blurTypes={'motion','disk','gaussian'};
p0s=[5 1 1]; dps=[5 1 1]; pfs=[25 5 5]; noiseVariance=0.001;
for k=1:numel(blurTypes)
    blur_type=blurTypes{k}; p0=p0s(k); dp=dps(k); pf=pfs(k);
    p=p0:dp:pf; ei=zeros(size(p)); ew=ei; eb=ei;
    for i=1:numel(p)
        switch blur_type
            case 'motion'
                theta=30; psf=fspecial('motion',p(i),theta);
            case 'disk'
                psf=fspecial('disk',p(i));
            case 'gaussian'
                sigma=p(i); psf=fspecial('gaussian',4*sigma,sigma);
        end
        Blurred=imfilter(Image,psf,'circular');
        BlurredNoisy=imnoise(Blurred,'gaussian',0,noiseVariance);
        inv_flt=deconvwnr(BlurredNoisy,psf);
        noise_power=abs(fftn(BlurredNoisy-Blurred)).^2;
        noise_acorr=fftshift(real(ifftn(noise_power)));
        image_power=abs(fftn(Image)).^2;
        image_acorr=fftshift(real(ifftn(image_power)));
        wnr_flt=deconvwnr(BlurredNoisy,psf,noise_acorr,image_acorr);
        init_psf=ones(size(psf));
        [blind_flt,psf_est]=deconvblind(BlurredNoisy,init_psf);
        ei(i)=rmse(Image,inv_flt); ew(i)=rmse(Image,wnr_flt); eb(i)=rmse(Image,blind_flt);
    end

    % As in the original script, display/export the final parameter's image set.
    v=p(end); noiseTag=strrep(sprintf('%.3f',noiseVariance),'.','p');
    switch blur_type
        case 'motion', ptag=sprintf('length_%02d_angle_030_deg',v); xlabelText='Motion length';
        case 'disk', ptag=sprintf('radius_%02d',v); xlabelText='Disk radius';
        case 'gaussian', ptag=sprintf('sigma_%02d_kernel_size_%02d',v,4*v); xlabelText='Gaussian sigma';
    end
    common=sprintf('%s_%s_noise_gaussian_mean_0_variance_%s',blur_type,ptag,noiseTag);
    saveImage(Image,outputDir,[blur_type '_original_input_image'],'Original image');
    saveImage(Blurred,outputDir,[common '_blurred_degraded_image'],'Blurred image');
    saveImage(BlurredNoisy,outputDir,[common '_blurred_and_gaussian_noisy_image'],'Blurred and noisy image');
    saveImage(inv_flt,outputDir,[common '_restored_image_inverse_filter_known_PSF'],'Inverse filter restoration',true);
    saveImage(wnr_flt,outputDir,[common '_restored_image_wiener_filter_known_PSF'],'Wiener restoration');
    saveImage(blind_flt,outputDir,[common '_restored_image_blind_deconvolution_initial_PSF_ones'],'Blind restoration');

    fig=figure; plot(p,ei,p,ew,p,eb);
    legend('Inverse','Wiener','Blind','Location','best');
    ylabel('Root mean square error (RMSE)'); xlabel(xlabelText);
    title(['Image restoration: ' blur_type]); grid on;
    range=sprintf('range_%g_to_%g_step_%g',p0,pf,dp);
    savePng(fig,outputDir,[blur_type '_RMSE_comparison_plot_' range '_noise_variance_' noiseTag]);
end

function value=rmse(A,B)
value=sqrt(sum((A(:)-B(:)).^2)/numel(A));
end
function saveImage(A,folder,name,caption,useRange)
if nargin<5, useRange=false; end
fig=figure; if useRange, imshow(A,[]); else, imshow(A); end
title(caption,'Interpreter','none'); savePng(fig,folder,name);
end
function savePng(fig,folder,name)
exportgraphics(fig,fullfile(folder,[name '.png']),'Resolution',300); close(fig);
end
