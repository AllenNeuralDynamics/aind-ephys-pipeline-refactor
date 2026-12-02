# Recording jobs of one sample sheet row, used by preprocessing.py
# MIT License, Copyright (c) 2023 Allen Institute for Neural Dynamics (see LICENSE at the repository root)
#
# A row's stream is a Zarr read in place: the AIND stream itself (s3://.../ecephys_compressed/<stream>.zarr), or the
# Zarr that convert_to_zarr.py wrote for a SpikeGLX, Open Ephys or NWB row. make_jobs() slices it to the row's
# interval and splits it into one job per recording segment and per shank (channel group); each job is processed in
# parallel by the steps after preprocessing.
import exit_codes
import logging
from pathlib import Path

import numpy as np
import probeinterface as pi
import spikeinterface as si

ACCEPTED_NEGATIVE_DEVIATION_MS = 0.2  # we allow for small negative timestamps diff glitches
MAX_NUM_NEGATIVE_TIMESTAMPS = 10  # maximum number of negative timestamps allowed below the accepted deviation
ABS_MAX_TIMESTAMPS_DEVIATION_MS = 2  # absolute maximum deviation allowed for timestamps (also positive)
MAX_PERCENT_ZERO_TIMESTAMPS_DIFF = 0.02  # percent of zero timestamps diff allowes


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
    """Probe from the AIND session's Open Ephys settings (ecephys_clipped/), read from S3, when the probe has no name."""
    import s3fs

    fs = s3fs.S3FileSystem()
    clipped_folder = zarr_url.split("/ecephys_compressed/")[0] + "/ecephys_clipped"
    experiment_folder = exit_codes.retry_transient(fs.glob, f"{clipped_folder}/**/{experiment_name}", what="listing ecephys_clipped")[0]
    record_node_folder = experiment_folder.rsplit("/", 1)[0]
    settings_name = "settings.xml" if experiment_number == 1 else f"settings_{experiment_number}.xml"
    local_settings = Path(settings_name)
    exit_codes.retry_transient(fs.get, f"{record_node_folder}/{settings_name}", str(local_settings), what=f"downloading {settings_name}")
    return pi.read_openephys(local_settings, stream_name=openephys_stream_name)


def timestamps_problem(recording):
    """Why the recording's timestamps cannot be used (None when they are fine)."""
    # timestamps should be monotonically increasing, but we allow for small glitches
    for segment_index in range(recording.get_num_segments()):
        times = recording.get_times(segment_index=segment_index)
        times_diff_ms = np.diff(times) * 1000
        num_negative_times = np.sum(times_diff_ms < -ACCEPTED_NEGATIVE_DEVIATION_MS)
        if num_negative_times > MAX_NUM_NEGATIVE_TIMESTAMPS:
            return f"too many negative timestamps diffs below {ACCEPTED_NEGATIVE_DEVIATION_MS}: {num_negative_times}"
        max_time_diff_ms = np.max(np.abs(times_diff_ms))
        if max_time_diff_ms > ABS_MAX_TIMESTAMPS_DEVIATION_MS:
            return f"too large time diff deviation: {max_time_diff_ms} ms"
        num_zero_diffs = np.sum(times_diff_ms == 0)
        if num_zero_diffs >= MAX_PERCENT_ZERO_TIMESTAMPS_DIFF * len(times_diff_ms):
            return f"too many zero diffs: {num_zero_diffs}/{len(times_diff_ms)}"
    return None


