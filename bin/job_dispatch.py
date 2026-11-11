#!/usr/bin/env python
# job_dispatch step of the AIND ephys pipeline
# MIT License, Copyright (c) 2023 Allen Institute for Neural Dynamics (see LICENSE at the repository root)
# One sample sheet row: a Zarr stream read in place (s3://) and the interval to work on. Writes the job(s) for it
# into the task directory; the session's metadata files are staged in --session.
import warnings

warnings.filterwarnings("ignore")
warnings.filterwarnings("ignore", category=DeprecationWarning)

# GENERAL IMPORTS
import argparse
import sys
import numpy as np
from pathlib import Path
import json
import logging


# SPIKEINTERFACE
import spikeinterface as si

from spikeinterface.core.core_tools import SIJsonEncoder

import probeinterface as pi

ACCEPTED_NEGATIVE_DEVIATION_MS = 0.2  # we allow for small negative timestamps diff glitches
MAX_NUM_NEGATIVE_TIMESTAMPS = 10  # maximum number of negative timestamps allowed below the accepted deviation
ABS_MAX_TIMESTAMPS_DEVIATION_MS = 2  # absolute maximum deviation allowed for timestamps (also positive)
MAX_PERCENT_ZERO_TIMESTAMPS_DIFF = 0.02  # percent of zero timestamps diff allowes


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


cli = argparse.ArgumentParser(description="job_dispatch step of the AIND ephys pipeline", allow_abbrev=False)
cli.add_argument("--session", dest="session", required=True)   # the session's metadata files (staged)
# the sample sheet row
cli.add_argument("--id", dest="id", required=True)
cli.add_argument("--zarr", dest="zarr", required=True)          # s3://<session>/.../ecephys_compressed/<stream>.zarr
cli.add_argument("--start", dest="start", type=value, required=True)   # seconds, or null: from the start
cli.add_argument("--end", dest="end", type=value, required=True)       # seconds, or null: to the end
# step parameters: one flag per value (defaults in nextflow.config)
cli.add_argument("--split_segments", type=value, required=True)
cli.add_argument("--split_groups", type=value, required=True)
cli.add_argument("--skip_timestamps_check", type=value, required=True)
cli_args = cli.parse_args()

# Nextflow stages every input into the task directory; outputs are written there too
data_folder = Path(".")
results_folder = Path(".")


def slice_segments(recording, start, end):
    """The recording cut to [start, end] seconds from the start of each segment (None: from the start / to the end)."""
    sliced = []
    for segment in si.split_recording(recording):
        fs = segment.sampling_frequency
        num_samples = segment.get_num_samples()
        start_frame = 0 if start is None else min(int(start * fs), num_samples)
        end_frame = num_samples if end is None else min(int(end * fs), num_samples)
        sliced.append(segment.frame_slice(start_frame=start_frame, end_frame=end_frame))
    return si.append_recordings(sliced)


def probe_from_settings(zarr_url, experiment_name, experiment_number, openephys_stream_name):
    """Probe from the session's Open Ephys settings (ecephys_clipped/), read from S3, when the stream's probe has no name."""
    import s3fs

    fs = s3fs.S3FileSystem()
    clipped_folder = zarr_url.split("/ecephys_compressed/")[0] + "/ecephys_clipped"
    experiment_folder = fs.glob(f"{clipped_folder}/**/{experiment_name}")[0]
    record_node_folder = experiment_folder.rsplit("/", 1)[0]
    settings_name = "settings.xml" if experiment_number == 1 else f"settings_{experiment_number}.xml"
    local_settings = Path(settings_name)
    fs.get(f"{record_node_folder}/{settings_name}", str(local_settings))
    return pi.read_openephys(local_settings, stream_name=openephys_stream_name)


