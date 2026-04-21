#!/bin/zsh
set -euo pipefail

ROOT="/Users/benjamin/Downloads/AnimalData"
FFMPEG="$ROOT/.video-tools/lib/python3.9/site-packages/imageio_ffmpeg/binaries/ffmpeg-macos-aarch64-v7.1"
SRC_DIR="$ROOT/RUData/KA_expt_RU/016A019B020C022D-260324-174051"
OUT_DIR="$SRC_DIR/Compression_Tests_2026-04-12"

mkdir -p "$OUT_DIR"

encode() {
  local input="$1"
  local output="$2"
  shift 2
  "$FFMPEG" -hide_banner -y -i "$input" "$@" "$output"
}

CAM1="$SRC_DIR/KA_expt_RU_016A019B020C022D-260324-174051_Cam1.avi"
CAM2="$SRC_DIR/KA_expt_RU_016A019B020C022D-260324-174051_Cam2.avi"

encode "$CAM1" "$OUT_DIR/Cam1_Test_A_H264_CRF23.mp4" \
  -an -c:v libx264 -preset fast -crf 23 -pix_fmt yuv420p -movflags +faststart

encode "$CAM1" "$OUT_DIR/Cam1_Test_B_H265_CRF28.mp4" \
  -an -c:v libx265 -preset fast -crf 28 -tag:v hvc1 -pix_fmt yuv420p -movflags +faststart

encode "$CAM1" "$OUT_DIR/Cam1_Test_C_H265_CRF28_Gray.mp4" \
  -an -vf "format=gray,format=yuv420p" -c:v libx265 -preset fast -crf 28 -tag:v hvc1 -movflags +faststart

encode "$CAM2" "$OUT_DIR/Cam2_Test_A_H264_CRF23.mp4" \
  -an -c:v libx264 -preset fast -crf 23 -pix_fmt yuv420p -movflags +faststart

encode "$CAM2" "$OUT_DIR/Cam2_Test_B_H265_CRF28.mp4" \
  -an -c:v libx265 -preset fast -crf 28 -tag:v hvc1 -pix_fmt yuv420p -movflags +faststart

encode "$CAM2" "$OUT_DIR/Cam2_Test_C_H265_CRF28_Gray.mp4" \
  -an -vf "format=gray,format=yuv420p" -c:v libx265 -preset fast -crf 28 -tag:v hvc1 -movflags +faststart

{
  printf "file,bytes\n"
  stat -f "%N,%z" "$CAM1" "$CAM2" "$OUT_DIR"/*.mp4
} > "$OUT_DIR/size_summary.csv"
