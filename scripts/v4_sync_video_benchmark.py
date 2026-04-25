#!/usr/bin/env python3
"""Post-run helpers for v4 sync-video outputs.

This script validates rendered MP4s using cv2 + optional Pillow/Matplotlib and
compares detected cursor bars against exported v4 metadata when available.
"""

import argparse
import csv
import json
import os
import statistics
import subprocess
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Tuple

# In this environment, force matplotlib to a non-interactive backend immediately
# so any future imports use headless rendering and do not initialize AppKit.
os.environ.setdefault("MPLBACKEND", "Agg")
_mpl_config = Path(os.environ.get("TMPDIR", "/tmp")) / "v4_sync_video_matplotlib"
os.environ.setdefault("MPLCONFIGDIR", str(_mpl_config))
_mpl_config.mkdir(parents=True, exist_ok=True)
try:
  import matplotlib  # type: ignore
  matplotlib.use(os.environ.get("MPLBACKEND", "Agg"), force=True)
  from matplotlib import pyplot as plt  # type: ignore
except Exception as exc:
  matplotlib = None
  plt = None
  _MATPLOTLIB_IMPORT_ERROR = exc
else:
  _MATPLOTLIB_IMPORT_ERROR = None

import cv2  # type: ignore
from PIL import Image, ImageDraw
import numpy as np


def parse_args() -> argparse.Namespace:
  parser = argparse.ArgumentParser(description=__doc__)
  parser.add_argument("video", type=Path, help="Path to a v4 sync-test mp4 output.")
  parser.add_argument(
    "--sample-frames",
    type=int,
    default=10,
    help="Number of evenly spaced frames to sample for the quick check.",
  )
  parser.add_argument(
    "--bar-min-width",
    type=int,
    default=1,
    help="Minimum bar width in px when classifying candidate red cursor components.",
  )
  parser.add_argument(
    "--bar-max-width",
    type=int,
    default=6,
    help="Maximum bar width in px when classifying candidate red cursor components.",
  )
  parser.add_argument(
    "--bar-min-height-frac",
    type=float,
    default=0.04,
    help="Minimum red component height as a fraction of frame height.",
  )
  parser.add_argument(
    "--red-threshold-r",
    type=int,
    default=190,
    help="Minimum red channel value to count a pixel as red.",
  )
  parser.add_argument(
    "--red-threshold-gb",
    type=int,
    default=80,
    help="Maximum green/blue value to count a pixel as red.",
  )
  parser.add_argument(
    "--meta",
    type=Path,
    default=None,
    help="Optional path to the *_sync_meta.json file exported by v4.",
  )
  parser.add_argument(
    "--plot",
    type=Path,
    default=None,
    help="Optional matplotlib PNG output for decoded-frame cursors vs frame index.",
  )
  parser.add_argument(
    "--preview-output",
    type=Path,
    default=None,
    help="Optional JPEG/PNG contact-sheet preview of sampled frames.",
  )
  parser.add_argument(
    "--preview-band-overlay",
    dest="preview_band_overlay",
    action="store_true",
    help="Annotate detections on the preview sheet.",
  )
  parser.add_argument(
    "--no-preview-band-overlay",
    dest="preview_band_overlay",
    action="store_false",
    help="Disable preview annotations.",
  )
  parser.set_defaults(preview_band_overlay=True)
  parser.add_argument(
    "--json",
    type=Path,
    default=None,
    help="Optional JSON summary output path.",
  )
  parser.add_argument(
    "--csv",
    type=Path,
    default=None,
    help="Optional per-frame cursor CSV output path.",
  )
  parser.add_argument(
    "--min-bars",
    type=int,
    default=3,
    help="Expected minimum number of cursor bars visible per sampled frame.",
  )
  parser.add_argument(
    "--center-tol-px",
    type=float,
    default=4.0,
    help="Maximum acceptable metadata-vs-detected center error in pixels.",
  )
  parser.add_argument(
    "--meta-formula-tol-px",
    type=float,
    default=0.1,
    help="Maximum acceptable layout-formula vs metadata-center error in pixels.",
  )
  parser.add_argument(
    "--progress",
    action="store_true",
    help="Print per-frame decode/detect progress to the terminal.",
  )
  return parser.parse_args()


@dataclass
class VideoProbe:
  width: int
  height: int
  duration_sec: float
  frame_count: int
  fps: float
  format_name: str
  codec: str


def ensure_matplotlib_cache() -> None:
  # In restricted/non-interactive environments, force a headless backend and
  # keep cache writes in a writable temp directory.
  os.environ.setdefault("MPLBACKEND", "Agg")
  path = Path(os.environ.get("MPLCONFIGDIR", str(_mpl_config)))
  try:
    path.mkdir(parents=True, exist_ok=True)
    return
  except Exception:
    # In locked-down sandboxes, fall back to a guaranteed writable temp path.
    fallback = Path(tempfile.gettempdir()) / "v4_sync_video_matplotlib"
    fallback.mkdir(parents=True, exist_ok=True)
    os.environ["MPLCONFIGDIR"] = str(fallback)
    return


