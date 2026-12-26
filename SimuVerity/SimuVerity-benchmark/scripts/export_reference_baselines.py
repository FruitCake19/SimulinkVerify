#!/usr/bin/env python3
"""Run SimuVerity reference models across all 101 tasks and export portable
non-MATLAB comparison baselines into tasks/<TASK_ID>/reference/replay_baseline/.

Outputs per task (under tasks/<TASK_ID>/reference/replay_baseline/):
  - baseline_manifest.json   : status, score, scenarios, exported CSV waveform index
  - evaluation_result.json   : official SimuVerity reference score receipt
  - evidence.json            : official extracted reference evidence JSON
  - official_scenarios.json  : copy of task's official scenario inputs
  - public_spec.json         : copy of task's public specification prompt
  - waveforms/*.csv          : portable CSV waveforms (time,ch1,ch2,...) with ZERO MATLAB dependency

Does NOT modify tasks/<TASK_ID>/reference/files/ or reference/manifest.json.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import csv
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import traceback
import uuid
from dataclasses import replace
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from simuverity.assets.importer import (
    _load_recipe,
    _relative,
    resolve_reference_asset_root,
)
from simuverity.evaluation.pipeline import evaluate_submission
from simuverity.repository import TaskRepository


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def sanitize(text: str) -> str:
    return re.sub(r"[^a-zA-Z0-9_-]", "_", text or "default")


def export_inline_json_waveforms(evidence: dict[str, Any], out_csv_dir: Path) -> list[dict[str, Any]]:
    """Export any inline waveform arrays stored directly inside evidence.json."""
    out_csv_dir.mkdir(parents=True, exist_ok=True)
    records: list[dict[str, Any]] = []
    scenarios = evidence.get("scenarios")
    if not isinstance(scenarios, list):
        return records

    for idx, sc in enumerate(scenarios):
        if not isinstance(sc, dict):
            continue
        sc_id = sanitize(str(sc.get("id") or sc.get("scenario") or f"scenario_{idx+1}"))

        def _write_csv(sig_name: str, t: list, v: list) -> None:
            if not isinstance(t, list) or not isinstance(v, list) or len(t) < 2:
                return
            n_t = len(t)
            if len(v) == n_t:
                rows = [[row] if not isinstance(row, list) else row for row in v]
            elif isinstance(v[0], list) and len(v[0]) == n_t:
                n_ch = len(v)
                rows = [[v[c][r] for c in range(n_ch)] for r in range(n_t)]
            else:
                return
            if not rows or not isinstance(rows[0], list) or not rows[0]:
                return
            # Ensure numeric
            if not isinstance(rows[0][0], (int, float)):
                return
            n_ch = len(rows[0])
            csv_name = f"{sc_id}__{sanitize(sig_name)}.csv"
            csv_path = out_csv_dir / csv_name
            if csv_path.exists():
                return
            with csv_path.open("w", newline="", encoding="utf-8") as f:
                w = csv.writer(f)
                w.writerow(["time"] + [f"ch{c+1}" for c in range(n_ch)])
                for ti, ri in zip(t, rows):
                    w.writerow([ti] + ri)
            records.append({
                "csv_file": csv_name,
                "source_mat": "evidence.json (inline)",
                "scenario": sc_id,
                "signal": sanitize(sig_name),
                "rows": n_t,
                "channels": n_ch,
                "t_start": float(t[0]),
                "t_end": float(t[-1]),
            })

        # Pattern A: nested outputs/waveforms/signals dicts of {time, values}
        # Pattern C: container dict with a shared axis vector (time_s/time/t/time_min/range_axis_m) + sibling arrays
        # Pattern D: top-level scenario time vector + container dict mapping sig_name -> list[N]
        sc_time = sc.get("time_s") or sc.get("time") or sc.get("t") or sc.get("time_min")
        axis_keys = ("time_s", "time", "Time", "t", "time_min", "time_ms", "range_axis_m", "frequency_hz")
        meta_keys = {
            "time_s", "time", "Time", "t", "time_min", "time_ms", "range_axis_m", "frequency_hz",
            "inputs", "metrics", "output_contract", "native_sample_counts", "logged_signal_names",
            "native_auxiliary", "derived", "valid", "id", "scenario", "error", "class",
        }
        for container_key in ("outputs", "waveforms", "signals", "profiles"):
            container = sc.get(container_key)
            if not isinstance(container, dict):
                continue
            # Detect shared axis inside container
            c_axis = None
            for ak in axis_keys:
                av = container.get(ak)
                if isinstance(av, list) and len(av) >= 2 and isinstance(av[0], (int, float)):
                    c_axis = av
                    break
            eff_time = c_axis if c_axis is not None else (
                sc_time if isinstance(sc_time, list) and len(sc_time) >= 2 and isinstance(sc_time[0], (int, float)) else None
            )
            for sig_name, sig_obj in container.items():
                if sig_name in meta_keys:
                    continue
                if isinstance(sig_obj, dict):
                    t = sig_obj.get("time") or sig_obj.get("Time") or sig_obj.get("t") or sig_obj.get("time_s")
                    v = sig_obj.get("values") or sig_obj.get("Values") or sig_obj.get("data") or sig_obj.get("Data")
                    _write_csv(sig_name, t, v)
                elif isinstance(sig_obj, list) and len(sig_obj) >= 2:
                    if eff_time is not None and (len(sig_obj) == len(eff_time) or (isinstance(sig_obj[0], list) and len(sig_obj[0]) == len(eff_time))):
                        _write_csv(sig_name, eff_time, sig_obj)
                    elif eff_time is None and isinstance(sig_obj[0], (int, float)):
                        # Sample-indexed profile (e.g., XMED-04 profiles without explicit time vector)
                        _write_csv(sig_name, list(range(len(sig_obj))), sig_obj)

        # Pattern B: top-level scenario time_s / time vector with sibling signal arrays (e.g. XAUTO-10)
        if isinstance(sc_time, list) and len(sc_time) >= 2 and isinstance(sc_time[0], (int, float)):
            for k, val in sc.items():
                if k in meta_keys:
                    continue
                if isinstance(val, list) and (len(val) == len(sc_time) or (val and isinstance(val[0], list) and len(val[0]) == len(sc_time))):
                    _write_csv(k, sc_time, val)
    return records


def export_mat_waveforms(
    bundle_dir: Path,
    out_csv_dir: Path,
    evidence_json_path: Path,
    scripts_dir: Path,
    matlab_exe: str,
) -> list[dict[str, Any]]:
    mat_files = list(bundle_dir.rglob("*.mat"))
    if not mat_files:
        return []
    out_csv_dir.mkdir(parents=True, exist_ok=True)
    cmd = [
        matlab_exe,
        "-batch",
        (
            f"addpath('{scripts_dir}');"
            f"export_mat_waveforms_to_csv('{bundle_dir}','{out_csv_dir}','{evidence_json_path}');"
        ),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
    idx_path = out_csv_dir / "mat_csv_index.json"
    if proc.returncode == 0 and idx_path.is_file():
        data = json.loads(idx_path.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            return [data]
        if isinstance(data, list):
            return data
    return []


def run_one_task(
    repo_root: Path,
    task_id: str,
    matlab_exe: str,
    timeout_s: int,
    importer_timeout_s: int,
    force: bool,
    prepare_importers: bool,
) -> dict[str, Any]:
    t0 = time.time()
    repo = TaskRepository(repo_root)
    task = repo.get(task_id)
    out_dir = task.root / "reference" / "replay_baseline"
    manifest_path = out_dir / "baseline_manifest.json"

    if not force and manifest_path.is_file():
        try:
            prev = json.loads(manifest_path.read_text(encoding="utf-8"))
            if prev.get("status") == "SCORED" and prev.get("reference_G") is True:
                prev["reused_existing"] = True
                return prev
        except Exception:
            pass

    mode = str(task.reference.get("materialization", "bundled"))
    work_root = Path(tempfile.mkdtemp(prefix=f"sv-refexp-{task_id}-"))
    try:
        # Step 1: Resolve or materialize reference files
        if mode == "bundled":
            source_root = (task.root / _relative(task.reference.get("path"), "reference.path")).resolve()
            entrypoint = (task.root / _relative(task.reference.get("entrypoint"), "reference.entrypoint")).resolve()
            entrypoint_relative = entrypoint.relative_to(source_root)
        elif mode == "local_importer":
            try:
                source_root = resolve_reference_asset_root(task)
            except Exception:
                if not prepare_importers:
                    raise
                recipe_path, _recipe, transform, transform_entrypoint = _load_recipe(task)
                mat_files = work_root / "materialized_files"
                import_receipt = work_root / "import_receipt.json"
                helper = repo_root / "src" / "simuverity" / "runtime" / "matlab" / "simuverity_prepare_importer.m"
                expr = (
                    f"addpath('{helper.parent}','-begin');"
                    f"simuverity_prepare_importer('{recipe_path}','{transform}',"
                    f"'{transform_entrypoint}','{mat_files}','{import_receipt}');"
                )
                imp = subprocess.run(
                    [matlab_exe, "-batch", expr],
                    cwd=work_root,
                    capture_output=True,
                    text=True,
                    timeout=importer_timeout_s,
                )
                if imp.returncode != 0 or not mat_files.is_dir():
                    err_msg = (imp.stderr or imp.stdout or "").strip()[-400:]
                    raise RuntimeError(f"Importer failed (rc={imp.returncode}): {err_msg}")
                source_root = mat_files
            entrypoint_relative = _relative(task.reference.get("entrypoint"), "reference.entrypoint")
        else:
            raise RuntimeError(f"Unsupported reference mode: {mode}")

        ref_model = source_root / entrypoint_relative
        if not ref_model.is_file():
            raise FileNotFoundError(f"Reference entrypoint missing: {ref_model}")

        # Step 2: Stage reference submission & run official reference evaluation
        sub_dir = work_root / "submission"
        shutil.copytree(source_root, sub_dir)
        cand_name = ref_model.name
        staged_ref = sub_dir / entrypoint_relative
        if staged_ref.resolve() != (sub_dir / cand_name).resolve():
            shutil.copy2(staged_ref, sub_dir / cand_name)

        ev_task = replace(task, required_model_file=cand_name)
        res = evaluate_submission(
            ev_task,
            submission_root=sub_dir,
            output_parent=work_root / "eval_out",
            generation_run_id=f"refexp_{uuid.uuid4().hex[:14]}",
            scoring_run_id=f"refbas_{uuid.uuid4().hex[:14]}",
            simulation_timeout_seconds=timeout_s,
            evaluator_asset_root=sub_dir,
            evaluation_subject="reference",
        )

        # Step 3: Copy portable artifacts into tasks/<TASK_ID>/reference/replay_baseline/
        if out_dir.exists():
            shutil.rmtree(out_dir)
        out_dir.mkdir(parents=True, exist_ok=True)

        # Copy public_spec.json and official_scenarios.json
        if (task.root / "public_spec.json").is_file():
            shutil.copy2(task.root / "public_spec.json", out_dir / "public_spec.json")
        if task.scenarios_path.is_file():
            shutil.copy2(task.scenarios_path, out_dir / "official_scenarios.json")

        # Save evaluation_result.json and diagnostic stderr if failed
        receipt_src = Path(res["receipt_path"]) if res.get("receipt_path") else None
        if receipt_src and receipt_src.is_file():
            shutil.copy2(receipt_src, out_dir / "evaluation_result.json")
            err_log = receipt_src.parent / "extraction" / "stderr.log"
            if err_log.is_file() and err_log.stat().st_size > 0:
                shutil.copy2(err_log, out_dir / "extraction_stderr.log")
        else:
            (out_dir / "evaluation_result.json").write_text(
                json.dumps(res, indent=2, ensure_ascii=False), encoding="utf-8"
            )

        # Copy evidence.json & export waveforms to portable CSVs
        wf_records: list[dict[str, Any]] = []
        bundle_manifest = Path(res["evidence_bundle_path"]) if res.get("evidence_bundle_path") else None
        if bundle_manifest and bundle_manifest.is_file():
            bundle_dir = bundle_manifest.parent
            ev_src = bundle_dir / "evidence.json"
            if ev_src.is_file():
                shutil.copy2(ev_src, out_dir / "evidence.json")
                ev_data = json.loads(ev_src.read_text(encoding="utf-8"))
                wf_dir = out_dir / "waveforms"
                wf_records.extend(export_inline_json_waveforms(ev_data, wf_dir))
                mat_recs = export_mat_waveforms(
                    bundle_dir, wf_dir, ev_src, repo_root / "scripts", matlab_exe
                )
                # Merge without duplicates
                seen = {r["csv_file"] for r in wf_records}
                for r in mat_recs:
                    if r.get("csv_file") not in seen:
                        wf_records.append(r)
                        seen.add(r.get("csv_file"))
            # Also copy any CSV files produced directly by the extractor
            for extra_csv in bundle_dir.rglob("*.csv"):
                wf_dir = out_dir / "waveforms"
                wf_dir.mkdir(parents=True, exist_ok=True)
                dest_name = sanitize(str(extra_csv.relative_to(bundle_dir)).replace("/", "__").replace(".csv", "")) + ".csv"
                if not (wf_dir / dest_name).exists():
                    shutil.copy2(extra_csv, wf_dir / dest_name)
                    wf_records.append({
                        "csv_file": dest_name,
                        "source_mat": str(extra_csv.relative_to(bundle_dir)),
                        "scenario": "",
                        "signal": dest_name[:-4],
                    })

        sc = res.get("score") or {}
        manifest = {
            "schema": "simuverity.reference-replay-baseline.v1",
            "task_id": task_id,
            "collection": task.raw.get("collection", task_id.split("-")[0]),
            "materialization": mode,
            "reference_model": str(entrypoint_relative),
            "exported_at": utc_now(),
            "elapsed_seconds": round(time.time() - t0, 2),
            "status": res.get("status", "UNKNOWN"),
            "reference_G": sc.get("G"),
            "reference_total": sc.get("total", sc.get("score")),
            "reference_groups": sc.get("groups", {}),
            "failure_reasons": res.get("failure_reasons") or sc.get("failure_reasons") or [],
            "waveform_csv_count": len(wf_records),
            "waveforms": wf_records,
            "portable_files": {
                "evaluation_result": "evaluation_result.json",
                "evidence": "evidence.json" if (out_dir / "evidence.json").is_file() else "",
                "official_scenarios": "official_scenarios.json",
                "public_spec": "public_spec.json",
                "waveforms_dir": "waveforms" if wf_records else "",
            },
        }
        manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
        return manifest

    except Exception as exc:
        out_dir.mkdir(parents=True, exist_ok=True)
        if (task.root / "public_spec.json").is_file():
            shutil.copy2(task.root / "public_spec.json", out_dir / "public_spec.json")
        if task.scenarios_path.is_file():
            shutil.copy2(task.scenarios_path, out_dir / "official_scenarios.json")
        manifest = {
            "schema": "simuverity.reference-replay-baseline.v1",
            "task_id": task_id,
            "collection": task.raw.get("collection", task_id.split("-")[0]),
            "materialization": mode,
            "exported_at": utc_now(),
            "elapsed_seconds": round(time.time() - t0, 2),
            "status": "EXPORT_FAILED",
            "reference_G": None,
            "reference_total": None,
            "reference_groups": {},
            "failure_reasons": [f"{type(exc).__name__}: {exc}"],
            "traceback": traceback.format_exc()[-1500:],
            "waveform_csv_count": 0,
            "waveforms": [],
        }
        manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
        return manifest
    finally:
        shutil.rmtree(work_root, ignore_errors=True)


def write_summary(repo_root: Path, results: list[dict[str, Any]]) -> None:
    results = sorted(results, key=lambda r: r["task_id"])
    summary = {
        "schema": "simuverity.reference-baseline-summary.v1",
        "generated_at": utc_now(),
        "total_tasks": len(results),
        "scored_count": sum(1 for r in results if r.get("status") == "SCORED"),
        "g_pass_count": sum(1 for r in results if r.get("reference_G") is True),
        "with_waveforms_count": sum(1 for r in results if (r.get("waveform_csv_count") or 0) > 0),
        "failed_count": sum(1 for r in results if r.get("status") != "SCORED"),
        "tasks": [
            {
                "task_id": r["task_id"],
                "collection": r.get("collection", ""),
                "materialization": r.get("materialization", ""),
                "status": r.get("status", ""),
                "reference_G": r.get("reference_G"),
                "reference_total": r.get("reference_total"),
                "waveform_csv_count": r.get("waveform_csv_count", 0),
                "elapsed_seconds": r.get("elapsed_seconds", 0),
                "failure_reasons": r.get("failure_reasons", [])[:2],
            }
            for r in results
        ],
    }
    (repo_root / "reference_baselines_summary.json").write_text(
        json.dumps(summary, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    with (repo_root / "reference_baselines_summary.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["task_id", "collection", "materialization", "status", "reference_G", "reference_total", "waveform_csv_count", "elapsed_s", "failure_reason"])
        for row in summary["tasks"]:
            w.writerow([
                row["task_id"],
                row["collection"],
                row["materialization"],
                row["status"],
                row["reference_G"],
                "" if row["reference_total"] is None else f"{row['reference_total']:.2f}",
                row["waveform_csv_count"],
                row["elapsed_seconds"],
                "; ".join(str(x) for x in row["failure_reasons"]),
            ])


def main() -> int:
    ap = argparse.ArgumentParser(description="Export portable reference baselines for SimuVerity tasks.")
    ap.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[1])
    ap.add_argument("--tasks", nargs="*", default=None, help="Specific task IDs (default: all 101 tasks)")
    ap.add_argument("--mode", choices=["all", "bundled", "local_importer"], default="all", help="Filter tasks by reference materialization mode")
    ap.add_argument("--workers", type=int, default=4, help="Parallel MATLAB workers (default: 4)")
    ap.add_argument("--timeout", type=int, default=900, help="Per-task simulation timeout in seconds")
    ap.add_argument("--importer-timeout", type=int, default=90, help="Per-task local_importer timeout in seconds")
    ap.add_argument("--matlab", type=str, default=os.environ.get("MATLAB_EXECUTABLE", "/Applications/MATLAB_R2025b.app/bin/matlab"))
    ap.add_argument("--force", action="store_true", help="Re-run even if replay_baseline already exists")
    ap.add_argument("--no-prepare-importers", action="store_true", help="Skip running simuverity assets prepare for local_importer tasks")
    args = ap.parse_args()

    repo = TaskRepository(args.repo)
    all_ids = args.tasks if args.tasks else list(repo.task_ids())
    if args.mode == "all":
        # Run bundled first, then local_importer
        bundled = [tid for tid in all_ids if str(repo.get(tid).reference.get("materialization", "bundled")) == "bundled"]
        importers = [tid for tid in all_ids if tid not in bundled]
        task_ids = bundled + importers
    else:
        task_ids = [tid for tid in all_ids if str(repo.get(tid).reference.get("materialization", "bundled")) == args.mode]
    print(f"Exporting reference baselines for {len(task_ids)} tasks (mode={args.mode}) with {args.workers} workers...", flush=True)

    # Load any already-exported manifests from other modes so master summary stays complete
    existing_by_id: dict[str, dict[str, Any]] = {}
    for tid in repo.task_ids():
        mp = repo.get(tid).root / "reference" / "replay_baseline" / "baseline_manifest.json"
        if mp.is_file():
            try:
                existing_by_id[tid] = json.loads(mp.read_text(encoding="utf-8"))
            except Exception:
                pass

    results: list[dict[str, Any]] = []
    done = 0
    with concurrent.futures.ProcessPoolExecutor(max_workers=args.workers) as pool:
        futs = {
            pool.submit(
                run_one_task,
                args.repo,
                tid,
                args.matlab,
                args.timeout,
                args.importer_timeout,
                args.force,
                not args.no_prepare_importers,
            ): tid
            for tid in task_ids
        }
        for fut in concurrent.futures.as_completed(futs):
            tid = futs[fut]
            done += 1
            try:
                res = fut.result()
            except Exception as exc:
                res = {
                    "task_id": tid,
                    "status": "WORKER_CRASH",
                    "reference_G": None,
                    "reference_total": None,
                    "waveform_csv_count": 0,
                    "failure_reasons": [str(exc)],
                }
            results.append(res)
            existing_by_id[tid] = res
            tot = res.get("reference_total")
            tot_s = f"{tot:.2f}" if isinstance(tot, (int, float)) else "-"
            reused = " (reused)" if res.get("reused_existing") else ""
            print(
                f"[{done:3d}/{len(task_ids)}] {tid:9s} | {res.get('status','?'):22s} | G={str(res.get('reference_G')):5s} | total={tot_s:>6s} | csv={res.get('waveform_csv_count',0):3d} | {res.get('elapsed_seconds',0):5.1f}s{reused}",
                flush=True,
            )
            write_summary(args.repo, list(existing_by_id.values()))

    write_summary(args.repo, list(existing_by_id.values()))
    scored = sum(1 for r in results if r.get("status") == "SCORED")
    gpass = sum(1 for r in results if r.get("reference_G") is True)
    print(f"\nDONE: {scored}/{len(results)} SCORED, {gpass}/{len(results)} G=True.", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
