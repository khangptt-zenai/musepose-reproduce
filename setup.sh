#!/bin/bash
set -e 

echo "========================================================="
echo "INSTALL REQUIREMENTS"
echo "========================================================="
sudo apt-get update
sudo apt-get install -y ffmpeg libgl1-mesa-glx libglib2.0-0 wget git

# Cài đặt Pytorch và các thư viện trong requirements
pip install -r requirements.txt
pip install -U openmim
mim install "mmcv>=2.0.1"
mim install mmdet mmengine mmpose

# Xử lý lỗi phiên bản HuggingFace Hub với Diffusers
pip install huggingface_hub==0.24.6

echo "========================================================="
echo "🔴 DOWNLOAD WEIGHTS MUSEPOSE"
echo "========================================================="
mkdir -p pretrained_weights
cd pretrained_weights

# Tạo cấu trúc thư mục
mkdir -p MusePose dwpose sd-image-variations-diffusers/unet image_encoder sd-vae-ft-mse control_v11p_sd15_openpose animatediff

# 1. MusePose Weights
wget -O MusePose/denoising_unet.pth https://huggingface.co/TMElyralab/MusePose/resolve/main/MusePose/denoising_unet.pth
wget -O MusePose/motion_module.pth https://huggingface.co/TMElyralab/MusePose/resolve/main/MusePose/motion_module.pth
wget -O MusePose/pose_guider.pth https://huggingface.co/TMElyralab/MusePose/resolve/main/MusePose/pose_guider.pth
wget -O MusePose/reference_unet.pth https://huggingface.co/TMElyralab/MusePose/resolve/main/MusePose/reference_unet.pth

# 2. DWPose & YoloX
wget -O dwpose/dw-ll_ucoco_384.pth https://huggingface.co/yzd-v/DWPose/resolve/main/dw-ll_ucoco_384.pth
wget -O dwpose/yolox_l_8x8_300e_coco.pth https://download.openmmlab.com/mmdetection/v2.0/yolox/yolox_l_8x8_300e_coco/yolox_l_8x8_300e_coco_20211126_140236-d3bd2b23.pth

# 3. Stable Diffusion Components
# Image Variations UNet
wget -O sd-image-variations-diffusers/unet/config.json https://huggingface.co/lambdalabs/sd-image-variations-diffusers/resolve/main/unet/config.json
wget -O sd-image-variations-diffusers/unet/diffusion_pytorch_model.bin https://huggingface.co/lambdalabs/sd-image-variations-diffusers/resolve/main/unet/diffusion_pytorch_model.bin

# Image Encoder
wget -O image_encoder/config.json https://huggingface.co/lambdalabs/sd-image-variations-diffusers/resolve/main/image_encoder/config.json
wget -O image_encoder/pytorch_model.bin https://huggingface.co/lambdalabs/sd-image-variations-diffusers/resolve/main/image_encoder/pytorch_model.bin

# VAE
wget -O sd-vae-ft-mse/config.json https://huggingface.co/stabilityai/sd-vae-ft-mse/resolve/main/config.json
wget -O sd-vae-ft-mse/diffusion_pytorch_model.bin https://huggingface.co/stabilityai/sd-vae-ft-mse/resolve/main/diffusion_pytorch_model.bin

cd ..

echo "========================================================="
echo "FACEFUSION DOWNLOAD"
echo "========================================================="
if [ ! -d "facefusion" ]; then
    git clone https://github.com/facefusion/facefusion.git
fi

cd facefusion
# Tạo môi trường ảo riêng cho FaceFusion để không đụng độ thư viện của MusePose
python3 -m venv venv
source venv/bin/activate

# Cài đặt UI & Lõi
python install.py --onnxruntime cuda --skip-conda

# Cài đặt GPU Execution & Công cụ Xử lý Video
pip install onnxruntime-gpu --extra-index-url https://download.pytorch.org/whl/cu118
pip install ffmpeg-python

# Tải Models siêu nét
mkdir -p .assets/models
wget -O .assets/models/inswapper_128.onnx https://github.com/facefusion/facefusion-assets/releases/download/models/inswapper_128.onnx
wget -O .assets/models/gfpgan_1.4.onnx https://github.com/facefusion/facefusion-assets/releases/download/models/gfpgan_1.4.onnx

deactivate
cd ..

echo "========================================================="
echo "DONE."
echo "========================================================="