def ffprobe_video(video_path: Path) -> VideoProbe:
  cmd = [
    "ffprobe",
    "-v",
    "error",
    "-print_format",
    "json",
    "-show_streams",
    "-show_format",
    str(video_path),
  ]
  proc = subprocess.run(cmd, check=True, text=True, capture_output=True)
  payload = json.loads(proc.stdout)
  streams = payload.get("streams", [])
  video_streams = [s for s in streams if s.get("codec_type") == "video"]
  if not video_streams:
    raise RuntimeError(f"No video stream found in {video_path}")
  stream = video_streams[0]

  fps_num = 1.0
  fps_expr = stream.get("r_frame_rate", "0/1")
  try:
    num, den = fps_expr.split("/")
    fps_num = float(num) / max(float(den), 1.0)
  except Exception:
    avg_fps_expr = stream.get("avg_frame_rate", "0/1")
    num, den = avg_fps_expr.split("/") if "/" in avg_fps_expr else (avg_fps_expr, "1")
    fps_num = float(num) / max(float(den), 1.0)

  duration = float(payload.get("format", {}).get("duration", 0.0) or 0.0)
  frame_count = int(stream.get("nb_frames", 0) or 0)
  if frame_count <= 0 and duration > 0 and fps_num > 0:
    frame_count = int(round(duration * fps_num))

  return VideoProbe(
    width=int(stream.get("width", 0) or 0),
    height=int(stream.get("height", 0) or 0),
    duration_sec=duration,
    frame_count=frame_count,
    fps=fps_num,
    format_name=str(payload.get("format", {}).get("format_name", "unknown")),
    codec=str(stream.get("codec_name", "unknown")),
  )


def discover_meta(video_path: Path, explicit: Optional[Path]) -> Optional[Path]:
  if explicit is not None:
    explicit = explicit.expanduser()
    if explicit.is_file():
      return explicit
    raise FileNotFoundError(f"Metadata file not found: {explicit}")
  candidates = [
    video_path.with_name(video_path.name + "_sync_meta.json"),
    Path(str(video_path) + "_sync_meta.json"),
  ]
  for candidate in candidates:
    if candidate.is_file():
      return candidate
  return None


def load_meta(meta_path: Optional[Path]) -> Dict:
  if meta_path is None:
    return {}
  try:
    with meta_path.open("r", encoding="utf-8") as fp:
      data = json.load(fp)
  except json.JSONDecodeError as exc:
    raise RuntimeError(f"Malformed v4 metadata JSON: {meta_path}") from exc
  return data


def choose_frame_indices(total: int, target: int) -> List[int]:
  target = max(1, int(target))
  if total <= 0:
    return list(range(target))
  if target >= total:
    return list(range(total))
  if total == 1:
    return [0]
  return sorted(set(np.linspace(0, total - 1, num=target).astype(int).tolist()))


def merge_x(values: List[float], tol: float = 3.0) -> List[float]:
  if not values:
    return []
  values = sorted(values)
  merged = [values[0]]
  for x in values[1:]:
    if abs(x - merged[-1]) > tol:
      merged.append(x)
    else:
      merged[-1] = (merged[-1] + x) / 2.0
  return merged


