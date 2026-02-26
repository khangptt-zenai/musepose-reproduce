#!/bin/bash
# Script to run test_stage_2.py in batches
# Video has 288 frames, 24GB VRAM can do chunks of S=24 safely with O=2 without overflowing if L=288 S=24 O=2 is careful
export PYTORCH_CUDA_ALLOC_CONF=max_split_size_mb:128
python test_stage_2.py --config ./configs/test_stage_2.yaml -L 240 -S 24 -O 2
