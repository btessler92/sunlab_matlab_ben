#!/usr/bin/env python3
"""Audit v4 sync-video axis geometry and rendered red-bar positions."""

import argparse
import json
import statistics
import sys
from pathlib import Path
from typing import Dict, List, Optional

import cv2  # type: ignore
import numpy as np
from PIL import Image, ImageDraw  # type: ignore

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
  sys.path.insert(0, str(SCRIPT_DIR))

from v4_sync_video_benchmark import (  # noqa: E402
  detect_cursor_columns,
  expected_band_windows,
  expected_track_from_layout,
  ffprobe_video,
)


def parse_args() -> argparse.Namespace:
  parser = argparse.ArgumentParser(description=__doc__)
  parser.add_argument("video", type=Path, help="Rendered v4 sync-test MP4.")
  parser.add_argument(
    "--meta",
    type=Path,
    default=None,
    help="Path to the v4 *_sync_meta.json sidecar. Defaults to <video>_sync_meta.json.",
  )
  parser.add_argument(
    "--json",
    type=Path,
    default=None,
    help="Optional JSON report output path.",
  )
  parser.add_argument(
    "--overlay-dir",
    type=Path,
    default=None,
    help="Optional directory for annotated first/middle/last frame overlays.",
  )
  parser.add_argument(
    "--center-tol-px",
    type=float,
    default=4.0,
    help="Allowed absolute rendered-bar center error in pixels.",
  )
  return parser.parse_args()


def load_meta(video: Path, explicit: Optional[Path]) -> Dict:
  path = explicit if explicit is not None else Path(str(video) + "_sync_meta.json")
  with path.open("r", encoding="utf-8") as fp:
    meta = json.load(fp)
  meta["_meta_path"] = str(path)
  return meta


def x_at_time(geom: Dict, t_sec: float, t0: float, t1: float) -> float:
  denom = max(float(t1 - t0), 1e-12)
  frac = min(max((float(t_sec) - float(t0)) / denom, 0.0), 1.0)
  return float(geom["x_left_px"]) + (float(geom["x_right_px"]) - float(geom["x_left_px"])) * frac


def geometry_table(meta: Dict, key: str) -> Dict:
  layout = meta["layout"]
  geom_set = layout[key]
  short_t0 = float(layout["short_t0"])
  short_t1 = float(layout["short_t1"])
  long_t0 = float(layout["long_t0"])
  long_t1 = float(layout["long_t1"])

  out = {}
  for band in ("clip", "short"):
    geom = geom_set[band]
    out[band] = {
      "x_left_px": float(geom["x_left_px"]),
      "x_zero_px": x_at_time(geom, 0.0, short_t0, short_t1),
      "x_right_px": float(geom["x_right_px"]),
      "width_px": float(geom["x_right_px"]) - float(geom["x_left_px"]),
      "track_t0_sec": short_t0,
      "track_t1_sec": short_t1,
      "x_at_minus_120_px": x_at_time(geom, -120.0, short_t0, short_t1),
      "x_at_plus_120_px": x_at_time(geom, 120.0, short_t0, short_t1),
    }

  geom = geom_set["long"]
  out["long"] = {
    "x_left_px": float(geom["x_left_px"]),
    "x_zero_px": x_at_time(geom, 0.0, long_t0, long_t1),
    "x_right_px": float(geom["x_right_px"]),
    "width_px": float(geom["x_right_px"]) - float(geom["x_left_px"]),
    "track_t0_sec": long_t0,
    "track_t1_sec": long_t1,
    "x_at_minus_1800_px": x_at_time(geom, -1800.0, long_t0, long_t1),
    "x_at_plus_1800_px": x_at_time(geom, 1800.0, long_t0, long_t1),
    "x_at_minus_120_px": x_at_time(geom, -120.0, long_t0, long_t1),
    "x_at_plus_120_px": x_at_time(geom, 120.0, long_t0, long_t1),
  }
  return out