def detect_cursor_columns(
  frame_rgb: np.ndarray,
  bar_min_width: int,
  bar_max_width: int,
  bar_min_height_frac: float,
  r_thresh: int,
  gb_thresh: int,
  band_defs: Optional[Dict[str, Dict[str, List[float]]]] = None,
  expected_centers: Optional[Dict[str, Optional[float]]] = None,
) -> Dict:
  h, w, _ = frame_rgb.shape
  if h == 0 or w == 0:
    return {"all": [], "bands": {}}

  # Cursors are only in bottom panel.
  if band_defs:
    roi_start = 0
  else:
    roi_start = max(0, int(h * 0.55))
  roi = frame_rgb[roi_start:, :, :]
  if roi.size == 0:
    return {"all": [], "bands": {}}

  # Red mask robust to slight interpolation and encoding shifts.
  rgb = roi.astype(np.uint8)
  hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
  hch = hsv[:, :, 0].astype(np.int16)
  sch = hsv[:, :, 1].astype(np.int16)
  vch = hsv[:, :, 2].astype(np.int16)
  hue_mask = (hch < 12) | (hch > 168)
  sat_mask = sch > 40
  val_mask = vch > 50
  strict_rgb = (rgb[:, :, 0] >= r_thresh) & (rgb[:, :, 1] <= gb_thresh) & (rgb[:, :, 2] <= gb_thresh)
  mask = ((hue_mask & sat_mask & val_mask) | strict_rgb).astype(np.uint8) * 255
  if not mask.any():
    return {"all": [], "bands": {}}

  kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (1, 3))
  mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, kernel, iterations=1)
  mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, kernel, iterations=1)
  if not np.any(mask):
    return {"all": [], "bands": {}}

  num_labels, labels, stats, centroids = cv2.connectedComponentsWithStats(mask, connectivity=8)
  min_h = max(2, int(h * bar_min_height_frac))
  min_area = max(80, bar_min_width * min_h)
  raw_components = []
  for i in range(1, num_labels):
    x = int(stats[i, cv2.CC_STAT_LEFT])
    y = int(stats[i, cv2.CC_STAT_TOP])
    ww = int(stats[i, cv2.CC_STAT_WIDTH])
    hh = int(stats[i, cv2.CC_STAT_HEIGHT])
    area = int(stats[i, cv2.CC_STAT_AREA])
    if area < min_area:
      continue
    if ww < bar_min_width or ww > bar_max_width:
      continue
    if hh < min_h:
      continue
    # Very fat reds are usually UI artifacts; cursor bars are very tall and narrow.
    if ww / max(hh, 1) > 0.35:
      continue
    cx = float(centroids[i, 0])
    cy = float(centroids[i, 1]) + roi_start
    raw_components.append((cx, cy, x, y + roi_start, ww, hh))

  if not raw_components:
    return {"all": [], "bands": {}}

  # Keep cross-band components distinct even when their x positions match.
  # The clip and short-window cursors are intentionally aligned in x, but they
  # are still two visible bars in different y bands.
  all_x = [float(c[0]) for c in raw_components]

  band_names = ["clip", "short", "long"]
  if band_defs:
    band_names = list(band_defs.keys())
  if not band_names:
    band_names = ["clip", "short", "long"]
  if not band_defs:
    # Fallback split the bottom ROI into thirds.
    edges = np.linspace(roi_start, h, len(band_names) + 1)
    band_defs = {
      band_names[ii]: {
        "y_px": [float(edges[ii]), float(edges[ii + 1])]
      }
      for ii in range(len(band_names))
    }

  band_hits: Dict[str, List[float]] = {name: [] for name in band_defs}
  for cx, cy, x, y0, ww, hh in raw_components:
    placed = False
    for name in band_defs:
      y_lo, y_hi = band_defs[name].get("y_px", [roi_start, h])
      if y_lo <= cy <= y_hi:
        band_hits[name].append(cx)
        placed = True
        break
    if not placed:
      # Unclassified components can be dropped unless all bands empty.
      pass

  for name in sorted(band_hits):
    band_hits[name] = merge_x(band_hits[name], tol=2.5)

  if expected_centers:
    for name in band_defs:
      if band_hits.get(name):
        continue
      exp_x = expected_centers.get(name)
      if exp_x is None or not np.isfinite(exp_x):
        continue
      y_lo, y_hi = band_defs[name].get("y_px", [roi_start, h])
      y0 = max(0, int(round(float(y_lo) - roi_start)))
      y1 = min(mask.shape[0] - 1, int(round(float(y_hi) - roi_start)))
      if y1 < y0:
        continue
      band_mask = mask[y0:y1 + 1, :]
      if band_mask.size == 0:
        continue
      col_counts = (band_mask > 0).sum(axis=0)
      search_radius = max(6, int(2 * max(bar_min_width, bar_max_width)))
      x0 = max(0, int(round(float(exp_x))) - search_radius)
      x1 = min(mask.shape[1] - 1, int(round(float(exp_x))) + search_radius)
      if x1 < x0:
        continue
      search_counts = col_counts[x0:x1 + 1]
      if search_counts.size == 0:
        continue
      best_rel = int(np.argmax(search_counts))
      best_count = int(search_counts[best_rel])
      min_count = max(2, int(round(0.25 * band_mask.shape[0])))
      if best_count >= min_count:
        band_hits[name] = [float(x0 + best_rel)]
  return {"all": all_x, "bands": band_hits}


