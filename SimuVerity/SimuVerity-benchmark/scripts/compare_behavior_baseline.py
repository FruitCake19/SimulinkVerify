#!/usr/bin/env python3
"""Tool-agnostic Behavior-vs-Reference evaluator (ZERO MATLAB/Simulink dependency).

Compares CSV simulation outputs produced by another modeling tool (e.g., Behavior)
against the exported SimuVerity reference baselines in:
    tasks/<TASK_ID>/reference/replay_baseline/waveforms/<scenario>__<signal>.csv

Expected Behavior output layout for a task:
    <behavior_dir>/<scenario>__<signal>.csv
  OR
    <behavior_dir>/<scenario>/<signal>.csv
Each CSV has header `time,ch1,ch2,...` (first column = time, remaining columns = channels).

Usage:
    python scripts/compare_behavior_baseline.py \
        --task XAUTO-01 \
        --behavior-dir /path/to/behavior_outputs/XAUTO-01 \
        --output /path/to/report_XAUTO01.json
"""

from __future__ import annotations

import argparse
import csv
import json
import math
from pathlib import Path
from typing import Any

import numpy as np


def load_csv_waveform(path: Path) -> tuple[np.ndarray, np.ndarray]:
    with path.open("r", encoding="utf-8") as f:
        reader = csv.reader(f)
        header = next(reader, None)
        if header is None:
            raise ValueError(f"Empty CSV: {path}")
        rows = []
        for row in reader:
            if not row:
                continue
            rows.append([float(x) for x in row])
    arr = np.asarray(rows, dtype=np.float64)
    if arr.ndim != 2 or arr.shape[0] < 2 or arr.shape[1] < 2:
        raise ValueError(f"Invalid waveform shape {arr.shape} in {path}")
    return arr[:, 0], arr[:, 1:]


def find_behavior_csv(behavior_dir: Path, scenario: str, signal: str, csv_name: str) -> Path | None:
    candidates = [
        behavior_dir / csv_name,
        behavior_dir / f"{scenario}__{signal}.csv",
        behavior_dir / scenario / f"{signal}.csv",
        behavior_dir / f"scenario_{scenario}" / f"{signal}.csv",
    ]
    for c in candidates:
        if c.is_file():
            return c
    return None


def compare_channel(t_ref: np.ndarray, y_ref: np.ndarray, t_beh: np.ndarray, y_beh: np.ndarray) -> dict[str, Any]:
    if not (np.all(np.isfinite(t_beh)) and np.all(np.isfinite(y_beh))):
        return {"valid": False, "reason": "non_finite_values", "score": 0.0}
    if np.any(np.diff(t_beh) < 0):
        return {"valid": False, "reason": "non_monotonic_time", "score": 0.0}

    # Check time coverage overlap
    t0 = max(float(t_ref[0]), float(t_beh[0]))
    t1 = min(float(t_ref[-1]), float(t_beh[-1]))
    ref_span = max(float(t_ref[-1] - t_ref[0]), 1e-12)
    coverage = max(0.0, (t1 - t0) / ref_span)
    if coverage < 0.90:
        return {"valid": False, "reason": f"insufficient_time_coverage:{coverage:.3f}", "coverage": coverage, "score": 0.0}

    mask = (t_ref >= t0) & (t_ref <= t1)
    t_eval = t_ref[mask]
    yr = y_ref[mask]
    yb = np.interp(t_eval, t_beh, y_beh)

    diff = yb - yr
    rmse = float(np.sqrt(np.mean(diff ** 2)))
    mae = float(np.mean(np.abs(diff)))
    ref_range = float(np.max(yr) - np.min(yr))
    ref_rms = float(np.sqrt(np.mean(yr ** 2)))
    scale = max(ref_range, ref_rms, 1e-6)
    nrmse = rmse / scale

    # Pearson correlation (handle constant signals cleanly)
    if float(np.std(yr)) < 1e-9 and float(np.std(yb)) < 1e-9:
        corr = 1.0 if rmse < 1e-4 else 0.0
    elif float(np.std(yr)) < 1e-9 or float(np.std(yb)) < 1e-9:
        corr = 0.0
    else:
        corr = float(np.corrcoef(yr, yb)[0, 1])

    # Peak & final steady-state relative error (last 10% of run)
    peak_err = abs(float(np.max(np.abs(yb))) - float(np.max(np.abs(yr)))) / scale
    tail_n = max(1, int(0.10 * len(yr)))
    ss_err = abs(float(np.mean(yb[-tail_n:])) - float(np.mean(yr[-tail_n:]))) / scale

    # Smooth bounded channel accuracy score in [0, 1]
    s_nrmse = math.exp(-2.5 * nrmse)
    s_corr = max(0.0, corr)
    s_ss = math.exp(-2.0 * ss_err)
    s_peak = math.exp(-2.0 * peak_err)
    ch_score = 0.45 * s_nrmse + 0.25 * s_corr + 0.15 * s_ss + 0.15 * s_peak

    return {
        "valid": True,
        "coverage": round(coverage, 4),
        "rmse": rmse,
        "mae": mae,
        "nrmse": round(nrmse, 5),
        "corr": round(corr, 5),
        "peak_rel_err": round(peak_err, 5),
        "steady_state_rel_err": round(ss_err, 5),
        "score": round(ch_score, 5),
    }