def run() -> None:
    """Entrypoint for the job dispatch step."""
    SPLIT_SEGMENTS = cli_args.split_segments
    SPLIT_GROUPS = cli_args.split_groups
    SKIP_TIMESTAMPS_CHECK = cli_args.skip_timestamps_check
    ZARR = cli_args.zarr.rstrip("/")
    START, END = cli_args.start, cli_args.end

    logging.basicConfig(level="INFO", stream=sys.stdout, format="%(message)s")

    logging.info("Begin processing...", extra={"event_type": "stage_start"})
    logging.info(f"Running job dispatch for {cli_args.id}:")
    logging.info(f"\tZARR: {ZARR}")
    logging.info(f"\tINTERVAL: {START} - {END} s")
    logging.info(f"\tSPLIT SEGMENTS: {SPLIT_SEGMENTS}")
    logging.info(f"\tSPLIT GROUPS: {SPLIT_GROUPS}")
    logging.info(f"\tSKIP TIMESTAMPS CHECK: {SKIP_TIMESTAMPS_CHECK}")
    if START is not None and END is not None and START >= END:
        raise ValueError(f"{cli_args.id}: start ({START} s) must be before end ({END} s)")

    # session name from the session's data_description.json (staged with the metadata files)
    session_folder = Path(cli_args.session)
    session_name = None
    if (session_folder / "data_description.json").is_file():
        with open(session_folder / "data_description.json", "r") as f:
            session_name = json.load(f)["name"]
    logging.info(f"\tSession name: {session_name}")

    # stream name is organized as: {experiment_name}_{openephys_stream_name}.zarr
    full_stream_name = ZARR.rsplit("/", 1)[1][: -len(".zarr")]
    experiment_name = full_stream_name.split("_")[0]
    experiment_number = int(experiment_name.replace("experiment", ""))
    openephys_stream_name = "_".join(full_stream_name.split("_")[1:])
    if "NI-DAQ" in openephys_stream_name or "LFP" in openephys_stream_name or "Rhythm" in openephys_stream_name:
        raise ValueError(f"{cli_args.id}: {full_stream_name} is not an AP stream (NI-DAQ, LFP and Rhythm streams are not sorted)")
    recording_name = f"{full_stream_name}_recording"

    # the stream is read in place: only the chunks a step touches are fetched
    recording = si.read_zarr(ZARR)
    if not recording.has_probe():
        raise ValueError(f"{cli_args.id}: {full_stream_name} has no probe information")

    # Fix probe information in case of missing names
    updated_probe = None
    probes_info = recording.get_annotation("probes_info")
    if probes_info is not None and len(probes_info) == 1 and probes_info[0]["name"] == "":
        logging.info(
            f"\tProbe name is missing for {experiment_name} - {openephys_stream_name}! "
            "Parsing Open Ephys settings to load up-to-date probe info"
        )
        updated_probe = probe_from_settings(ZARR, experiment_name, experiment_number, openephys_stream_name)
        recording.set_probe(updated_probe)

    # the associated LF stream (if available)
    recording_lfp = None
    if "AP" in openephys_stream_name:
        lfp_zarr = ZARR.rsplit("/", 1)[0] + "/" + full_stream_name.replace("AP", "LFP") + ".zarr"
        try:
            recording_lfp = si.read_zarr(lfp_zarr)
            if updated_probe is not None:
                recording_lfp.set_probe(updated_probe)
        except Exception:
            logging.info(f"\tNo LFP stream found for {openephys_stream_name}")
    HAS_LFP = recording_lfp is not None

    # the interval to work on
    SLICED = START is not None or END is not None
    if SLICED:
        recording = slice_segments(recording, START, END)
        if HAS_LFP:
            recording_lfp = slice_segments(recording_lfp, START, END)

    if not SPLIT_SEGMENTS:
        recordings = [recording]
        recordings_lfp = [recording_lfp] if HAS_LFP else None
    else:
        recordings = si.split_recording(recording)
        recordings_lfp = si.split_recording(recording_lfp) if HAS_LFP else None

    job_dict_list = []
    logging.info("Recording to be processed in parallel:")
    for recording_index, recording in enumerate(recordings):
        if SPLIT_SEGMENTS:
            recording_name_segment = f"{recording_name}{recording_index + 1}"
        else:
            recording_name_segment = f"{recording_name}"

        if HAS_LFP:
            recording_lfp = recordings_lfp[recording_index]

        # timestamps should be monotonically increasing, but we allow for small glitches
        skip_times = False
        skip_times_msg = ""
        if not SKIP_TIMESTAMPS_CHECK:
            for segment_index in range(recording.get_num_segments()):
                times = recording.get_times(segment_index=segment_index)
                times_diff_ms = np.diff(times) * 1000
                num_negative_times = np.sum(times_diff_ms < -ACCEPTED_NEGATIVE_DEVIATION_MS)

                # Check for negative timestamps
                if num_negative_times > MAX_NUM_NEGATIVE_TIMESTAMPS:
                    skip_times_msg = (
                        f"too many negative timestamps diffs below {ACCEPTED_NEGATIVE_DEVIATION_MS}: {num_negative_times}"
                    )
                    skip_times = True
                    break
                # Check for max timestamp gaps
                max_time_diff_ms = np.max(np.abs(times_diff_ms))
                if max_time_diff_ms > ABS_MAX_TIMESTAMPS_DEVIATION_MS:
                    skip_times_msg = f"too large time diff deviation: {max_time_diff_ms} ms"
                    skip_times = True
                    break
                # Check for 0 timestamps diff
                num_zero_diffs = np.sum(times_diff_ms == 0)
                if num_zero_diffs >= MAX_PERCENT_ZERO_TIMESTAMPS_DIFF * len(times_diff_ms):
                    skip_times_msg = f"too many zero diffs: {num_zero_diffs}/{len(times_diff_ms)}"
                    skip_times = True
                    break

        if skip_times:
            recording.reset_times()

        duration = np.round(recording.get_total_duration(), 2)

        # If multiple channel groups, process in parallel
        # a group name of None means the recording is not split
        if SPLIT_GROUPS and len(np.unique(recording.get_channel_groups())) > 1:
            groups = recording.split_by("group")
            groups_lfp = {}
            if HAS_LFP:
                groups_lfp = recording_lfp.split_by("group")
                # AP and LFP are the same physical channels, so their groups should match.
                # If they don't, we drop the LFP stream for the groups that are missing.
                missing_lfp_groups = set(groups) - set(groups_lfp)
                if missing_lfp_groups:
                    logging.warning(
                        f"\t{recording_name_segment}: AP and LFP channel groups differ - "
                        f"skipping LFP stream for group(s) {sorted(missing_lfp_groups)}"
                    )
        else:
            groups = {None: recording}
            groups_lfp = {None: recording_lfp} if HAS_LFP else {}

        for group_name, recording_group in groups.items():
            if group_name is not None:
                recording_name_group = f"{recording_name_segment}_group{group_name}"
            else:
                recording_name_group = recording_name_segment
            # the stream is on S3, so the recording dicts hold its absolute s3:// URL
            job_dict = dict(
                session_name=session_name,
                recording_name=str(recording_name_group),
                recording_dict=recording_group.to_dict(recursive=True, relative_to=data_folder),
                skip_times=skip_times,
                duration=duration,
                input_folder=str(session_folder),
                sliced=SLICED,
            )
            rec_str = (
                f"\t{recording_name_group}\n\t\tDuration: {duration} s - "
                f"Num. channels: {recording_group.get_num_channels()}"
            )
            if group_name in groups_lfp:
                job_dict["recording_lfp_dict"] = groups_lfp[group_name].to_dict(
                    recursive=True, relative_to=data_folder
                )
                rec_str += f" (with LFP stream)"
            logging.info(rec_str)
            if skip_times:
                logging.info(f"\t\tResetting timestamps: {skip_times_msg}")
            job_dict_list.append(job_dict)

    # job files are named after the sample sheet row: job_<id>[_<n>].json
    for i, job_dict in enumerate(job_dict_list):
        job_name = f"job_{cli_args.id}" if len(job_dict_list) == 1 else f"job_{cli_args.id}_{i}"
        with open(results_folder / f"{job_name}.json", "w") as f:
            json.dump(job_dict, f, indent=4, cls=SIJsonEncoder)
    logging.info(f"Generated {len(job_dict_list)} job config files")
    logging.info("Pipeline stage completed", extra={"event_type": "stage_complete"})


if __name__ == "__main__":
    try:
        run()
    except Exception as e:
        logging.exception("Pipeline stage failed", extra={"event_type": "stage_error"})
        raise