def sample_frames(
  video_path: Path,
  sample_frames: int,
  probe_fps: Optional[float] = None,
  progress: bool = False,
) -> Tuple[List[np.ndarray], List[int], Dict]:
  probe_start = time.perf_counter()
  cap = cv2.VideoCapture(str(video_path))
  if not cap.isOpened():
    raise RuntimeError(f"Could not open {video_path} with OpenCV")

  total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
  idxs = choose_frame_indices(total, sample_frames)
  if probe_fps and probe_fps > 0:
    probe_fps = float(probe_fps)
  read_times = []
  timestamps_ms = []
  frames: List[np.ndarray] = []
  grabbed: List[int] = []
  for ii, idx in enumerate(idxs):
    if progress:
      print(f"decode frame {ii + 1}/{len(idxs)} -> source idx {int(idx)}")
    t0 = time.perf_counter()
    ok = cap.set(cv2.CAP_PROP_POS_FRAMES, int(idx))
    if not ok:
      while cap.get(cv2.CAP_PROP_POS_FRAMES) < idx and cap.grab():
        pass
    ok, frame = cap.read()
    read_ms = (time.perf_counter() - t0) * 1000.0
    read_times.append(read_ms / 1000.0)
    if ok and frame is not None:
      frames.append(cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))
      grabbed.append(idx)
      # CAP_PROP_POS_MSEC refers to the captured timestamp for the returned frame.
      timestamps_ms.append(float(cap.get(cv2.CAP_PROP_POS_MSEC)))
  cap.release()

  wall_time = time.perf_counter() - probe_start
  sample_step = 1.0 / probe_fps if probe_fps and probe_fps > 0 else None
  sample_timing = [
    idx * sample_step if sample_step is not None else None for idx in grabbed
  ]
  for ii in range(len(grabbed)):
    if not np.isfinite(timestamps_ms[ii]) or timestamps_ms[ii] < 0:
      if sample_timing[ii] is not None:
        timestamps_ms[ii] = float(sample_timing[ii]) * 1000.0

  stats = {
    "requested_frames": sample_frames,
    "attempted_frames": len(idxs),
    "grabbed_frames": len(grabbed),
    "capture_wall_sec": wall_time,
    "read_times_sec": read_times,
    "timestamps_ms": timestamps_ms,
    "sample_indices": grabbed,
    "sample_timestamps_ms": timestamps_ms,
  }
  return frames, grabbed, stats


def clamp01(value: float) -> float:
  return min(max(float(value), 0.0), 1.0)


def scaled_band_geometry(meta: Dict, band_name: str) -> Dict:
  layout = meta.get("layout", {})
  if isinstance(layout, dict):
    scaled = layout.get("band_geometry_scaled", {})
    if isinstance(scaled, dict):
      geom = scaled.get(band_name, {})
      if isinstance(geom, dict):
        return geom
  bars = meta.get("bars", {})
  if isinstance(bars, dict):
    spec = bars.get(band_name, {})
    if isinstance(spec, dict):
      geom = spec.get("geometry", {})
      if isinstance(geom, dict):
        return geom
  return {}


def expected_track_from_layout(meta: Dict, sample_indices: List[int]) -> Dict[str, Dict[str, List[Optional[float]]]]:
  expected: Dict[str, Dict[str, List[Optional[float]]]] = {}
  layout = meta.get("layout", {})
  frame_t_rel = meta.get("frame_t_rel_sec", [])
  if not isinstance(layout, dict) or not isinstance(frame_t_rel, list):
    return expected

  try:
    short_t0 = float(layout.get("short_t0"))
    short_t1 = float(layout.get("short_t1"))
    long_t0 = float(layout.get("long_t0"))
    long_t1 = float(layout.get("long_t1"))
  except Exception:
    return expected

  for band_name in ("clip", "short", "long"):
    geom = scaled_band_geometry(meta, band_name)
    try:
      x_left = float(geom.get("x_left_px"))
      x_right = float(geom.get("x_right_px"))
    except Exception:
      continue
    if not np.isfinite(x_left) or not np.isfinite(x_right):
      continue

    track_t0 = short_t0
    track_t1 = short_t1
    if band_name == "long":
      track_t0 = long_t0
      track_t1 = long_t1
    denom = max(float(track_t1 - track_t0), 1e-12)

    expected_vals: List[Optional[float]] = []
    track_times: List[Optional[float]] = []
    for idx in sample_indices:
      if 0 <= idx < len(frame_t_rel):
        t_rel = float(frame_t_rel[idx])
        playback_track_t = float(short_t0 + t_rel)
        frac = clamp01((playback_track_t - track_t0) / denom)
        expected_vals.append(float(x_left + (x_right - x_left) * frac))
        track_times.append(playback_track_t)
      else:
        expected_vals.append(None)
        track_times.append(None)

    expected[band_name] = {
      "frames": [int(idx) for idx in sample_indices],
      "values": expected_vals,
      "track_time_sec": track_times,
      "source": "layout_formula",
    }
  return expected


def validate_layout_formula_vs_metadata(meta: Dict) -> Dict[str, Dict[str, Optional[float]]]:
  bars = meta.get("bars", {})
  frame_t_rel = meta.get("frame_t_rel_sec", [])
  out: Dict[str, Dict[str, Optional[float]]] = {}
  if not isinstance(bars, dict) or not isinstance(frame_t_rel, list) or not frame_t_rel:
    return out

  expected_full = expected_track_from_layout(meta, list(range(len(frame_t_rel))))
  for band_name, spec in expected_full.items():
    bar_spec = bars.get(band_name, {})
    if not isinstance(bar_spec, dict):
      continue
    x_series = bar_spec.get("x_center_px")
    if not isinstance(x_series, list):
      x_series = bar_spec.get("x_px")
    if not isinstance(x_series, list):
      continue

    deltas = []
    for exp_x, obs_x in zip(spec.get("values", []), x_series):
      if exp_x is None:
        continue
      try:
        deltas.append(abs(float(obs_x) - float(exp_x)))
      except Exception:
        continue

    out[band_name] = {
      "samples": len(deltas),
      "median_abs_px": float(statistics.median(deltas)) if deltas else None,
      "max_abs_px": float(max(deltas)) if deltas else None,
      "source": "layout_formula_vs_metadata",
    }
  return out


