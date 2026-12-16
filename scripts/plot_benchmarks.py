"""Generate publication-quality vector PDF charts from RTL simulation CSVs."""

import csv
from pathlib import Path
import numpy as np
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parent.parent
SIM_DIR = ROOT / "sim"
OUT_DIR = ROOT / "baocao" / "figures" / "benchmarks"
OUT_DIR.mkdir(parents=True, exist_ok=True)

plt.rcParams.update({
    "font.family": "DejaVu Sans",
    "font.size": 9.5,
    "axes.titlesize": 10.5,
    "axes.titleweight": "bold",
    "axes.labelsize": 9.5,
    "xtick.labelsize": 8.5,
    "ytick.labelsize": 8.5,
    "legend.fontsize": 8.5,
    "figure.dpi": 300,
    "axes.spines.top": False,
    "axes.spines.right": False,
    "axes.grid": True,
    "grid.alpha": 0.3,
    "grid.linestyle": "--",
})

W_LABELS = {
    "W1_Sequential_8KB": "W1\nTuần tự 8KB",
    "W2_HotLoop_2KB": "W2\nVòng lặp 2KB",
    "W3_Strided_64B_8KB": "W3\nBước 64B",
    "W4_WriteHeavy_2KB": "W4\nGhi nhiều",
    "W5_Conflict2Way_2KB": "W5\nXung đột 2-Way",
    "W6_Random_32KB": "W6\nNgẫu nhiên 32KB",
}

W_LABELS_COMPACT = {
    "W1_Sequential_8KB": "W1\nTuần tự\n8KB",
    "W2_HotLoop_2KB": "W2\nVòng lặp\n2KB",
    "W3_Strided_64B_8KB": "W3\nBước\n64B",
    "W4_WriteHeavy_2KB": "W4\nGhi nhiều\n2KB",
    "W5_Conflict2Way_2KB": "W5\nXung đột\n2-Way",
    "W6_Random_32KB": "W6\nNgẫu nhiên\n32KB",
}

R_LABELS = {
    "R1_Recency_HotCold": "R1\nGần đây\n(Hot-Cold)",
    "R2_Freq_BurstScan": "R2\nTần suất\n(Burst Scan)",
    "R3_Cyclic_Thrash": "R3\nXoay vòng\n(3-Block)",
    "R4_Phase_Shift": "R4\nChuyển pha\n(Phase Shift)",
    "R5_Mixed_Zipf": "R5\nHỗn hợp\n(Zipf-like)",
}

POLICY_ORDER = ["True_LRU", "FIFO", "Random_LFSR", "LFU_4bit"]
POLICY_LABELS = {
    "True_LRU": "True LRU (1b/Set)",
    "FIFO": "FIFO (1b/Set)",
    "Random_LFSR": "Random (16b LFSR)",
    "LFU_4bit": "LFU (4b/Way)",
}
POLICY_COLORS = {
    "True_LRU": "#1b6ca8",
    "FIFO": "#e67e22",
    "Random_LFSR": "#2e8b57",
    "LFU_4bit": "#8e44ad",
}


def load_csv(path: Path) -> list[dict]:
    with path.open("r", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def plot_cache_vs_nocache_time(rows: list[dict]) -> None:
    labels = [W_LABELS.get(r["workload"], r["workload"]) for r in rows]
    c_time = [float(r["cache_time_us"]) for r in rows]
    nc_time = [float(r["nocache_time_us"]) for r in rows]
    speedup = [float(r["nocache_cycles"]) / float(r["cache_cycles"]) for r in rows]

    x = np.arange(len(labels))
    w = 0.36

    fig, ax = plt.subplots(figsize=(7.6, 3.8))
    bars_nc = ax.bar(x - w / 2, nc_time, w, label="Không có Cache (DRAM trực tiếp)", color="#c0392b", alpha=0.88)
    bars_c = ax.bar(x + w / 2, c_time, w, label="Có Cache (4KB 2-Way True LRU)", color="#1b6ca8", alpha=0.92)

    for b_nc, b_c, sp in zip(bars_nc, bars_c, speedup):
        ax.text(b_nc.get_x() + b_nc.get_width() / 2, b_nc.get_height() + 2.5,
                f"{b_nc.get_height():.1f}", ha="center", va="bottom", fontsize=7.5, color="#922b21")
        ax.text(b_c.get_x() + b_c.get_width() / 2, b_c.get_height() + 2.5,
                f"{b_c.get_height():.1f}\n({sp:.2f}x)", ha="center", va="bottom",
                fontsize=7.3, fontweight="bold", color="#154360")

    ax.set_ylabel("Tổng thời gian xử lý (µs @ 100 MHz)")
    ax.set_title("So sánh thời gian xử lý: Có Cache và Không có Cache (LATENCY_CYCLES = 6)")
    ax.set_xticks(x)
    ax.set_xticklabels(labels)
    ax.set_ylim(0, max(max(nc_time), max(c_time)) * 1.24)
    ax.legend(loc="upper right", frameon=True)
    ax.set_axisbelow(True)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "cache_vs_nocache_time.pdf")
    plt.close(fig)


