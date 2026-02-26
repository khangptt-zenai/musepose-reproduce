#!/bin/bash
# Script to run test_stage_2.py with MAXIMUM QUALITY but within 24GB VRAM limits

# Parameters Explained:
# -W 768 -H 768 : Độ phân giải cao (Native resolution) thay vì 512, tốn nhiều VRAM hơn nhưng nét hơn.
# --skip 0      : Render đủ 24 fps (không bỏ qua khung hình), video vô cùng mượt nhưng chạy lâu gấp đôi.
# --steps 30    : Tăng số bước khử nhiễu (mặc định 20), giúp chi tiết quần áo và mặt tốt hơn.
# --cfg 4.0     : Tăng guidance scale nhẹ để tuân thủ ảnh gốc tốt hơn (mặc định 3.5).
# -S 8 -O 1     : Chia siêu nhỏ để chống tràn VRAM khi render 768x768 ở 24fps liên tục.

export PYTORCH_CUDA_ALLOC_CONF=max_split_size_mb:128

echo "Bắt đầu đo đạc thời gian và lượng VRAM tiêu thụ..."
# Liên tục ghi log lượng VRAM mỗi giây
nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits -l 1 > vram_log.txt &
NVIDIA_PID=$!

# Đo thời gian bắt đầu
START_TIME=$(date +%s)

# Chạy mô hình
python test_stage_2.py --config ./configs/test_stage_2.yaml -W 768 -H 768 --skip 0 --steps 30 --cfg 4.0 -L 300 -S 8 -O 1

# Đo thời gian kết thúc
END_TIME=$(date +%s)
ELAPSED=$((END_TIME - START_TIME))

# Dừng ghi log VRAM
kill $NVIDIA_PID 2>/dev/null

# Tính VRAM cao nhất và dọn dẹp
MAX_VRAM=$(sort -n -r vram_log.txt | head -n 1)
rm -f vram_log.txt

echo "========================================"
echo "✅ Quá trình render đã hoàn tất!"
echo "⏱ Tổng thời gian chạy: $(($ELAPSED / 60)) phút $(($ELAPSED % 60)) giây."
echo "🔥 Đỉnh điểm VRAM tiêu thụ: ${MAX_VRAM} MB"
echo "========================================"