def read_frame(video: Path, frame_idx: int) -> np.ndarray:
  cap = cv2.VideoCapture(str(video))
  if not cap.isOpened():
    raise RuntimeError(f"Could not open video: {video}")
  cap.set(cv2.CAP_PROP_POS_FRAMES, int(frame_idx))
  ok, frame = cap.read()
  cap.release()
  if not ok or frame is None:
    raise RuntimeError(f"Could not read frame {frame_idx} from {video}")
  return cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)


def recover_observed_x(frame: np.ndarray, y_px: List[float], expected_x: Optional[float]) -> Optional[float]:
  if expected_x is None:
    return None
  h, w, _ = frame.shape
  y0 = max(0, min(h - 1, int(round(float(y_px[0])))))
  y1 = max(0, min(h - 1, int(round(float(y_px[1])))))
  if y1 < y0:
    y0, y1 = y1, y0
  x0 = max(0, int(round(float(expected_x))) - 8)
  x1 = min(w - 1, int(round(float(expected_x))) + 8)
  if y1 <= y0 or x1 <= x0:
    return None
  band = frame[y0:y1 + 1, x0:x1 + 1, :].astype(np.int16)
  red_mask = (
    (band[:, :, 0] > 130)
    & ((band[:, :, 0] - band[:, :, 1]) > 25)
    & ((band[:, :, 0] - band[:, :, 2]) > 25)
  )
  counts = red_mask.sum(axis=0)
  if counts.size == 0:
    return None
  best = int(np.argmax(counts))
  if int(counts[best]) < max(3, int(0.08 * (y1 - y0 + 1))):
    return None
  return float(x0 + best)


def rendered_frame_checks(video: Path, meta: Dict, frame_indices: List[int], tol_px: float) -> Dict:
  probe = ffprobe_video(video)
  band_windows = expected_band_windows(meta, frame_height=float(probe.height))
  expected = expected_track_from_layout(meta, frame_indices)
  checks = []
  failures = []
  for sample_i, frame_idx in enumerate(frame_indices):
    frame = read_frame(video, frame_idx)
    expected_centers = {}
    for band, spec in expected.items():
      vals = spec.get("values", [])
      expected_centers[band] = vals[sample_i] if sample_i < len(vals) else None
    det = detect_cursor_columns(
      frame,
      bar_min_width=1,
      bar_max_width=6,
      bar_min_height_frac=0.04,
      r_thresh=190,
      gb_thresh=80,
      band_defs=band_windows,
      expected_centers=expected_centers,
    )

    band_rows = {}
    for band in ("clip", "short", "long"):
      observed = det.get("bands", {}).get(band, [])
      obs_x = float(statistics.median(observed)) if observed else None
      exp_x = expected_centers.get(band)
      if obs_x is None and band in band_windows:
        obs_x = recover_observed_x(frame, band_windows[band]["y_px"], exp_x)
      err = abs(obs_x - exp_x) if obs_x is not None and exp_x is not None else None
      band_rows[band] = {
        "expected_x_px": exp_x,
        "observed_x_px": obs_x,
        "abs_error_px": err,
      }
      if err is None or err > tol_px:
        failures.append({"frame_idx": frame_idx, "band": band, "abs_error_px": err})

    checks.append({
      "frame_idx": int(frame_idx),
      "playback_track_time_sec": float(meta["layout"]["short_t0"]) + float(meta["frame_t_rel_sec"][frame_idx]),
      "bands": band_rows,
    })
  return {"checks": checks, "failures": failures, "ok": len(failures) == 0}