def plot_cache_vs_nocache_amat(rows: list[dict]) -> None:
    labels = [W_LABELS_COMPACT.get(r["workload"], r["workload"]) for r in rows]
    c_amat = [float(r["cache_amat_cycles"]) for r in rows]
    nc_amat = float(rows[0]["nocache_amat_cycles"])
    hr = [float(r["hit_rate_pct"]) for r in rows]

    x = np.arange(len(labels))
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(8.8, 3.8))

    bars = ax1.bar(x, c_amat, width=0.52, color="#1b6ca8", alpha=0.9, label="AMAT có Cache")
    ax1.axhline(nc_amat, color="#c0392b", linestyle="--", linewidth=1.4,
                label=f"Không có Cache ({nc_amat:.1f} chu kỳ)")
    for b in bars:
        ax1.text(b.get_x() + b.get_width() / 2, b.get_height() + 0.22,
                 f"{b.get_height():.2f}", ha="center", va="bottom", fontsize=7.5, fontweight="bold")
    ax1.set_ylabel("AMAT (chu kỳ xung nhịp)")
    ax1.set_title("(a) Thời gian truy cập trung bình (AMAT)")
    ax1.set_xticks(x)
    ax1.set_xticklabels(labels, fontsize=7.2)
    ax1.set_ylim(0, max(max(c_amat), nc_amat) * 1.40)
    ax1.legend(loc="upper left", fontsize=7.4, frameon=True)
    ax1.set_axisbelow(True)

    bars_hr = ax2.bar(x, hr, width=0.52, color="#2e8b57", alpha=0.88)
    for b in bars_hr:
        ax2.text(b.get_x() + b.get_width() / 2, b.get_height() + 1.8,
                 f"{b.get_height():.1f}%", ha="center", va="bottom", fontsize=7.5, fontweight="bold")
    ax2.set_ylabel("Tỷ lệ trúng đệm Hit Rate (%)")
    ax2.set_title("(b) Tỷ lệ Hit theo từng kịch bản tải")
    ax2.set_xticks(x)
    ax2.set_xticklabels(labels, fontsize=7.2)
    ax2.set_ylim(0, 114)
    ax2.set_axisbelow(True)

    fig.tight_layout(w_pad=2.2)
    fig.savefig(OUT_DIR / "cache_vs_nocache_amat.pdf")
    plt.close(fig)


def plot_latency_sensitivity() -> None:
    lats = [4, 6, 10, 15]
    dram_ns = [(l + 2) * 10 for l in lats]  # 60, 80, 120, 170 ns
    series: dict[str, list[float]] = {}
    for l in lats:
        rows = load_csv(SIM_DIR / f"results_sweep_L{l}.csv")
        for r in rows:
            series.setdefault(r["workload"], []).append(float(r["speedup"]))

    markers = ["o", "s", "^", "D", "v", "x"]
    colors = ["#1b6ca8", "#2e8b57", "#8e44ad", "#e67e22", "#16a085", "#c0392b"]

    fig, ax = plt.subplots(figsize=(7.4, 3.7))
    for idx, (wname, vals) in enumerate(series.items()):
        short_lbl = W_LABELS.get(wname, wname).replace("\n", " — ")
        ax.plot(dram_ns, vals, marker=markers[idx], color=colors[idx], linewidth=1.8, markersize=5.5, label=short_lbl)

    ax.axhline(1.0, color="#555555", linestyle="--", linewidth=1.1, label="Ngưỡng hòa vốn (1.0x)")
    ax.set_xlabel("Độ trễ giao dịch DRAM (ns @ 100 MHz)")
    ax.set_ylabel("Hệ số tăng tốc Speedup (×)")
    ax.set_title("Độ nhạy hệ số tăng tốc của Cache theo độ trễ DRAM")
    ax.set_xticks(dram_ns)
    ax.legend(loc="upper left", fontsize=7.6, ncol=2, frameon=True)
    ax.set_axisbelow(True)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "latency_sensitivity.pdf")
    plt.close(fig)