def make_jobs(row_id, input_format, zarr, lfp, start, end, session_name, input_folder,
              split_segments=True, split_groups=True, skip_timestamps_check=False):
    """
    The jobs of one sample sheet row: one per recording segment (split_segments) and shank (split_groups).

    zarr / lfp: the stream's Zarr and its LFP Zarr (lfp None: for AIND rows, the sibling `-LFP` stream is used when it
    exists). start / end: seconds to keep from each segment (None: from the start / to the end; converted rows are
    already sliced). Each job is a dict: session_name, recording_name, recording_dict (absolute paths, so it resolves
    in any task), recording_lfp_dict (when there is an LFP stream), skip_times, duration, sliced, input_folder (the
    staged session metadata folder, read by the NWB step).
    """
    zarr = str(zarr).rstrip("/")
    if start is not None and end is not None and start >= end:
        raise exit_codes.InputError(f"{row_id}: start ({start} s) must be before end ({end} s)")

    # stream name: AIND {experiment_name}_{openephys_stream_name}.zarr; converted rows <block/experiment>_<stream>.zarr
    full_stream_name = zarr.rsplit("/", 1)[-1][: -len(".zarr")]
    recording_name = f"{full_stream_name}_recording"

    # the stream is read in place: only the chunks a step touches are fetched
    try:
        recording = exit_codes.retry_transient(si.read_zarr, zarr, what=f"opening {full_stream_name}")
    except ValueError as e:
        if "does not exist" in str(e):
            raise exit_codes.InputError(f"{row_id}: the stream {zarr} does not exist") from e
        raise
    if not recording.has_probe():
        raise exit_codes.InputError(f"{row_id}: {full_stream_name} has no probe information")

    updated_probe = None
    if input_format == "aind":
        experiment_name = full_stream_name.split("_")[0]
        experiment_number = int(experiment_name.replace("experiment", ""))
        openephys_stream_name = "_".join(full_stream_name.split("_")[1:])
        if any(x in openephys_stream_name for x in ("NI-DAQ", "LFP", "Rhythm")):
            raise exit_codes.InputError(f"{row_id}: {full_stream_name} is not an AP stream (NI-DAQ, LFP and Rhythm streams are not sorted)")
        # Fix probe information in case of missing names
        probes_info = recording.get_annotation("probes_info")
        if probes_info is not None and len(probes_info) == 1 and probes_info[0]["name"] == "":
            logging.info(
                f"\tProbe name is missing for {experiment_name} - {openephys_stream_name}! "
                "Parsing Open Ephys settings to load up-to-date probe info"
            )
            updated_probe = probe_from_settings(zarr, experiment_name, experiment_number, openephys_stream_name)
            recording.set_probe(updated_probe)   # in place (SpikeInterface >= 0.105)
        if lfp is None and "AP" in openephys_stream_name:
            lfp = zarr.rsplit("/", 1)[0] + "/" + full_stream_name.replace("AP", "LFP") + ".zarr"

    # the associated LF stream (if available)
    recording_lfp = None
    if lfp is not None:
        try:
            recording_lfp = exit_codes.retry_transient(si.read_zarr, lfp)
            if updated_probe is not None:
                recording_lfp.set_probe(updated_probe)
        except Exception as e:
            exit_codes.raise_if_retryable(e)   # out of memory / S3 errors: fail the task so Nextflow retries it
            logging.info(f"\tNo LFP stream found for {full_stream_name}")
    has_lfp = recording_lfp is not None

    # the interval to work on
    sliced = start is not None or end is not None
    if sliced:
        recording = slice_segments(recording, start, end)
        if has_lfp:
            recording_lfp = slice_segments(recording_lfp, start, end)

    if split_segments:
        recordings = si.split_recording(recording)
        recordings_lfp = si.split_recording(recording_lfp) if has_lfp else None
    else:
        recordings = [recording]
        recordings_lfp = [recording_lfp] if has_lfp else None

    jobs = []
    for recording_index, recording in enumerate(recordings):
        recording_name_segment = f"{recording_name}{recording_index + 1}" if split_segments else recording_name
        if has_lfp:
            recording_lfp = recordings_lfp[recording_index]

        skip_times = False
        if not skip_timestamps_check:
            problem = timestamps_problem(recording)
            if problem is not None:
                logging.info(f"\t{recording_name_segment}: resetting timestamps: {problem}")
                recording.reset_times()
                skip_times = True

        duration = np.round(recording.get_total_duration(), 2)

        # If multiple channel groups (shanks), process them in parallel
        # a group name of None means the recording is not split
        if split_groups and len(np.unique(recording.get_channel_groups())) > 1:
            groups = recording.split_by("group")
            groups_lfp = {}
            if has_lfp:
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
            groups_lfp = {None: recording_lfp} if has_lfp else {}

        for group_name, recording_group in groups.items():
            recording_name_group = (
                f"{recording_name_segment}_group{group_name}" if group_name is not None else recording_name_segment
            )
            job = dict(
                session_name=session_name,
                recording_name=str(recording_name_group),
                recording_dict=recording_group.to_dict(recursive=True),
                skip_times=skip_times,
                duration=duration,
                sliced=sliced,
                input_folder=None if input_folder is None else str(input_folder),
            )
            if group_name in groups_lfp:
                job["recording_lfp_dict"] = groups_lfp[group_name].to_dict(recursive=True)
            logging.info(
                f"\t{recording_name_group}\n\t\tDuration: {duration} s - "
                f"Num. channels: {recording_group.get_num_channels()}" + (" (with LFP stream)" if group_name in groups_lfp else "")
            )
            jobs.append(job)
    return jobs