def expected_band_windows(
  meta: Dict,
  frame_height: Optional[float] = None,
) -> Dict[str, Dict[str, List[float]]]:
  out: Dict[str, Dict[str, List[float]]] = {}
  bars = meta.get("bars", {})
  if not isinstance(bars, dict):
    return out

  layout = meta.get("layout", {})
  img_h = float(layout.get("image_height", 0) or 0)
  scale_y = float(layout.get("scale_y", 1.0) or 1.0)
  panel_h = img_h * scale_y
  top_offset = 0.0
  if frame_height is not None and panel_h > 0:
    top_offset = float(frame_height) - panel_h
    if not np.isfinite(top_offset) or top_offset < 0:
      top_offset = 0.0

  for name in bars:
    spec = bars[name]
    geometry = spec.get("geometry", {})
    y_px = geometry.get("y_top_px"), geometry.get("y_bottom_px")
    if not all(isinstance(v, (int, float)) for v in y_px):
      y_px = spec.get("y_px")
    if isinstance(y_px, list) and len(y_px) >= 2:
      y_lo = float(y_px[0]) + top_offset
      y_hi = float(y_px[1]) + top_offset
      out[name] = {"y_px": [y_lo, y_hi]}
    elif isinstance(y_px, tuple) and len(y_px) >= 2:
      y_lo = float(y_px[0]) + top_offset
      y_hi = float(y_px[1]) + top_offset
      out[name] = {"y_px": [y_lo, y_hi]}
  return out


def analyze_cursor_motion(
  frame_records: List[Tuple[int, Dict]],
  min_bars: int,
  expected_by_band: Optional[Dict[str, Dict[str, List[Optional[float]]]]] = None,
) -> Dict:
  if not frame_records:
    return {
      "detected": False,
      "frames_with_bars": 0,
      "median_bars_per_frame": 0.0,
      "max_bars_per_frame": 0,
      "cursor_x_mins": [],
      "cursor_x_maxs": [],
      "cursor_x_spans": [],
      "cursor_motion_px": [],
      "frames": [],
      "bands": {},
      "expected": {},
    }

  bars_per_frame = [len(r["all"]) for _, r in frame_records]
  frames_with_bars = sum(1 for p in bars_per_frame if p > 0)
  max_bars = int(max(bars_per_frame))
  if frames_with_bars == 0:
    return {
      "detected": False,
      "frames_with_bars": 0,
      "median_bars_per_frame": float(statistics.median(bars_per_frame)),
      "max_bars_per_frame": max_bars,
      "cursor_x_mins": [],
      "cursor_x_maxs": [],
      "cursor_x_spans": [],
      "cursor_motion_px": [],
      "frames": [],
      "bands": {},
      "expected": {},
    }

  frame_ids = [idx for idx, rec in frame_records if rec["all"]]
  all_matrix = np.array([rec["all"] for _, rec in frame_records if rec["all"]], dtype=object)
  all_samples = [rec["all"] for _, rec in frame_records if rec["all"]]
  cursor_x_mins = [min(x) for x in all_samples]
  cursor_x_maxs = [max(x) for x in all_samples]
  cursor_spans = [mx - mn for mn, mx in zip(cursor_x_mins, cursor_x_maxs)]

  band_names = set()
  for _, rec in frame_records:
    band_names.update(rec["bands"].keys())
  if expected_by_band:
    band_names.update(expected_by_band.keys())
  band_names = sorted(band_names)

  band_payload: Dict[str, Dict] = {}
  expected_payload: Dict[str, Dict] = {}
  for band in band_names:
    band_rows: List[float] = []
    frames_seen: List[int] = []
    med_rows: List[float] = []
    for idx, rec in frame_records:
      rows = rec["bands"].get(band, [])
      if rows:
        med_rows.append(float(np.median(rows)))
        frames_seen.append(idx)
      else:
        med_rows.append(float("nan"))
        frames_seen.append(idx)
      band_rows.extend(rows)

    if band_rows:
      band_min = float(np.min(band_rows))
      band_max = float(np.max(band_rows))
      band_motion = float(band_max - band_min)
    else:
      band_min = 0.0
      band_max = 0.0
      band_motion = 0.0

    expected_spec = expected_by_band.get(band, {}) if expected_by_band else {}
    expected_vals = expected_spec.get("values", []) if isinstance(expected_spec, dict) else []
    if expected_vals:
      deltas = []
      for sample_idx, sampled_x in enumerate(med_rows):
        if 0 <= sample_idx < len(expected_vals):
          exp_x = expected_vals[sample_idx]
          if exp_x is not None and np.isfinite(sampled_x):
            deltas.append(abs(sampled_x - float(exp_x)))
      if deltas:
        expected_payload[band] = {
          "samples": deltas,
          "median_abs_px": float(statistics.median(deltas)),
          "max_abs_px": float(max(deltas)),
        }
      else:
        expected_payload[band] = {
          "samples": [],
          "median_abs_px": None,
          "max_abs_px": None,
        }

    band_payload[band] = {
      "rows": [float(x) if np.isfinite(x) else None for x in med_rows],
      "frames": frames_seen,
      "count_frames": int(sum(1 for v in med_rows if np.isfinite(v))),
      "count_min": 0,
      "count_max": int(max(0, (len(band_rows) if band_rows else 0))),
      "x_min": band_min,
      "x_max": band_max,
      "x_motion_px": band_motion,
    }

  present_min = min((len(rec["all"]) for _, rec in frame_records), default=0)
  meets_min_bars = max_bars >= min_bars
  detected = frames_with_bars > 0
  return {
    "detected": detected,
    "frames_with_bars": frames_with_bars,
    "median_bars_per_frame": float(statistics.median(bars_per_frame)),
    "max_bars_per_frame": max_bars,
    "cursor_x_mins": cursor_x_mins,
    "cursor_x_maxs": cursor_x_maxs,
    "cursor_x_spans": cursor_spans,
    "cursor_motion_px": cursor_spans,
    "frames": frame_ids,
    "motion_max_px": float(max(cursor_spans)),
    "bands": band_payload,
    "expected": expected_payload,
    "required_bars_present": present_min >= min_bars,
    "meets_min_bars": meets_min_bars,
  }


