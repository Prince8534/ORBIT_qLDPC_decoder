"""
plot_orbit_paper_figs.py
Generates publication-grade figures from orbit_e2_e3_omp (v2) CSV and histogram outputs:
  - fig1_ler_vs_p.png      : LER/round vs physical error rate p with 95% Wilson CIs
  - fig2_iter_hist.png     : Exact iteration histogram (Flooding vs Layered)
  - fig3_e3_ablations.png  : E3 ablations (fair int4/int5/int6, gamma bits & sharing, legs ON/OFF)
"""

import argparse
import csv
from collections import defaultdict
import numpy as np
import matplotlib.pyplot as plt


def read_summary(path):
    rows = []
    with open(path, newline="") as f:
        for r in csv.DictReader(f):
            r["p"] = float(r["p"])
            r["LER_round"] = float(r["LER_round"])
            r["CI95_low"] = float(r["CI95_low"])
            r["CI95_high"] = float(r["CI95_high"])
            r["mean_iter"] = float(r["mean_iter"])
            r["p99_iter"] = float(r["p99_iter"])
            r["p9999_iter"] = float(r["p9999_iter"])
            r["shots"] = int(r["shots"])
            r["logical_errors"] = int(r["logical_errors"])
            rows.append(r)
    return rows


def plot_fig1_ler(rows, out_path="fig1_ler_vs_p.png"):
    codes = sorted({r["code"] for r in rows})
    fig, axes = plt.subplots(1, len(codes), figsize=(5.2 * len(codes), 4.4), squeeze=False)
    e2_order = [
        "Flooding_float64",
        "Layered_float64",
        "Layered_int6.2.8_raw",
        "Layered_int5.1.8_raw",
        "Layered_int4.1.8_norm",
    ]
    colors = {
        "Flooding_float64": "#64748b",
        "Layered_float64": "#0f766e",
        "Layered_int6.2.8_raw": "#2563eb",
        "Layered_int5.1.8_raw": "#d97706",
        "Layered_int4.1.8_norm": "#dc2626",
    }

    for idx, code in enumerate(codes):
        ax = axes[0, idx]
        sub = [r for r in rows if r["code"] == code and r["suite"] == "e2"]
        for cfg in e2_order:
            pts = sorted([r for r in sub if r["config"] == cfg], key=lambda x: x["p"])
            if not pts:
                continue
            xs = [r["p"] for r in pts]
            ys = [r["LER_round"] for r in pts]
            yerr_lo = [max(0.0, r["LER_round"] - r["CI95_low"]) for r in pts]
            yerr_hi = [max(0.0, r["CI95_high"] - r["LER_round"]) for r in pts]
            ax.errorbar(
                xs, ys, yerr=[yerr_lo, yerr_hi],
                marker="o", capsize=3, linewidth=1.8,
                color=colors.get(cfg, None), label=cfg
            )
        ax.set_yscale("log")
        ax.set_xlabel("Physical error rate p")
        ax.set_ylabel("Logical error rate / round")
        ax.set_title(f"[[{code.replace('_', ',')}]]")
        ax.grid(True, which="both", linestyle="--", alpha=0.35)
        ax.legend(fontsize=8)

    fig.suptitle("E2: ORBIT Layered vs. Flooding Relay-BP (95% Wilson CIs)", fontsize=12, y=1.02)
    fig.tight_layout()
    fig.savefig(out_path, dpi=200, bbox_inches="tight")
    print(f"Saved {out_path}")


def plot_fig2_hist(hist_path, code_filter=None, p_filter=None, out_path="fig2_iter_hist.png"):
    data = defaultdict(lambda: defaultdict(int))
    with open(hist_path, newline="") as f:
        for r in csv.DictReader(f):
            if code_filter and r["code"] != code_filter:
                continue
            if p_filter is not None and abs(float(r["p"]) - p_filter) > 1e-9:
                continue
            data[r["config"]][int(r["iter"])] += int(r["count"])

    fig, ax = plt.subplots(figsize=(7.2, 4.2))
    targets = ["Flooding_float64", "Layered_float64", "Layered_int5.1.8_raw", "Layered_int4.1.8_norm"]
    colors = ["#64748b", "#0f766e", "#d97706", "#dc2626"]
    for cfg, col in zip(targets, colors):
        if cfg not in data:
            continue
        iters = sorted(data[cfg].keys())
        tot = sum(data[cfg].values())
        fracs = [data[cfg][it] / tot for it in iters]
        ax.plot(iters, fracs, drawstyle="steps-mid", linewidth=1.8, color=col, label=f"{cfg} (n={tot:,})")
    ax.set_yscale("log")
    ax.set_xlabel("Iterations to converge (or cap)")
    ax.set_ylabel("Fraction of shots")
    ax.set_title("Iteration Distribution: Flooding vs. Layered ORBIT")
    ax.grid(True, which="both", linestyle="--", alpha=0.35)
    ax.legend(fontsize=8)
    fig.tight_layout()
    fig.savefig(out_path, dpi=200, bbox_inches="tight")
    print(f"Saved {out_path}")


def plot_fig3_ablations(rows, code_filter=None, p_filter=None, out_path="fig3_e3_ablations.png"):
    sub = [r for r in rows if (not code_filter or r["code"] == code_filter) and (p_filter is None or abs(r["p"] - p_filter) < 1e-9)]
    if not sub:
        print("No matching rows for fig3.")
        return

    fig, axes = plt.subplots(1, 3, figsize=(15.5, 4.5))
    panels = [
        ("e3_quant", "Fair Quantization Sweep (int4/5/6)"),
        ("e3_gamma", "Gamma Width & Per-Lane vs Per-Pattern"),
        ("e3_legs",  "Shift Legs OFF (single-leg BP)"),
    ]
    for ax, (suite, title) in zip(axes, panels):
        pts = [r for r in sub if r["suite"] == suite]
        if not pts:
            ax.set_title(f"{title} (no data)")
            continue
        names = [r["config"] for r in pts]
        vals = [r["LER_round"] for r in pts]
        err_lo = [max(0.0, r["LER_round"] - r["CI95_low"]) for r in pts]
        err_hi = [max(0.0, r["CI95_high"] - r["LER_round"]) for r in pts]
        y_pos = np.arange(len(names))
        ax.barh(y_pos, vals, xerr=[err_lo, err_hi], capsize=3, color="#2563eb", alpha=0.85)
        ax.set_yticks(y_pos)
        ax.set_yticklabels(names, fontsize=8)
        ax.invert_yaxis()
        ax.set_xscale("log")
        ax.set_xlabel("LER / round (95% CI)")
        ax.set_title(title, fontsize=10)
        ax.grid(True, axis="x", which="both", linestyle="--", alpha=0.35)

    fig.tight_layout()
    fig.savefig(out_path, dpi=200, bbox_inches="tight")
    print(f"Saved {out_path}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("summary_csv")
    ap.add_argument("--hist_csv", default=None)
    ap.add_argument("--code", default=None)
    ap.add_argument("--p", type=float, default=None)
    args = ap.parse_args()

    rows = read_summary(args.summary_csv)
    plot_fig1_ler(rows)
    plot_fig3_ablations(rows, code_filter=args.code, p_filter=args.p)
    if args.hist_csv:
        plot_fig2_hist(args.hist_csv, code_filter=args.code, p_filter=args.p)


if __name__ == "__main__":
    main()
