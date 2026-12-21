from pathlib import Path
from io import StringIO
import urllib.request

import numpy as np
import pandas as pd
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs"
OUT.mkdir(exist_ok=True)

SERIES = {
    "real_gdp": "GDPC1",
    "cpi": "CPIAUCSL",
    "unemployment_rate": "UNRATE",
    "fed_funds_rate": "FEDFUNDS",
}


def download_fred_series(series_id: str) -> pd.Series:
    """Download one public FRED series as a dated pandas Series."""
    url = f"https://fred.stlouisfed.org/graph/fredgraph.csv?id={series_id}"
    with urllib.request.urlopen(url, timeout=30) as response:
        raw = response.read().decode("utf-8")
    frame = pd.read_csv(StringIO(raw), parse_dates=["observation_date"])
    value_col = next(col for col in frame.columns if col != "observation_date")
    values = pd.to_numeric(frame[value_col], errors="coerce")
    result = pd.Series(values.to_numpy(), index=frame["observation_date"], name=series_id)
    result = result.dropna()
    result.index.name = "date"
    return result


def build_dataset() -> pd.DataFrame:
    raw = {name: download_fred_series(code) for name, code in SERIES.items()}

    # Convert monthly series to quarterly averages; GDP is already quarterly.
    monthly = pd.concat(
        [raw["cpi"], raw["unemployment_rate"], raw["fed_funds_rate"]], axis=1
    ).resample("QE").mean()
    gdp = raw["real_gdp"].resample("QE").last().rename("real_gdp")

    data = pd.concat([gdp, monthly], axis=1).sort_index()
    data = data.loc[data.index >= "2000-01-01"].copy()

    # Quarterly percentage changes; CPI inflation is annualized q/q.
    data["gdp_growth_pct"] = data["real_gdp"].pct_change() * 100
    data["inflation_annualized_pct"] = (
        data["cpi"].pct_change() * 100 * 4
    )
    data = data.dropna()
    data.index.name = "quarter"
    return data


def main() -> None:
    data = build_dataset()
    data.to_csv(OUT / "economic_indicators.csv")

    variables = [
        "gdp_growth_pct",
        "inflation_annualized_pct",
        "unemployment_rate",
        "fed_funds_rate",
    ]
    data[variables].describe().T.to_csv(OUT / "descriptive_statistics.csv")
    data[variables].corr().to_csv(OUT / "correlation_matrix.csv")

    plt.figure(figsize=(10, 5))
    plt.plot(data.index, data["gdp_growth_pct"], label="Real GDP growth (q/q, %)")
    plt.plot(
        data.index,
        data["inflation_annualized_pct"],
        label="CPI inflation (annualized q/q, %)",
        alpha=0.8,
    )
    plt.axhline(0, linewidth=0.8)
    plt.title("US GDP Growth and CPI Inflation")
    plt.xlabel("Quarter")
    plt.ylabel("Percent")
    plt.legend()
    plt.tight_layout()
    plt.savefig(OUT / "gdp_inflation.png", dpi=160)
    plt.close()

    plt.figure(figsize=(10, 5))
    plt.plot(data.index, data["unemployment_rate"], label="Unemployment rate (%)")
    plt.plot(data.index, data["fed_funds_rate"], label="Federal funds rate (%)")
    plt.title("US Unemployment and Federal Funds Rate")
    plt.xlabel("Quarter")
    plt.ylabel("Percent")
    plt.legend()
    plt.tight_layout()
    plt.savefig(OUT / "unemployment_interest_rate.png", dpi=160)
    plt.close()

    print(f"Analysis complete. {len(data)} quarterly observations saved to {OUT}")


if __name__ == "__main__":
    main()
