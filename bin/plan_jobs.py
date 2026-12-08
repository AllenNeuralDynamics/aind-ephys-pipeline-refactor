#!/usr/bin/env python
# job planning step of the AIND ephys pipeline: one sample sheet row -> its jobs
# MIT License, Copyright (c) 2023 Allen Institute for Neural Dynamics (see LICENSE at the repository root)
# Inputs are passed as arguments (staged by Nextflow in the task directory); outputs are written there.
#
# Opens the row's stream in place (metadata and timestamps only, no traces), slices it to the row's interval and splits
# it into one job per recording segment and shank (bin/recording_jobs.py). Each job is written as
# job_<recording>.json; the workflow runs preprocessing and every following step once per job, in parallel.
import exit_codes
import argparse
import json
import logging
import sys
import warnings
from pathlib import Path

warnings.filterwarnings("ignore")

from spikeinterface.core.core_tools import SIJsonEncoder

from recording_jobs import make_jobs


def value(text):
    """A parameter value as given on the command line: null, true/false, a number, or text."""
    if text == "null":
        return None
    if text in ("true", "false"):
        return text == "true"
    for number in (int, float):
        try:
            return number(text)
        except ValueError:
            pass
    return text


cli = argparse.ArgumentParser(description="job planning step of the AIND ephys pipeline", allow_abbrev=False)
cli.add_argument("--session", dest="session", required=True)
# the sample sheet row: its stream (a Zarr read in place) and the interval to work on
cli.add_argument("--id", dest="id", required=True)
cli.add_argument("--format", dest="format", required=True, choices=["aind", "spikeglx", "openephys", "nwb"])
cli.add_argument("--zarr", dest="zarr", required=True)              # the stream's Zarr (AIND, or written by convert_to_zarr.py)
cli.add_argument("--lfp", dest="lfp", type=value, required=True)    # its LFP Zarr, or null (AIND: the -LFP sibling if it exists)
cli.add_argument("--session-name", dest="session_name", required=True)   # used when there is no data_description.json
cli.add_argument("--start", dest="start", type=value, required=True)     # seconds, or null: from the start
cli.add_argument("--end", dest="end", type=value, required=True)         # seconds, or null: to the end
# splitting the row into jobs (one per recording segment and shank; defaults in nextflow.config)
cli.add_argument("--split_segments", type=value, required=True)
cli.add_argument("--split_groups", type=value, required=True)
cli.add_argument("--skip_timestamps_check", type=value, required=True)
cli_args = cli.parse_args()

results_folder = Path(".")


def run() -> None:
    """Entrypoint for the job planning step."""
    logging.basicConfig(level="INFO", stream=sys.stdout, format="%(message)s")

    session_folder = Path(cli_args.session)
    ecephys_session_folder = (
        session_folder if session_folder.is_dir() and "ecephys" in session_folder.name.lower()
        or "behavior" in session_folder.name.lower() else None
    )

    session_name = cli_args.session_name
    if ecephys_session_folder is not None and (ecephys_session_folder / "data_description.json").is_file():
        with open(ecephys_session_folder / "data_description.json", "r") as f:
            session_name = json.load(f)["name"]
    logging.info(f"Opening {cli_args.id} ({cli_args.format}): {cli_args.zarr}")
    logging.info(f"\tSession name: {session_name}")
    logging.info(f"\tINTERVAL: {cli_args.start} - {cli_args.end} s")
    jobs = make_jobs(
        cli_args.id, cli_args.format, cli_args.zarr, cli_args.lfp, cli_args.start, cli_args.end,
        session_name=session_name,
        # the staged session metadata folder, read by the NWB step (none for data without metadata files)
        input_folder=cli_args.session if session_folder.is_dir() else None,
        split_segments=cli_args.split_segments, split_groups=cli_args.split_groups,
        skip_timestamps_check=cli_args.skip_timestamps_check,
    )
    for job in jobs:
        with open(results_folder / f"job_{job['recording_name']}.json", "w") as f:
            json.dump(job, f, indent=4, cls=SIJsonEncoder)
    logging.info(f"{len(jobs)} jobs")


if __name__ == "__main__":
    # the failure becomes the exit code that tells Nextflow whether to retry (bin/exit_codes.py, conf/base.config)
    exit_codes.run(run)
