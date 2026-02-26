#!/bin/bash
# Script to run full-length alignment, inference, and audio mixing

VID_PATH="./assets/videos/tiktok_video_1.mp4"
IMG_PATH="./assets/images/my_example.jpg"

# Calculate Total Frames of Video to not cap at 300
TOTAL_FRAMES=$(ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 "$VID_PATH")
echo "- The video has $TOTAL_FRAMES frames. Extracting all poses..."

# 1. Run Pose Align with maximum frames
python pose_align.py --imgfn_refer "$IMG_PATH" --vidfn "$VID_PATH" --max_frame $TOTAL_FRAMES

# 2. Run Inference with maximum frames
echo "- Running MusePose Inference with L=$TOTAL_FRAMES..."
export PYTORCH_CUDA_ALLOC_CONF=max_split_size_mb:128

# Bỏ qua --skip để giữ mượt (chạy lâu) nhưng nâng số lượng L lên hết video
python test_stage_2.py --config ./configs/test_stage_2.yaml -W 768 -H 768 --skip 0 --steps 30 --cfg 4.0 -L $TOTAL_FRAMES -S 8 -O 1

# 3. Add audio back to the newest output file
echo "- Getting the latest generated mp4 file to add audio..."
LATEST_VID=$(ls -t ./output/video-*/my_example_img_my_example_video_tiktok_video_1_*.mp4 | head -n 1)

if [ -f "$LATEST_VID" ]; then
    echo "Found output video: $LATEST_VID"
    OUT_VID="${LATEST_VID%.mp4}_with_audio.mp4"
    # Dùng FFmpeg lấy video từ AI (không tiếng), lấy audio từ video gốc (không hình) ghép lại
    ffmpeg -i "$LATEST_VID" -i "$VID_PATH" -c:v copy -map 0:v:0 -map 1:a:0 -c:a aac -shortest "$OUT_VID" -y
    echo "✅ Success! Final video WITH AUDIO is at: $OUT_VID"
else
    echo "❌ Error: Could not find the generated output video to add audio."
fi