def evaluate_behavior_task(repo_root: Path, task_id: str, behavior_dir: Path) -> dict[str, Any]:
    baseline_dir = repo_root / "tasks" / task_id / "reference" / "replay_baseline"
    manifest_path = baseline_dir / "baseline_manifest.json"
    if not manifest_path.is_file():
        raise FileNotFoundError(f"Reference baseline not found: {manifest_path}")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    wf_list = manifest.get("waveforms", [])
    if not wf_list:
        raise RuntimeError(f"No exported CSV waveforms in {manifest_path}")

    wf_dir = baseline_dir / "waveforms"
    scenarios_map: dict[str, list[dict[str, Any]]] = {}
    missing_files: list[str] = []
    invalid_signals: list[str] = []

    for wf in wf_list:
        csv_name = wf["csv_file"]
        scenario = wf.get("scenario", "default")
        signal = wf.get("signal", csv_name[:-4])
        ref_csv = wf_dir / csv_name
        beh_csv = find_behavior_csv(behavior_dir, scenario, signal, csv_name)
        if beh_csv is None:
            missing_files.append(csv_name)
            scenarios_map.setdefault(scenario, []).append({
                "signal": signal, "valid": False, "reason": "missing_file", "score": 0.0
            })
            continue
        t_ref, y_ref = load_csv_waveform(ref_csv)
        try:
            t_beh, y_beh = load_csv_waveform(beh_csv)
        except Exception as exc:
            invalid_signals.append(f"{csv_name}: {exc}")
            scenarios_map.setdefault(scenario, []).append({
                "signal": signal, "valid": False, "reason": str(exc), "score": 0.0
            })
            continue
        if y_beh.shape[1] != y_ref.shape[1]:
            reason = f"channel_mismatch:expected_{y_ref.shape[1]}_got_{y_beh.shape[1]}"
            invalid_signals.append(f"{csv_name}: {reason}")
            scenarios_map.setdefault(scenario, []).append({
                "signal": signal, "valid": False, "reason": reason, "score": 0.0
            })
            continue

        ch_results = [
            compare_channel(t_ref, y_ref[:, c], t_beh, y_beh[:, c])
            for c in range(y_ref.shape[1])
        ]
        sig_valid = all(cr["valid"] for cr in ch_results)
        sig_score = float(np.mean([cr["score"] for cr in ch_results])) if sig_valid else 0.0
        scenarios_map.setdefault(scenario, []).append({
            "signal": signal,
            "valid": sig_valid,
            "channels": ch_results,
            "mean_nrmse": round(float(np.mean([cr.get("nrmse", 1.0) for cr in ch_results])), 5),
            "mean_corr": round(float(np.mean([cr.get("corr", 0.0) for cr in ch_results])), 5),
            "score": round(sig_score, 5),
        })

    # Aggregate per-scenario and overall behavioral score
    scenario_summaries: dict[str, Any] = {}
    valid_scenarios = 0
    sc_scores: list[float] = []
    for sc_id, sigs in sorted(scenarios_map.items()):
        sc_valid = all(s["valid"] for s in sigs)
        sc_score = float(np.mean([s["score"] for s in sigs])) if sc_valid else 0.0
        if sc_valid:
            valid_scenarios += 1
        sc_scores.append(sc_score)
        scenario_summaries[sc_id] = {
            "valid": sc_valid,
            "signal_count": len(sigs),
            "score": round(sc_score, 5),
            "signals": sigs,
        }

    total_scenarios = len(scenarios_map)
    D_coverage = valid_scenarios / max(1, total_scenarios)
    A_accuracy = float(np.mean(sc_scores)) if sc_scores else 0.0
    R_robustness = float(np.min(sc_scores)) if sc_scores else 0.0
    G_behavior = (valid_scenarios == total_scenarios) and (len(missing_files) == 0)

    # Behavioral composite score (0..100), analogous to SimuVerity's geometric aggregation
    # Strictly behavioral (does NOT enforce Simulink-only static block topology audits)
    if G_behavior and A_accuracy > 0 and R_robustness > 0 and D_coverage > 0:
        behavioral_total = 100.0 * (A_accuracy ** 0.50) * (R_robustness ** 0.25) * (D_coverage ** 0.25)
    else:
        behavioral_total = 0.0

    # Also report soft average (non-gated) for diagnostic visibility
    soft_mean_score = 100.0 * A_accuracy

    return {
        "schema": "simuverity.cross-tool-behavior-eval.v1",
        "task_id": task_id,
        "reference_simulink_score": manifest.get("reference_total"),
        "G_behavior": G_behavior,
        "valid_scenarios": valid_scenarios,
        "total_scenarios": total_scenarios,
        "A_waveform_accuracy": round(A_accuracy, 5),
        "R_worst_scenario_robustness": round(R_robustness, 5),
        "D_scenario_coverage": round(D_coverage, 5),
        "behavioral_gated_score_100": round(behavioral_total, 2),
        "behavioral_soft_score_100": round(soft_mean_score, 2),
        "missing_files": missing_files,
        "invalid_signals": invalid_signals,
        "scenarios": scenario_summaries,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Compare Behavior CSV simulation outputs against exported SimuVerity reference baselines.")
    ap.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[1])
    ap.add_argument("--task", required=True, help="Task ID, e.g. XAUTO-01")
    ap.add_argument("--behavior-dir", type=Path, required=True, help="Directory containing Behavior CSV outputs for this task")
    ap.add_argument("--output", type=Path, default=None, help="Optional JSON path to save the evaluation report")
    args = ap.parse_args()

    report = evaluate_behavior_task(args.repo, args.task, args.behavior_dir)
    text = json.dumps(report, indent=2, ensure_ascii=False)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(text, encoding="utf-8")
    print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
