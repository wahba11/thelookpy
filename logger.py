"""
logger.py - TheLook E-commerce project
=======================================
Use this at the top of thelookpy.ipynb (or any .py file in the project)
so every run writes the same log file automatically.

Usage in a notebook, first cell:
    from logger import get_logger, log_dataframe_summary

    logger = get_logger()
    logger.info("Loading distribution_centers.csv")
    df_distr = pd.read_csv("data/distribution_centers.csv")
    log_dataframe_summary(logger, "distribution_centers", df_distr)

The log is written to:
    logs/thelookpy.log

That folder is ignored by git (see .gitignore), so the log is
generated locally and is NOT committed by accident. The checked-in
thelookpy.log in the repo root is a snapshot of the last verified run.
"""

import logging
from pathlib import Path

LOG_DIR = Path(__file__).parent / "logs"
LOG_FILE = LOG_DIR / "thelookpy.log"


def get_logger(name: str = "thelookpy") -> logging.Logger:
    """Create (or reuse) a logger that writes to logs/thelookpy.log
    and to the console, with timestamps."""
    LOG_DIR.mkdir(parents=True, exist_ok=True)

    logger = logging.getLogger(name)
    logger.setLevel(logging.INFO)

    # Avoid adding the same handlers twice when re-running a notebook cell
    if logger.handlers:
        return logger

    formatter = logging.Formatter(
        "%(asctime)s | %(levelname)-7s | %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
    )

    file_handler = logging.FileHandler(LOG_FILE, encoding="utf-8")
    file_handler.setFormatter(formatter)

    console_handler = logging.StreamHandler()
    console_handler.setFormatter(formatter)

    logger.addHandler(file_handler)
    logger.addHandler(console_handler)
    logger.propagate = False
    return logger


def log_dataframe_summary(logger: logging.Logger, name: str, df) -> None:
    """Log shape, columns, nulls and duplicates for one DataFrame.
    This replaces the scattered .info() / .shape / .isnull() prints
    in the notebook with one consistent log entry."""
    logger.info(f"{name}: shape={df.shape}")
    logger.info(f"{name}: columns={list(df.columns)}")
    logger.info(f"{name}: nulls={df.isnull().sum().to_dict()}")
    logger.info(f"{name}: duplicated_rows={int(df.duplicated().sum())}")
    logger.info(f"{name}: memory_usage={df.memory_usage(deep=True).sum():,} bytes")


def log_date_range(logger: logging.Logger, name: str, df, column: str) -> None:
    """Log min / max of a datetime column after conversion."""
    series = df[column]
    logger.info(f"{name}.{column}: dtype={series.dtype} | "
                f"min={series.min()} | max={series.max()} | "
                f"non_null={int(series.notna().sum())}")


def log_upload(logger: logging.Logger, table: str, df_len: int, sql_count: int) -> None:
    """Log one SQL upload result and warn if the counts do not match."""
    logger.info(f"{table}: df={df_len:,} | sql={sql_count:,}")
    if df_len != sql_count:
        logger.warning(f"{table}: COUNT MISMATCH! df={df_len:,} sql={sql_count:,}")
    else:
        logger.info(f"{table}: upload verified - counts match")


if __name__ == "__main__":
    # Quick test: python logger.py
    log = get_logger()
    log.info("TheLook logger test - logging works")
    print(f"Log file: {LOG_FILE}")