def draw_overlays(video: Path, meta: Dict, checks: List[Dict], out_dir: Path) -> None:
  out_dir.mkdir(parents=True, exist_ok=True)
  colors = {
    "clip": (0, 170, 255),
    "short": (0, 210, 90),
    "long": (255, 170, 0),
  }
  for row in checks:
    frame_idx = int(row["frame_idx"])
    frame = read_frame(video, frame_idx)
    img = Image.fromarray(frame)
    draw = ImageDraw.Draw(img)
    for band, vals in row["bands"].items():
      color = colors.get(band, (255, 255, 0))
      exp_x = vals.get("expected_x_px")
      obs_x = vals.get("observed_x_px")
      if exp_x is not None:
        x = int(round(float(exp_x)))
        draw.line((x, 392, x, img.height - 1), fill=color, width=1)
        draw.text((x + 4, 396), f"{band} expected", fill=color)
      if obs_x is not None:
        x = int(round(float(obs_x)))
        draw.line((x, 392, x, img.height - 1), fill=(255, 255, 255), width=1)
    draw.rectangle((4, 4, 430, 34), fill=(0, 0, 0))
    draw.text((10, 12), f"frame {frame_idx} playback t={row['playback_track_time_sec']:.3f}s", fill=(255, 255, 255))
    img.save(out_dir / f"frame_{frame_idx:04d}_audit_overlay.png")


def fmt_px(value: Optional[float]) -> str:
  if value is None:
    return "missing"
  return f"{float(value):.2f}"


def main() -> None:
  args = parse_args()
  video = args.video.expanduser().resolve()
  meta = load_meta(video, args.meta.expanduser().resolve() if args.meta else None)
  frame_count = int(meta["frame_count"])
  frame_indices = sorted(set([0, frame_count // 2, frame_count - 1]))

  source = geometry_table(meta, "band_geometry_source")
  scaled = geometry_table(meta, "band_geometry_scaled")
  rendered = rendered_frame_checks(video, meta, frame_indices, float(args.center_tol_px))

  widths = [scaled[b]["width_px"] for b in ("clip", "short", "long")]
  width_spread = max(widths) - min(widths)
  xlim_ok = (
    float(meta["layout"]["short_t0"]) == -120.0
    and float(meta["layout"]["short_t1"]) == 120.0
    and float(meta["layout"]["long_t0"]) == -1800.0
    and float(meta["layout"]["long_t1"]) == 1800.0
  )

  report = {
    "video": str(video),
    "meta": meta["_meta_path"],
    "short_xlim_sec": [float(meta["layout"]["short_t0"]), float(meta["layout"]["short_t1"])],
    "long_xlim_sec": [float(meta["layout"]["long_t0"]), float(meta["layout"]["long_t1"])],
    "static_png_geometry_px": source,
    "final_video_geometry_px": scaled,
    "final_video_width_spread_px": width_spread,
    "sampled_rendered_frames": rendered,
    "ok": bool(xlim_ok and width_spread <= 1.0 and rendered["ok"]),
  }

  print(f"video: {video}")
  print(f"metadata: {meta['_meta_path']}")
  print(f"short/raw xlim: {report['short_xlim_sec']} sec")
  print(f"long xlim: {report['long_xlim_sec']} sec")
  print(f"final plot-width spread: {width_spread:.4f} px")
  for band in ("clip", "short", "long"):
    s = source[band]
    v = scaled[band]
    print(
      f"{band}: static x {s['x_left_px']:.2f} .. {s['x_right_px']:.2f}, "
      f"zero {s['x_zero_px']:.2f} | final x {v['x_left_px']:.2f} .. {v['x_right_px']:.2f}, "
      f"zero {v['x_zero_px']:.2f}"
    )
  for row in rendered["checks"]:
    print(f"frame {row['frame_idx']} playback t={row['playback_track_time_sec']:.3f} sec")
    for band, vals in row["bands"].items():
      print(
        f"  {band}: expected {fmt_px(vals['expected_x_px'])}, "
        f"observed {fmt_px(vals['observed_x_px'])}, err {fmt_px(vals['abs_error_px'])} px"
      )
  print(f"status: {'PASS' if report['ok'] else 'FAIL'}")

  if args.json:
    args.json.parent.mkdir(parents=True, exist_ok=True)
    with args.json.open("w", encoding="utf-8") as fp:
      json.dump(report, fp, indent=2)
    print(f"saved report: {args.json}")

  if args.overlay_dir:
    draw_overlays(video, meta, rendered["checks"], args.overlay_dir)
    print(f"saved overlays: {args.overlay_dir}")

  if not report["ok"]:
    raise SystemExit(1)


if __name__ == "__main__":
  main()