def plot_replacement_compare(rows: list[dict]) -> None:
    workloads = list(dict.fromkeys(r["workload"] for r in rows))
    lookup = {(r["workload"], r["policy"]): r for r in rows}

    x = np.arange(len(workloads))
    w = 0.20
    offsets = [-1.5 * w, -0.5 * w, 0.5 * w, 1.5 * w]

    # 1. Total time comparison
    fig, ax = plt.subplots(figsize=(8.2, 4.0))
    max_t = 0.0
    for idx, pol in enumerate(POLICY_ORDER):
        vals = [float(lookup[(wl, pol)]["time_us_100mhz"]) for wl in workloads]
        max_t = max(max_t, max(vals))
        bars = ax.bar(x + offsets[idx], vals, w, label=POLICY_LABELS[pol], color=POLICY_COLORS[pol], alpha=0.9)
        for b in bars:
            ax.text(b.get_x() + b.get_width() / 2, b.get_height() + 1.2,
                    f"{b.get_height():.1f}", ha="center", va="bottom", fontsize=6.6, rotation=90)

    ax.set_ylabel("Tổng thời gian xử lý (µs @ 100 MHz)")
    ax.set_title("So sánh thời gian xử lý giữa các thuật toán thay thế trên 5 kịch bản tải")
    ax.set_xticks(x)
    ax.set_xticklabels([R_LABELS.get(wl, wl) for wl in workloads])
    ax.set_ylim(0, max_t * 1.38)
    ax.legend(loc="upper center", ncol=4, fontsize=7.6, frameon=True)
    ax.set_axisbelow(True)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "repl_time_compare.pdf")
    plt.close(fig)

    # 2. Hit rate comparison
    fig, ax = plt.subplots(figsize=(8.2, 4.0))
    for idx, pol in enumerate(POLICY_ORDER):
        vals = [float(lookup[(wl, pol)]["hit_rate_pct"]) for wl in workloads]
        bars = ax.bar(x + offsets[idx], vals, w, label=POLICY_LABELS[pol], color=POLICY_COLORS[pol], alpha=0.9)
        for b in bars:
            ax.text(b.get_x() + b.get_width() / 2, b.get_height() + 1.4,
                    f"{b.get_height():.1f}", ha="center", va="bottom", fontsize=6.6, rotation=90)

    ax.set_ylabel("Tỷ lệ trúng đệm Hit Rate (%)")
    ax.set_title("So sánh tỷ lệ Hit giữa các thuật toán thay thế (4KB 2-Way Set-Associative)")
    ax.set_xticks(x)
    ax.set_xticklabels([R_LABELS.get(wl, wl) for wl in workloads])
    ax.set_ylim(0, 134)
    ax.legend(loc="upper center", ncol=4, fontsize=7.6, frameon=True)
    ax.set_axisbelow(True)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "repl_hitrate_compare.pdf")
    plt.close(fig)


def main() -> None:
    nc_rows = load_csv(SIM_DIR / "results_cache_vs_nocache.csv")
    plot_cache_vs_nocache_time(nc_rows)
    plot_cache_vs_nocache_amat(nc_rows)
    plot_latency_sensitivity()

    repl_rows = load_csv(SIM_DIR / "results_replacement_compare.csv")
    plot_replacement_compare(repl_rows)
    print(f"Saved 5 PDF charts to {OUT_DIR}")


if __name__ == "__main__":
    main()
