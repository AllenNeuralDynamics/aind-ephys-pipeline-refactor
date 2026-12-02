#!/usr/bin/env python
# convert step of the AIND ephys pipeline
# MIT License, Copyright (c) 2023 Allen Institute for Neural Dynamics (see LICENSE at the repository root)
# One sample sheet row of a format that cannot be read in place (SpikeGLX, Open Ephys, NWB): the row's stream, sliced to
# its interval, is written once as a compressed Zarr (ap/<name>.zarr, and its LFP stream as lfp/<name>.zarr), which
# every following step reads in place like an AIND stream. The readers are those of the original job dispatch step.
import exit_codes
import warnings

warnings.filterwarnings("ignore")

import argparse
import logging
import sys
from pathlib import Path

import numpy as np
import probeinterface as pi
import spikeinterface as si
import spikeinterface.extractors as se

from recording_jobs import slice_segments


def value(text):
    """A value as given on the command line: null, true/false, a number, or text."""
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


cli = argparse.ArgumentParser(description="convert step of the AIND ephys pipeline", allow_abbrev=False)
cli.add_argument("--id", dest="id", required=True)
cli.add_argument("--format", dest="format", required=True, choices=["spikeglx", "openephys", "nwb"])
cli.add_argument("--input", dest="input", required=True)                  # the staged folder (SpikeGLX, Open Ephys) or file (NWB)
cli.add_argument("--stream", dest="stream", type=value, required=True)   # SpikeGLX stream, Open Ephys <experiment>_<stream>, NWB series, or null
cli.add_argument("--start", dest="start", type=value, required=True)     # seconds, or null: from the start
cli.add_argument("--end", dest="end", type=value, required=True)         # seconds, or null: to the end
cli.add_argument("--n-jobs", dest="n_jobs", type=int, required=True)     # the task's CPUs (Nextflow task.cpus)
cli_args = cli.parse_args()


def read_spikeglx(folder, stream):
    """The SpikeGLX stream (e.g. imec0.ap) and its LF stream when there is one; name block0_<stream>."""
    stream_names, _ = se.get_neo_streams("spikeglx", folder)
    if stream not in stream_names:
        raise exit_codes.InputError(f"{cli_args.id}: stream {stream} not found in {folder}; available: {stream_names}")
    recording = se.read_spikeglx(folder, stream_name=stream)
    recording_lfp = None
    if "ap" in stream:
        stream_lf = stream.replace("ap", "lf")
        if stream_lf in stream_names:
            recording_lfp = se.read_spikeglx(folder, stream_name=stream_lf)
    return f"block0_{stream}", recording, recording_lfp


def read_openephys(folder, stream):
    """The Open Ephys stream given as <experiment>_<stream> and its LFP stream; name <experiment>_<stream>."""
    record_nodes = [p for p in [folder] if p.match("Record Node*")] + list(folder.rglob("Record Node*"))
    openephys_folders = sorted({p.parent for p in record_nodes if p.is_dir()})
    if len(openephys_folders) != 1:
        raise exit_codes.InputError(f"{cli_args.id}: expected one Open Ephys folder (holding Record Node*) in {folder}, found {len(openephys_folders)}")
    openephys_folder = openephys_folders[0]
    experiment_name = stream.split("_")[0]
    stream_name = "_".join(stream.split("_")[1:])
    stream_names, _ = se.get_neo_streams("openephysbinary", openephys_folder)
    if stream_name not in stream_names:
        raise exit_codes.InputError(f"{cli_args.id}: stream {stream_name} not found in {openephys_folder}; available: {stream_names}")

    # map the experiment name (experiment1, ...) to its block index
    rec_test = se.read_openephys(openephys_folder, block_index=0, stream_name=stream_names[0])
    record_node = list(rec_test.neo_reader.folder_structure.keys())[0]
    experiments = rec_test.neo_reader.folder_structure[record_node]["experiments"]
    experiment_names = [experiments[exp_id]["name"] for exp_id in sorted(experiments.keys())]
    if experiment_name not in experiment_names:
        raise exit_codes.InputError(f"{cli_args.id}: {experiment_name} not found in {openephys_folder}; available: {experiment_names}")
    block_index = experiment_names.index(experiment_name)

    recording = se.read_openephys(
        openephys_folder, load_sync_timestamps=True, stream_name=stream_name, block_index=block_index
    )
    if not recording.has_probe():
        raise exit_codes.InputError(f"{cli_args.id}: {stream} has no probe information")
    recording_lfp = None
    if "AP" in stream_name and stream_name.replace("AP", "LFP") in stream_names:
        recording_lfp = se.read_openephys(
            openephys_folder, stream_name=stream_name.replace("AP", "LFP"), block_index=block_index
        )
    return stream, recording, recording_lfp