def build_preview_sheet(frames: List[np.ndarray], out_path: Path, detections: List[Tuple[int, Dict]], annotate: bool) -> None:
  if not frames:
    return
  thumbs = []
  target_w = 220
  for (rgb, (frame_idx, det)) in zip(frames, detections):
    img = Image.fromarray(rgb)
    ratio = target_w / float(img.width)
    thumb_h = max(1, int(img.height * ratio))
    resized = img.resize((target_w, thumb_h))
    if annotate:
      draw = ImageDraw.Draw(resized)
      y = 2
      x = 2
      label = f"frame={frame_idx} bars={len(det['all'])}"
      draw.rectangle((x, y, x + 170, y + 20), fill=(0, 0, 0, 180))
      draw.text((x + 3, y + 4), label, fill=(255, 255, 255))
    thumbs.append(resized)
  if not thumbs:
    return
  width = thumbs[0].width
  height = sum(t.height for t in thumbs)
  canvas = Image.new("RGB", (width, height), color=(20, 20, 20))
  y = 0
  for t in thumbs:
    canvas.paste(t, (0, y))
    y += t.height
  canvas.save(out_path)


def write_csv_report(path: Path, frame_records: List[Tuple[int, Dict]], sample_msec: List[float], cursor: Dict) -> None:
  rows = []
  band_names = sorted(cursor.get("bands", {}).keys())
  for (frame_idx, det), ts in zip(frame_records, sample_msec):
    row = {
      "frame_idx": frame_idx,
      "timestamp_ms": ts,
      "all_bars": len(det["all"]),
      "all_bars_median_x": float(np.median(det["all"])) if det["all"] else None,
    }
    for band in band_names:
      vals = det["bands"].get(band, [])
      row[f"{band}_bars"] = len(vals)
      row[f"{band}_median_x"] = float(np.median(vals)) if vals else None
    rows.append(row)
  with path.open("w", newline="", encoding="utf-8") as fp:
    writer = csv.DictWriter(fp, fieldnames=rows[0].keys() if rows else [])
    if rows:
      writer.writeheader()
      writer.writerows(rows)


def plot_motion(cursor: Dict, video: Path, out_path: Path) -> None:
  if plt is None or _MATPLOTLIB_IMPORT_ERROR is not None:
    raise RuntimeError(
      "Matplotlib is not available in the current environment. "
      "Install matplotlib or rerun without --plot."
    )

  if not cursor.get("bands"):
    return
  fig = plt.figure(figsize=(10, 5))
  for band, payload in cursor["bands"].items():
    rows = [x for x in payload.get("rows", []) if x is not None]
    if not rows:
      continue
    x0 = np.arange(len(payload["frames"]))
    y = np.array(payload["rows"], dtype=float)
    finite = np.isfinite(y)
    plt.plot(x0[finite], y[finite], label=f"{band} median x")
    if np.any(finite):
      for idx, xx in zip(x0[finite], y[finite]):
        plt.scatter([idx], [xx], s=6)
  plt.title(f"{video.name} cursor x-band medians")
  plt.xlabel("sample index")
  plt.ylabel("pixel x")
  plt.grid(alpha=0.35)
  plt.tight_layout()
  plt.legend(loc="best")
  out_path.parent.mkdir(parents=True, exist_ok=True)
  plt.savefig(out_path, dpi=140)
  plt.close(fig)


