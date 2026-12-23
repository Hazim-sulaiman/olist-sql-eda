"""Render SVG charts from results/*.csv into reports/figures/.

Usage (from the repository root, after build_database.py):
    python scripts/make_charts.py
"""
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
RESULTS = ROOT / "results"
FIGURES = ROOT / "reports" / "figures"
COLOR = "#4C78A8"
ACCENT = "#E45756"

plt.rcParams.update({
    "figure.facecolor": "white", "axes.facecolor": "white",
    "axes.edgecolor": "#666666", "font.size": 10,
})


def save(fig, name):
    FIGURES.mkdir(parents=True, exist_ok=True)
    fig.tight_layout()
    fig.savefig(FIGURES / name, format="svg")
    plt.close(fig)
    print(f"reports/figures/{name}")


def monthly_revenue():
    df = pd.read_csv(RESULTS / "monthly_sales.csv", parse_dates=["month"])
    # Reliable window only: 2016 is a stub, Sep-Oct 2018 are incomplete.
    df = df[(df.month >= "2017-01-01") & (df.month <= "2018-08-01")]
    fig, ax = plt.subplots(figsize=(10, 4.6))
    ax.bar(df.month, df.revenue_brl / 1e6, width=24, color=COLOR)
    ax.set_ylabel("Revenue (R$ millions)")
    ax.set_title("Monthly revenue, Jan 2017 - Aug 2018 (complete months)")
    ax.tick_params(axis="x", rotation=45)
    save(fig, "monthly_revenue.svg")


def top_categories():
    df = pd.read_csv(RESULTS / "top_categories.csv").head(10).iloc[::-1]
    fig, ax = plt.subplots(figsize=(9, 5))
    ax.barh(df.category, df.revenue_brl / 1e6, color=COLOR)
    ax.set_xlabel("Revenue (R$ millions)")
    ax.set_title("Top 10 product categories by revenue")
    save(fig, "top_categories.svg")


def delay_vs_score():
    df = pd.read_csv(RESULTS / "delay_vs_review_score.csv")
    fig, ax = plt.subplots(figsize=(9, 4.6))
    colors = [ACCENT if "late" in b else COLOR for b in df.delay_band]
    ax.bar(df.delay_band, df.avg_review_score, color=colors)
    ax.set_ylim(0, 5)
    ax.set_ylabel("Average review score (1-5)")
    ax.set_title("Review score falls as delivery slips past the estimate")
    ax.tick_params(axis="x", rotation=25)
    for x, y in enumerate(df.avg_review_score):
        ax.text(x, y + 0.08, f"{y:.2f}", ha="center", fontsize=9)
    save(fig, "delay_vs_review_score.svg")


def orders_by_state():
    df = pd.read_csv(RESULTS / "orders_by_state.csv").head(10)
    fig, ax = plt.subplots(figsize=(9, 4.6))
    ax.bar(df.state, df.pct_of_revenue, color=COLOR)
    ax.set_ylabel("% of revenue")
    ax.set_xlabel("Customer state")
    ax.set_title("Revenue share by customer state (top 10)")
    save(fig, "revenue_by_state.svg")


if __name__ == "__main__":
    monthly_revenue()
    top_categories()
    delay_vs_score()
    orders_by_state()