def read_nwb(nwb_file, series):
    """The NWB electrical series (or the only acquisition series of at least 10 kHz) with its probe; name block0_<series>."""
    from spikeinterface.extractors.nwbextractors import NwbRecordingExtractor
    from pynwb import NWBHDF5IO

    available_series = NwbRecordingExtractor.fetch_available_electrical_series_paths(nwb_file)
    if series is not None and series not in available_series:
        raise exit_codes.InputError(f"{cli_args.id}: electrical series {series} not found in {nwb_file}; available: {available_series}")
    if series is None:
        candidates = []
        for path in available_series:
            if "acquisition" in path and se.read_nwb_recording(nwb_file, electrical_series_path=path).sampling_frequency >= 10000:
                candidates.append(path)
        if len(candidates) != 1:
            raise exit_codes.InputError(f"{cli_args.id}: give the electrical series in the stream column; acquisition series of at least 10 kHz: {candidates}")
        series = candidates[0]
    recording = se.read_nwb_recording(nwb_file, electrical_series_path=series)
    if not recording.has_channel_location():
        raise exit_codes.InputError(f"{cli_args.id}: {series} has no probe information (channel locations)")

    # the probe from the NWB electrode groups and their device
    group_names = np.unique(recording.get_channel_groups())
    with NWBHDF5IO(str(nwb_file), "r", load_namespaces=True) as io:
        nwbfile = io.read()
        devices = {nwbfile.electrode_groups[group_name].device for group_name in group_names}
        if len(devices) != 1:
            raise exit_codes.InputError(f"{cli_args.id}: {series} has several devices: {sorted(d.name for d in devices)}; expected one probe")
        device = devices.pop()
        locations_by_group = {group_name: nwbfile.electrode_groups[group_name].location for group_name in group_names}
    unique_locations = set(locations_by_group.values())

    probe = pi.Probe(ndim=2, si_units="um", name=device.name, manufacturer=device.manufacturer)
    probe.set_contacts(
        positions=recording.get_channel_locations(),
        shapes="circle",
        shape_params={"radius": 5},
        contact_ids=recording.get_channel_ids(),
    )
    probe.set_device_channel_indices(np.arange(recording.get_num_channels()))
    if len(group_names) > 1:
        probe.set_shank_ids(recording.get_channel_groups())
    if device.description is not None:
        probe.annotate(description=device.description)
    if len(unique_locations) == 1:
        probe.annotate(electrode_group_location=unique_locations.pop())
    recording.set_probe(probe, group_mode="by_shank")   # in place (SpikeInterface >= 0.105)
    return f"block0_{series.replace('/', '-')}", recording, None


def run() -> None:
    logging.basicConfig(level="INFO", stream=sys.stdout, format="%(message)s")
    logging.info(f"Converting {cli_args.id} ({cli_args.format}): {cli_args.input} [{cli_args.stream}]")
    logging.info(f"\tINTERVAL: {cli_args.start} - {cli_args.end} s")
    input_path = Path(cli_args.input)
    if cli_args.format == "spikeglx":
        name, recording, recording_lfp = read_spikeglx(input_path, cli_args.stream)
    elif cli_args.format == "openephys":
        name, recording, recording_lfp = read_openephys(input_path, cli_args.stream)
    else:
        name, recording, recording_lfp = read_nwb(input_path, cli_args.stream)

    if cli_args.start is not None or cli_args.end is not None:
        recording = slice_segments(recording, cli_args.start, cli_args.end)
        if recording_lfp is not None:
            recording_lfp = slice_segments(recording_lfp, cli_args.start, cli_args.end)

    job_kwargs = dict(n_jobs=cli_args.n_jobs, chunk_duration="1s", progress_bar=False)
    logging.info(f"\tWriting ap/{name}.zarr: {recording}")
    recording.save(format="zarr", folder=Path("ap") / f"{name}.zarr", **job_kwargs)
    if recording_lfp is not None:
        logging.info(f"\tWriting lfp/{name}.zarr: {recording_lfp}")
        recording_lfp.save(format="zarr", folder=Path("lfp") / f"{name}.zarr", **job_kwargs)


if __name__ == "__main__":
    # the failure becomes the exit code that tells Nextflow whether to retry (bin/exit_codes.py, conf/base.config)
    exit_codes.run(run)