def main() -> None:
  args = parse_args()
  video_path = args.video.expanduser().resolve()
  if not video_path.exists():
    raise FileNotFoundError(f"video not found: {video_path}")
  if args.sample_frames < 1:
    raise ValueError("--sample-frames must be >= 1")
  if args.bar_min_width < 1:
    raise ValueError("--bar-min-width must be >= 1")
  if args.bar_max_width < args.bar_min_width:
    raise ValueError("--bar-max-width must be >= --bar-min-width")
  ensure_matplotlib_cache()

  probe = ffprobe_video(video_path)
  frames, grabbed_frames, sample_stats = sample_frames(
    video_path, args.sample_frames, probe.fps, progress=args.progress
  )
  if not frames:
    raise RuntimeError(f"No frames could be read from {video_path}")

  meta_path = discover_meta(video_path, args.meta.expanduser() if args.meta else None)
  meta = load_meta(meta_path)
  if meta_path and isinstance(meta, dict):
    print(f"loaded metadata: {meta_path}")

  expected_by_band = {}
  band_windows = {}
  if meta:
    expected_by_band = expected_track_from_layout(meta, grabbed_frames)
    band_windows = expected_band_windows(meta, frame_height=float(probe.height))
    if band_windows:
      print(f"validated bands from metadata layout: {', '.join(sorted(band_windows))}")

  start = time.perf_counter()
  frame_records: List[Tuple[int, Dict]] = []
  for ii, (idx, frame) in enumerate(zip(grabbed_frames, frames)):
    if args.progress:
      print(f"detect frame {ii + 1}/{len(grabbed_frames)} idx={idx}")
    expected_centers = None
    if expected_by_band:
      expected_centers = {}
      for band_name, spec in expected_by_band.items():
        vals = spec.get("values", []) if isinstance(spec, dict) else []
        expected_centers[band_name] = vals[ii] if ii < len(vals) else None
    det = detect_cursor_columns(
      frame,
      bar_min_width=max(1, int(args.bar_min_width)),
      bar_max_width=max(args.bar_min_width, int(args.bar_max_width)),
      bar_min_height_frac=max(0.0, min(1.0, args.bar_min_height_frac)),
      r_thresh=max(0, min(255, int(args.red_threshold_r))),
      gb_thresh=max(0, min(255, int(args.red_threshold_gb))),
      band_defs=band_windows if band_windows else None,
      expected_centers=expected_centers,
    )
    frame_records.append((idx, det))
  detect_ms = (time.perf_counter() - start) * 1000.0

  cursor = analyze_cursor_motion(frame_records, min_bars=args.min_bars, expected_by_band=expected_by_band)
  decode_samples_ms = [round(v * 1000.0, 6) for v in sample_stats["read_times_sec"]]
  decode_median_ms = statistics.median(sample_stats["read_times_sec"]) * 1000.0 if sample_stats["read_times_sec"] else 0.0
  detected_frames = cursor.get("frames_with_bars", 0)
  expected_failures = []
  formula_failures = []
  metadata_bands_ok = False
  meta_formula = validate_layout_formula_vs_metadata(meta) if meta else {}
  meta_formula_ok = False
  if cursor.get("expected"):
    for band_name, band_stats in cursor["expected"].items():
      max_abs_px = band_stats.get("max_abs_px")
      if max_abs_px is not None and float(max_abs_px) > float(args.center_tol_px):
        expected_failures.append((band_name, float(max_abs_px)))
    if expected_by_band:
      metadata_bands_ok = all(
        band_name in cursor["expected"]
        and cursor["expected"][band_name].get("max_abs_px") is not None
        and float(cursor["expected"][band_name]["max_abs_px"]) <= float(args.center_tol_px)
        for band_name in expected_by_band.keys()
      )
  if meta_formula:
    for band_name, band_stats in meta_formula.items():
      max_abs_px = band_stats.get("max_abs_px")
      if max_abs_px is not None and float(max_abs_px) > float(args.meta_formula_tol_px):
        formula_failures.append((band_name, float(max_abs_px)))
    meta_formula_ok = all(
      band_stats.get("max_abs_px") is not None
      and float(band_stats["max_abs_px"]) <= float(args.meta_formula_tol_px)
      for band_stats in meta_formula.values()
    )
  if expected_by_band:
    cursor_ok = metadata_bands_ok and meta_formula_ok and not expected_failures and not formula_failures
  else:
    cursor_ok = bool(cursor["detected"]) and bool(cursor.get("meets_min_bars", False))
    if cursor.get("max_bars_per_frame"):
      cursor_ok = cursor_ok and cursor["max_bars_per_frame"] >= args.min_bars
  status = "PASS" if cursor_ok else ("FAIL" if expected_failures or formula_failures or meta_path else "CHECK")

  report = {
    "video": str(video_path),
    "meta_path": str(meta_path) if meta_path else None,
    "probe": {
      "width": probe.width,
      "height": probe.height,
      "duration_sec": probe.duration_sec,
      "fps": probe.fps,
      "frame_count": probe.frame_count,
      "format": probe.format_name,
      "codec": probe.codec,
    },
    "decode": {
      "grabbed_frames": sample_stats["grabbed_frames"],
      "requested_frames": sample_stats["requested_frames"],
      "attempted_frames": sample_stats["attempted_frames"],
      "capture_wall_sec": sample_stats["capture_wall_sec"],
      "sample_read_times_ms": decode_samples_ms,
      "sample_read_median_ms": decode_median_ms,
      "samples_per_sec": sample_stats["grabbed_frames"] / max(1e-9, sample_stats["capture_wall_sec"]),
      "sample_timestamps_ms": sample_stats["sample_timestamps_ms"],
    },
    "cursor": cursor,
    "detection": {
      "detect_wall_ms": detect_ms,
      "min_bars_expected": args.min_bars,
      "center_tol_px": args.center_tol_px,
      "metadata_bands_ok": metadata_bands_ok,
      "meta_formula_tol_px": args.meta_formula_tol_px,
      "meta_formula_ok": meta_formula_ok,
      "status": status,
    },
    "meta_formula": meta_formula,
  }

  print(f"video={video_path}")
  print(
    f"duration={probe.duration_sec:.3f}s size={probe.width}x{probe.height} "
    f"fps={probe.fps:.3f} frames={probe.frame_count}"
  )
  print(
    f"sample decode: grabbed {sample_stats['grabbed_frames']} / {sample_stats['requested_frames']} "
    f"frames, median {decode_median_ms:.3f} ms/frame"
  )
  if cursor["detected"]:
    print(
      f"cursor: detected in {detected_frames}/{len(frame_records)} sampled positions, "
      f"max bars={cursor['max_bars_per_frame']}, motion_px_max={cursor.get('motion_max_px', 0.0):.2f}, "
      f"detect={detect_ms:.1f} ms"
    )
    if not cursor.get("meets_min_bars", False):
      print(
        f"  detected bars below expectation: expected {args.min_bars}, seen max {cursor['max_bars_per_frame']}"
      )
    if cursor.get("expected"):
      for band_name, band_stats in cursor["expected"].items():
        if band_stats.get("max_abs_px") is not None:
          print(
            f"  {band_name} center err: median {band_stats['median_abs_px']:.2f}px "
            f"max {band_stats['max_abs_px']:.2f}px"
          )
      for band_name, max_abs_px in expected_failures:
        print(
          f"  FAIL: {band_name} center error {max_abs_px:.2f}px exceeds tolerance "
          f"{args.center_tol_px:.2f}px"
        )
      if metadata_bands_ok:
        print("  metadata band-center validation passed across clip, short, and long tracks")
    if meta_formula:
      for band_name, band_stats in meta_formula.items():
        if band_stats.get("max_abs_px") is not None:
          print(
            f"  {band_name} layout-formula vs metadata: median {band_stats['median_abs_px']:.4f}px "
            f"max {band_stats['max_abs_px']:.4f}px"
          )
      for band_name, max_abs_px in formula_failures:
        print(
          f"  FAIL: {band_name} layout-formula mismatch {max_abs_px:.4f}px exceeds tolerance "
          f"{args.meta_formula_tol_px:.4f}px"
        )
      if meta_formula_ok:
        print("  layout-formula metadata check passed across clip, short, and long tracks")
  else:
    print("cursor: no red components detected in sampled frames")

  if args.preview_output:
    args.preview_output.parent.mkdir(parents=True, exist_ok=True)
    build_preview_sheet(frames, args.preview_output, frame_records, annotate=bool(args.preview_band_overlay))
    print(f"saved preview sheet: {args.preview_output}")

  if args.plot and cursor["cursor_x_mins"] and cursor.get("meets_min_bars", False):
    plot_motion(cursor, video_path, args.plot)
    print(f"saved cursor plot: {args.plot}")
  elif args.plot:
    print("plot requested but stable tracks were below threshold; skipping plot")

  if args.csv:
    args.csv.parent.mkdir(parents=True, exist_ok=True)
    write_csv_report(args.csv, frame_records, sample_stats["sample_timestamps_ms"], cursor)
    print(f"saved csv: {args.csv}")

  if args.json:
    args.json.parent.mkdir(parents=True, exist_ok=True)
    with args.json.open("w", encoding="utf-8") as fp:
      json.dump(report, fp, indent=2)
    print(f"saved report: {args.json}")

  print(f"report status: {report['detection']['status']}")


if __name__ == "__main__":
  main()
