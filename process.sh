#!/bin/bash
# ==============================================================================
# Pipeline Xử Lý Nhanh MusePose (Tự động canh thời gian, ghép âm thanh, xuất GIF)
# ==============================================================================
# Hướng dẫn sử dụng:
# ./process.sh <IMAGE_PATH> <VIDEO_PATH> <THỜI_GIAN_GIÂY>
# Ví dụ: ./process.sh ./assets/images/my_example.jpg ./assets/videos/tiktok_video_1.mp4 5
# ==============================================================================

if [ "$#" -ne 3 ]; then
    echo "⚠️ SỬ DỤNG SAI CÚ PHÁP!"
    echo "Cách dùng: ./process.sh <đường_dẫn_ảnh> <đường_dẫn_video> <độ_dài_giây>"
    echo "Ví dụ: ./process.sh ./assets/images/my_example.jpg ./assets/videos/tiktok_video_1.mp4 10"
    exit 1
fi

IMAGE_PATH="$1"
VIDEO_PATH="$2"
DURATION="$3"

# Kiểm tra file tồn tại
if [ ! -f "$IMAGE_PATH" ]; then
    echo "❌ Lỗi: Không tìm thấy ảnh tại '$IMAGE_PATH'!"
    exit 1
fi
if [ ! -f "$VIDEO_PATH" ]; then
    echo "❌ Lỗi: Không tìm thấy video tại '$VIDEO_PATH'!"
    exit 1
fi

# Tính toán tổng số lượng Frames dựa vào Frame Rate gốc của Video
FPS_STR=$(ffprobe -v error -select_streams v -of default=noprint_wrappers=1:nokey=1 -show_entries stream=r_frame_rate "$VIDEO_PATH" | head -n1)

# Xử lý cắt chuỗi FPS (vid có thể trả về "30000/1001" thay vì "30") thông qua Python
MAX_FRAMES=$(python3 -c "
import sys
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

echo "⏳ Đang cấu hình xuất $DURATION giây (Tương đương $MAX_FRAMES khung hình ở FPS gốc)..."

# Bước 1: Trích xuất Dáng nhảy (Pose Alignment)
echo ""
echo "🚀 [BƯỚC 1/4] Trích xuất dáng nhảy tự động (Pose Alignment)..."
python pose_align.py --imgfn_refer "$IMAGE_PATH" --vidfn "$VIDEO_PATH" --max_frame "$MAX_FRAMES"

# Bước 2: Tạo Config tự động (Bẻ lái đường dẫn để MusePose nhận 2 file của bạn)
echo ""
echo "⚙️ [BƯỚC 2/4] Tạo cấu hình xử lý..."
IMG_NAME=$(basename "$IMAGE_PATH" | cut -d. -f1)
VID_NAME=$(basename "$VIDEO_PATH" | cut -d. -f1)
ALIGN_VID="./assets/poses/align/img_${IMG_NAME}_video_${VID_NAME}.mp4"
TEMP_CONFIG="./configs/temp_process.yaml"
cp ./configs/test_stage_2.yaml "$TEMP_CONFIG"

# Dùng thư viện OmegaConf (có sẵn) để sửa lại đường dẫn ngay trong file yaml
python3 -c "
import sys
from omegaconf import OmegaConf
cfg = OmegaConf.load('$TEMP_CONFIG')
cfg.test_cases = {'$IMAGE_PATH': ['$ALIGN_VID']}
OmegaConf.save(cfg, '$TEMP_CONFIG')
"

# Bước 3: Chạy AI (Đây là bước chạy nặng nhất bằng Card 4090)
echo ""
echo "🎨 [BƯỚC 3/4] AI Đang vẽ lại Video (Giai đoạn rất nặng, vui lòng chờ)..."
export PYTORCH_CUDA_ALLOC_CONF=max_split_size_mb:128
# Thiết lập max quality (-W 768 -H 768 --skip 0 --steps 30)
python test_stage_2.py --config "$TEMP_CONFIG" -W 768 -H 768 --skip 0 --steps 30 --cfg 4.0 -L "$MAX_FRAMES" -S 8 -O 1

# Bước 4: Hậu kỳ (Ghép Audio + Xuất GIF bằng FFmpeg)
echo ""
echo "🎬 [BƯỚC 4/4] Hậu kỳ: Ghép âm thanh mp4 & Xuất ảnh động GIF..."
# MusePose sinh ra vô số video ở output/video-YYYYMMDD, ta nhặt cái mới chạy xong nhất
LATEST_VID=$(ls -t ./output/video-*/${IMG_NAME}_${VID_NAME}_*.mp4 2>/dev/null | head -n 1)

if [ -f "$LATEST_VID" ]; then
    FINAL_MP4="${LATEST_VID%.mp4}_FINAL-audio.mp4"
    FINAL_GIF="${LATEST_VID%.mp4}_FINAL-anim.gif"
    
    # Lệnh Mux (trộn) video im lặng AI sinh ra + âm thanh gốc (map a:0) -> Xuất MP4 có tiếng
    ffmpeg -i "$LATEST_VID" -i "$VIDEO_PATH" -c:v copy -map 0:v:0 -map 1:a:0 -c:a aac -shortest "$FINAL_MP4" -y -loglevel error
    
    # Lệnh Convert video MP4 -> GIF (Giảm xuống 512px, 15fps để tránh nặng máy)
    ffmpeg -i "$FINAL_MP4" -vf "fps=15,scale=512:-1:flags=lanczos,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse" -loop 0 "$FINAL_GIF" -y -loglevel error
    
    echo "=========================================================================="
    echo "✅ XONG! PIPELINE HOÀN TẤT THÀNH CÔNG:"
    echo "🎥 Video có tiếng : $FINAL_MP4"
    echo "🖼️ Ảnh động GIF   : $FINAL_GIF"
    echo ""
    echo "💡 MẸO GƯƠNG MẶT: Nếu mặt nhân vật chưa giống ảnh gốc 100%, hãy nhúng video"
    echo "kết quả MP4 này vào công cụ [FaceFusion] để Swap dập mặt siêu nét 4K nhé!"
    echo "=========================================================================="
else
    echo "❌ LỖI: Nhặt file kết quả thất bại, AI có thể đã văng giữa chừng hoặc lỗi VRAM."
fi
