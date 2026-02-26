#!/bin/bash
# ==============================================================================
# Pipeline Xử Lý SIÊU THỰC (MusePose + FaceFusion)
# Tự động hóa kết xuất Video chất lượng cao nhất và Hoán đổi Gương Mặt Nét 4K
# ==============================================================================
# Hướng dẫn sử dụng:
# ./hyper_process.sh <IMAGE_PATH> <VIDEO_PATH> <THỜI_GIAN_GIÂY>
# Ví dụ: ./hyper_process.sh ./assets/images/my_example.jpg ./assets/videos/tiktok_video_1.mp4 5
# ==============================================================================

if [ "$#" -ne 3 ]; then
    echo "⚠️ SỬ DỤNG SAI CÚ PHÁP!"
    echo "Cách dùng: ./hyper_process.sh <đường_dẫn_ảnh> <đường_dẫn_video> <độ_dài_giây>"
    exit 1
fi

IMAGE_PATH=$(realpath "$1")
VIDEO_PATH=$(realpath "$2")
DURATION="$3"

# Tính toán FPS gốc và số Frames cần thiết bằng Python (tương tự process.sh)
FPS_STR=$(ffprobe -v error -select_streams v -of default=noprint_wrappers=1:nokey=1 -show_entries stream=r_frame_rate "$VIDEO_PATH" | head -n1)
MAX_FRAMES=$(python3 -c "
try:
    f = '$FPS_STR'
    dur = float('$DURATION')
    if '/' in f:
        fps = float(f.split('/')[0]) / float(f.split('/')[1])
    else:
        fps = float(f)
    print(int(dur * fps + 0.5))
except:
    print(int(float('$DURATION') * 30))
")

echo "========================================================="
echo "🔴 QUÁ TRÌNH 1: TẠO CHUYỂN ĐỘNG CƠ THỂ MƯỢT MÀ BẰNG MUSEPOSE"
echo "========================================================="
echo "⏳ Đang cấu hình xuất $DURATION giây (Tương đương $MAX_FRAMES khung hình)..."

# Bước 1.1: Trích xuất Dáng nhảy
python pose_align.py --imgfn_refer "$IMAGE_PATH" --vidfn "$VIDEO_PATH" --max_frame "$MAX_FRAMES"

# Bước 1.2: Tạo Config
IMG_NAME=$(basename "$IMAGE_PATH" | cut -d. -f1)
VID_NAME=$(basename "$VIDEO_PATH" | cut -d. -f1)
ALIGN_VID=$(realpath "./assets/poses/align/img_${IMG_NAME}_video_${VID_NAME}.mp4")
TEMP_CONFIG=$(realpath "./configs/temp_process.yaml")
cp ./configs/test_stage_2.yaml "$TEMP_CONFIG"

python3 -c "
from omegaconf import OmegaConf
cfg = OmegaConf.load('$TEMP_CONFIG')
cfg.test_cases = {'$IMAGE_PATH': ['$ALIGN_VID']}
OmegaConf.save(cfg, '$TEMP_CONFIG')
"

# Bước 1.3: Chạy AI MusePose
export PYTORCH_CUDA_ALLOC_CONF=max_split_size_mb:128
python test_stage_2.py --config "$TEMP_CONFIG" -W 768 -H 768 --skip 0 --steps 30 --cfg 4.0 -L "$MAX_FRAMES" -S 8 -O 1

# Tìm video vừa tạo ra (Chưa có tiếng, hình mặt mờ)
MUSE_OUT_VID=$(ls -t ./output/video-*/${IMG_NAME}_img_${IMG_NAME}_video_${VID_NAME}_*.mp4 2>/dev/null | head -n 1)
MUSE_OUT_VID=$(realpath "$MUSE_OUT_VID" 2>/dev/null)

if [ ! -f "$MUSE_OUT_VID" ]; then
    echo "❌ LỖI: Không tìm thấy Video do MusePose tạo ra!"
    exit 1
fi

echo "========================================================="
echo "🔵 QUÁ TRÌNH 2: PHỤC HỒI & HOÁN ĐỔI KHUÔN MẶT SIÊU NÉT BẰNG FACEFUSION"
echo "========================================================="
# Chuyển hướng vào thư mục FaceFusion đã cài đặt
cd /root/MusePose/facefusion || exit
source venv/bin/activate

# Tên file đầu ra hoàn chỉnh
FINAL_MP4_NO_AUDIO="${MUSE_OUT_VID%.mp4}_FACE_FIXED.mp4"
FINAL_MP4_WITH_AUDIO="${MUSE_OUT_VID%.mp4}_FACE_FIXED_AUDIO.mp4"

echo "🎨 Đang khôi phục khuôn mặt độ phân giải cao..."

# Chạy FaceFusion ở chế độ Headless (CLI)
# -s: Ảnh gốc làm khuôn mặt mục tiêu
# -t: Video đầu ra của MusePose bị vỡ mặt
# -o: Nơi xuất file
# --frame-processors face_swapper face_enhancer: Ép dùng Swapper + Làm nét HD (gfpgan)
# --execution-providers cuda: Dùng GPU

python facefusion.py headless-run \
    -s "$IMAGE_PATH" \
    -t "$MUSE_OUT_VID" \
    -o "$FINAL_MP4_NO_AUDIO" \
    --processors face_swapper face_enhancer \
    --face-swapper-model inswapper_128 \
    --face-enhancer-model gfpgan_1.4 \
    --execution-providers cuda

# Thoát venv FaceFusion
deactivate
cd /root/MusePose || exit

echo "========================================================="
echo "🎬 QUÁ TRÌNH 3: HẬU KỲ VÀ GHÉP ÂM THANH"
echo "========================================================="
if [ -f "$FINAL_MP4_NO_AUDIO" ]; then
    # Lệnh ghép Audio gốc vào Video AI siêu nét
    ffmpeg -i "$FINAL_MP4_NO_AUDIO" -i "$VIDEO_PATH" -c:v copy -map 0:v:0 -map 1:a:0 -c:a aac -shortest "$FINAL_MP4_WITH_AUDIO" -y -loglevel error
    
    echo "=========================================================================="
    echo "🎯 KẾT QUẢ SIÊU THỰC ĐÃ HOÀN TẤT!"
    echo "🌟 Video Gốc Mờ (MusePose)             : $MUSE_OUT_VID"
    echo "💎 Video Siêu Nét Có Tiếng (FaceFusion): $FINAL_MP4_WITH_AUDIO"
    echo "=========================================================================="
else
    echo "❌ LỖI: FaceFusion xử lý khuôn mặt thất bại!"
fi
