#!/usr/bin/env python
# spikesort_dartsort step of the AIND ephys pipeline
# MIT License, Copyright (c) 2026 Allen Institute for Neural Dynamics (see LICENSE at the repository root)
# Inputs are passed as arguments (staged by Nextflow in the task directory); outputs are written there.
import exit_codes
import argparse
import warnings

warnings.filterwarnings("ignore")
warnings.filterwarnings("ignore", category=DeprecationWarning)

# GENERAL IMPORTS
import sys
import numpy as np
from pathlib import Path
import shutil
import json
import time
from pprint import pprint
import logging
from datetime import datetime, timedelta

# SPIKEINTERFACE
import spikeinterface as si
import spikeinterface.preprocessing as spre
import spikeinterface.sorters as ss
import spikeinterface.curation as sc
from spikeinterface.sortingcomponents.motion import InterpolateMotionRecording

# AIND
from aind_data_schema.core.processing import DataProcess, ProcessStage
from aind_data_schema.components.identifiers import Code
from aind_data_schema_models.process_names import ProcessName


SORTER_NAME = "dartsort"

MOTION_CORRECTION_SUPPORTED = True  # set to True if the sorter supports motion correction
MOTION_CORRECTION_PARAM_NAME = "do_motion_estimation"  # set to the actual parameter name used by the sorter to enable/disable motion correction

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


def listval(values):
    """A list parameter; None when the list was given as null."""
    return None if values == [None] else values


cli = argparse.ArgumentParser(description="spikesort_dartsort step of the AIND ephys pipeline", allow_abbrev=False)
cli.add_argument("--preprocessed", dest="preprocessed", nargs="+", required=True)
cli.add_argument("--binary", dest="binary", nargs="*", default=[])
cli.add_argument("--motion", dest="motion", nargs="*", default=[])
# step parameters: one flag per value (defaults in nextflow.config)
cli.add_argument("--job_kwargs.chunk_duration", type=value, required=True)
cli.add_argument("--job_kwargs.progress_bar", type=value, required=True)
cli.add_argument("--sorter.do_motion_estimation", type=value, required=True)
cli.add_argument("--sorter.already_preprocessed", type=value, required=True)
cli.add_argument("--sorter.preprocessing", type=value, required=True)
cli.add_argument("--sorter.preprocessing_dtype", type=value, required=True)
cli.add_argument("--sorter.subsampling_spikes_per_channel", type=value, required=True)
cli.add_argument("--sorter.matching_iterations", type=value, required=True)
cli.add_argument("--sorter.dredge_only", type=value, required=True)
cli.add_argument("--sorter.n_jobs_cpu", type=value, required=True)
cli.add_argument("--sorter.n_jobs_gpu", type=value, required=True)
cli.add_argument("--sorter.motion_n_jobs_gpu", type=value, required=True)
cli.add_argument("--sorter.n_jobs_small_gpu", type=value, required=True)
cli.add_argument("--sorter.device", type=value, required=True)
cli.add_argument("--sorter.executor", type=value, required=True)
cli.add_argument("--sorter.chunk_length_samples", type=value, required=True)
cli.add_argument("--sorter.work_in_tmpdir", type=value, required=True)
cli.add_argument("--sorter.copy_recording_to_tmpdir", type=value, required=True)
cli.add_argument("--sorter.workdir_copier", type=value, required=True)
cli.add_argument("--sorter.workdir_follow_symlinks", type=value, required=True)
cli.add_argument("--sorter.tmpdir_parent", type=value, required=True)
cli.add_argument("--sorter.save_intermediates", type=value, required=True)
cli.add_argument("--sorter.save_final_features", type=value, required=True)
cli.add_argument("--sorter.ms_before", type=value, required=True)
cli.add_argument("--sorter.ms_after", type=value, required=True)
cli.add_argument("--sorter.alignment_ms", type=value, required=True)
cli.add_argument("--sorter.deduplication_ms", type=value, required=True)
cli.add_argument("--sorter.peak_sign", type=value, required=True)
cli.add_argument("--sorter.voltage_threshold", type=value, required=True)
cli.add_argument("--sorter.motion_voltage_threshold", type=value, required=True)
cli.add_argument("--sorter.temporal_pca_rank", type=value, required=True)
cli.add_argument("--sorter.feature_ms_before", type=value, required=True)
cli.add_argument("--sorter.feature_ms_after", type=value, required=True)
cli.add_argument("--sorter.subtraction_radius_um", type=value, required=True)
cli.add_argument("--sorter.deduplication_radius_um", type=value, required=True)
cli.add_argument("--sorter.featurization_radius_um", type=value, required=True)
cli.add_argument("--sorter.fit_radius_um", type=value, required=True)
cli.add_argument("--sorter.localization_radius_um", type=value, required=True)
cli.add_argument("--sorter.nn_denoiser_class_name", type=value, required=True)
cli.add_argument("--sorter.nn_denoiser_pretrained_path", type=value, required=True)
cli.add_argument("--sorter.amplitude_scaling_stddev", type=value, required=True)
cli.add_argument("--sorter.amplitude_scaling_boundary", type=value, required=True)
cli.add_argument("--sorter.temporal_upsamples", type=value, required=True)
cli.add_argument("--sorter.rigid", type=value, required=True)
cli.add_argument("--sorter.probe_boundary_padding_um", type=value, required=True)
cli.add_argument("--sorter.spatial_bin_length_um", type=value, required=True)
cli.add_argument("--sorter.temporal_bin_length_s", type=value, required=True)
cli.add_argument("--sorter.smoothing_um", type=value, required=True)
cli.add_argument("--sorter.smoothing_s", type=value, required=True)
cli.add_argument("--sorter.window_step_um", type=value, required=True)
cli.add_argument("--sorter.window_scale_um", type=value, required=True)
cli.add_argument("--sorter.window_margin_um", type=value, required=True)
cli.add_argument("--sorter.max_dt_s", type=value, required=True)
cli.add_argument("--sorter.max_disp_um", type=value, required=True)
cli.add_argument("--sorter.correlation_threshold", type=value, required=True)
cli.add_argument("--sorter.min_amplitude", type=value, required=True)
cli.add_argument("--sorter.speed_limit_um_per_s", type=value, required=True)
cli.add_argument("--sorter.max_dist_from_median_um", type=value, required=True)
cli.add_argument("--sorter.median_neighborhood_bins", type=value, required=True)
cli.add_argument("--sorter.motion_batching_mode", type=value, required=True)
cli.add_argument("--sorter.motion_chunk_len_s", type=value, required=True)
cli.add_argument("--sorter.fit_matching_models_only", type=value, required=True)
cli.add_argument("--sorter.save_full_final_residual", type=value, required=True)
cli.add_argument("--n-jobs", dest="n_jobs", type=int, required=True)   # the task's CPUs (Nextflow task.cpus)
cli.add_argument("--pipeline-url", dest="pipeline_url", required=True)   # recorded as the code URL in the processing metadata
cli_args = cli.parse_args()

# Nextflow stages every input into the task directory; outputs are written there too
data_folder = Path(".")
results_folder = Path(".")
scratch_folder = Path("scratch")
scratch_folder.mkdir(exist_ok=True)


def run() -> None:
    """Entrypoint for the spike sorting step."""
    args = vars(cli_args)
    spikesorting_params = {
        "job_kwargs": {
            "chunk_duration": args["job_kwargs.chunk_duration"],
            "progress_bar": args["job_kwargs.progress_bar"],
        },
        "sorter": {
            "do_motion_estimation": args["sorter.do_motion_estimation"],
            "already_preprocessed": args["sorter.already_preprocessed"],
            "preprocessing": args["sorter.preprocessing"],
            "preprocessing_dtype": args["sorter.preprocessing_dtype"],
            "subsampling_spikes_per_channel": args["sorter.subsampling_spikes_per_channel"],
            "matching_iterations": args["sorter.matching_iterations"],
            "dredge_only": args["sorter.dredge_only"],
            "n_jobs_cpu": args["sorter.n_jobs_cpu"],
            "n_jobs_gpu": args["sorter.n_jobs_gpu"],
            "motion_n_jobs_gpu": args["sorter.motion_n_jobs_gpu"],
            "n_jobs_small_gpu": args["sorter.n_jobs_small_gpu"],
            "device": args["sorter.device"],
            "executor": args["sorter.executor"],
            "chunk_length_samples": args["sorter.chunk_length_samples"],
            "work_in_tmpdir": args["sorter.work_in_tmpdir"],
            "copy_recording_to_tmpdir": args["sorter.copy_recording_to_tmpdir"],
            "workdir_copier": args["sorter.workdir_copier"],
            "workdir_follow_symlinks": args["sorter.workdir_follow_symlinks"],
            "tmpdir_parent": args["sorter.tmpdir_parent"],
            "save_intermediates": args["sorter.save_intermediates"],
            "save_final_features": args["sorter.save_final_features"],
            "ms_before": args["sorter.ms_before"],
            "ms_after": args["sorter.ms_after"],
            "alignment_ms": args["sorter.alignment_ms"],
            "deduplication_ms": args["sorter.deduplication_ms"],
            "peak_sign": args["sorter.peak_sign"],
            "voltage_threshold": args["sorter.voltage_threshold"],
            "motion_voltage_threshold": args["sorter.motion_voltage_threshold"],
            "temporal_pca_rank": args["sorter.temporal_pca_rank"],
            "feature_ms_before": args["sorter.feature_ms_before"],
            "feature_ms_after": args["sorter.feature_ms_after"],
            "subtraction_radius_um": args["sorter.subtraction_radius_um"],
            "deduplication_radius_um": args["sorter.deduplication_radius_um"],
            "featurization_radius_um": args["sorter.featurization_radius_um"],
            "fit_radius_um": args["sorter.fit_radius_um"],
            "localization_radius_um": args["sorter.localization_radius_um"],
            "nn_denoiser_class_name": args["sorter.nn_denoiser_class_name"],
            "nn_denoiser_pretrained_path": args["sorter.nn_denoiser_pretrained_path"],
            "amplitude_scaling_stddev": args["sorter.amplitude_scaling_stddev"],
            "amplitude_scaling_boundary": args["sorter.amplitude_scaling_boundary"],
            "temporal_upsamples": args["sorter.temporal_upsamples"],
            "rigid": args["sorter.rigid"],
            "probe_boundary_padding_um": args["sorter.probe_boundary_padding_um"],
            "spatial_bin_length_um": args["sorter.spatial_bin_length_um"],
            "temporal_bin_length_s": args["sorter.temporal_bin_length_s"],
            "smoothing_um": args["sorter.smoothing_um"],
            "smoothing_s": args["sorter.smoothing_s"],
            "window_step_um": args["sorter.window_step_um"],
            "window_scale_um": args["sorter.window_scale_um"],
            "window_margin_um": args["sorter.window_margin_um"],
            "max_dt_s": args["sorter.max_dt_s"],
            "max_disp_um": args["sorter.max_disp_um"],
            "correlation_threshold": args["sorter.correlation_threshold"],
            "min_amplitude": args["sorter.min_amplitude"],
            "speed_limit_um_per_s": args["sorter.speed_limit_um_per_s"],
            "max_dist_from_median_um": args["sorter.max_dist_from_median_um"],
            "median_neighborhood_bins": args["sorter.median_neighborhood_bins"],
            "motion_batching_mode": args["sorter.motion_batching_mode"],
            "motion_chunk_len_s": args["sorter.motion_chunk_len_s"],
            "fit_matching_models_only": args["sorter.fit_matching_models_only"],
            "save_full_final_residual": args["sorter.save_full_final_residual"],
        },
    }
    
    SKIP_MOTION_CORRECTION = spikesorting_params.pop("skip_motion_correction", False)
    MIN_DRIFT_CHANNELS = int(spikesorting_params.pop("min_drift_channels", 64))
    RAISE_IF_FAILS = spikesorting_params.pop("raise_if_fails", True)
    USE_PREPROCESSING_MOTION = spikesorting_params.pop("use_preprocessing_motion", True)
    MATCHING_THRESHOLD = float(spikesorting_params.pop("matching_threshold", 8.))
    INITIAL_THRESHOLD = float(spikesorting_params.pop("initial_threshold", 9.))
    SUBSAMPLING_PRESENCE = float(spikesorting_params.pop("subsampling_presence", 0.1))
    POSTPROCESSING = spikesorting_params.pop("postprocessing", "agglomerate_and_clean")

    # parallel jobs: the task's CPUs
    N_JOBS = cli_args.n_jobs

    # setup logging before any other logging call
    logging.basicConfig(level="INFO", stream=sys.stdout, format="%(message)s")
    
    logging.info("Begin processing...", extra={"event_type": "stage_start"})

    data_process_prefix = "data_process_spikesorting"

    job_kwargs = spikesorting_params.pop("job_kwargs")
    job_kwargs["n_jobs"] = N_JOBS
    si.set_global_job_kwargs(**job_kwargs)

    sorter_params = spikesorting_params["sorter"]

    ####### SPIKESORTING ########
    logging.info(f"\n\nSPIKE SORTING WITH {SORTER_NAME.upper()}\n")

    logging.info(f"\tRAISE_IF_FAILS: {RAISE_IF_FAILS}")
    logging.info(f"\tSKIP_MOTION_CORRECTION: {SKIP_MOTION_CORRECTION}")
    logging.info(f"\tMIN_DRIFT_CHANNELS: {MIN_DRIFT_CHANNELS}")
    logging.info(f"\tUSE_PREPROCESSING_MOTION: {USE_PREPROCESSING_MOTION}")
    logging.info(f"\tMATCHING_THRESHOLD: {MATCHING_THRESHOLD}")
    logging.info(f"\tINITIAL_THRESHOLD: {INITIAL_THRESHOLD}")
    logging.info(f"\tSUBSAMPLING_PRESENCE: {SUBSAMPLING_PRESENCE}")
    logging.info(f"\tPOSTPROCESSING: {POSTPROCESSING}")
    logging.info(f"\tN_JOBS: {N_JOBS}")

    assert 0 < SUBSAMPLING_PRESENCE < 1, f"Subsampling presence must be between 0 and 1 (excluded): {SUBSAMPLING_PRESENCE} is invalid"

    sorting_params = None

    si.set_global_job_kwargs(**job_kwargs)
    t_sorting_start_all = time.perf_counter()

    preprocessed_folder = data_folder

    spikesorted_raw_output_folder = (scratch_folder / "spikesorted_raw").resolve()

    preprocessed_folders = [p for p in map(Path, cli_args.preprocessed) if p.is_dir() and "preprocessed_" in p.name]
    for recording_folder in preprocessed_folders:
        datetime_start_sorting = datetime.now()
        t_sorting_start = time.perf_counter()
        spikesorting_notes = ""

        recording_name = ("_").join(recording_folder.name.split("_")[1:])
        binary_json_file = preprocessed_folder / f"binary_{recording_name}.json"
        binary_pickle_file = preprocessed_folder / f"binary_{recording_name}.pkl"
        sorting_output_folder = results_folder / f"spikesorted_{recording_name}"
        sorting_output_process_json = results_folder / f"{data_process_prefix}_{recording_name}.json"

        logging.info(f"Sorting recording: {recording_name}")
        try:
            if binary_json_file.is_file():
                logging.info(f"Loading recording from binary JSON")
                recording = exit_codes.retry_transient(si.load, binary_json_file, base_folder=preprocessed_folder)
            elif binary_pickle_file.is_file():
                logging.info(f"Loading recording from binary PKL")
                recording = exit_codes.retry_transient(si.load, binary_pickle_file, base_folder=preprocessed_folder)
            else:
                recording = exit_codes.retry_transient(si.load, recording_folder)
            logging.info(recording)
        except Exception as e:
            exit_codes.raise_if_retryable(e)   # out of memory / S3 errors: fail the task so Nextflow retries it
            logging.info(f"Skipping spike sorting for {recording_name}.")
            # create an empty result file (needed for pipeline)
            sorting_output_folder.mkdir(parents=True, exist_ok=True)
            error_file = sorting_output_folder / "error.txt"
            error_file.write_text("Spike sorting error")
            continue

        # concatenate segments if needed (required by some sorters)
        split_segments = False
        if recording.get_num_segments() > 1:
            logging.info("Concatenating multi-segment recording")
            recording = si.concatenate_recordings([recording])
            split_segments = True

        si_motion = None
        if MOTION_CORRECTION_SUPPORTED:
            if recording.get_num_channels() < MIN_DRIFT_CHANNELS:
                logging.info("Drift correction not enabled due to low number of channels")
                sorter_params[MOTION_CORRECTION_PARAM_NAME] = False

            if SKIP_MOTION_CORRECTION:
                logging.info("Drift correction disabled")
                sorter_params[MOTION_CORRECTION_PARAM_NAME] = False

            if not SKIP_MOTION_CORRECTION and USE_PREPROCESSING_MOTION:
                motion_folder = preprocessed_folder / f"motion_{recording_name}"
                if motion_folder.is_dir():
                    motion_info = spre.load_motion_info(motion_folder)
                    si_motion = motion_info["motion"]
                    logging.info(f"Using SI motion: {si_motion}")

                    # If motion correction was applied, retrieve pre-interpolation recording.
                    # This is done since DartSort makes use of motion without interpolating the traces
                    if isinstance(recording, InterpolateMotionRecording):
                        logging.info("Undoing motion interpolation!")
                        recording = recording.get_parent()

        sorter_params["n_jobs_small"] = N_JOBS - 2
        sorter_params["matching_threshold"] = MATCHING_THRESHOLD
        sorter_params["initial_threshold"] = INITIAL_THRESHOLD
        sorter_params["subsampling_presence"] = SUBSAMPLING_PRESENCE
        sorter_params["postprocessing"] = POSTPROCESSING

        # run sorter
        try:
            sorting = ss.run_sorter(
                SORTER_NAME,
                recording,
                folder=spikesorted_raw_output_folder / recording_name,
                verbose=False,
                delete_output_folder=False,
                remove_existing_folder=True,
                **sorter_params,
            )
            logging.info(f"\tRaw sorting output: {sorting}")
            n_original_units = int(len(sorting.unit_ids))
            spikesorting_notes += f"\n- {SORTER_NAME} found {n_original_units} units, "
            if sorting_params is None:
                sorting_params = sorting.sorting_info["params"]

            # safe delete the output folder
            try:
                shutil.rmtree(spikesorted_raw_output_folder / recording_name / "sorter_output")
            except Exception as e:
                logging.info(f"\tError deleting sorter output folder: {e}")

            # remove empty units
            sorting = sorting.remove_empty_units()
            # remove spikes beyond num_samples (if any)
            sorting = sc.remove_excess_spikes(sorting=sorting, recording=recording)
            n_non_empty_units = int(len(sorting.unit_ids))
            n_empty_units = n_original_units - n_non_empty_units
            # save params in output
            sorting_outputs = dict(empty_units=n_empty_units)
            logging.info(f"\tSorting output without empty units: {sorting}")
            spikesorting_notes += f"{len(sorting.unit_ids)} after removing empty templates.\n"

            # split back to get original segments
            if split_segments:
                logging.info("Splitting sorting into multiple segments")
                sorting = si.split_sorting(sorting, recording)

            # save results
            logging.info(f"\tSaving results to {sorting_output_folder}")
            sorting = sorting.save(folder=sorting_output_folder)
            shutil.copy(
                spikesorted_raw_output_folder / recording_name / "spikeinterface_log.json", sorting_output_folder
            )
        except Exception as e:
            exit_codes.raise_if_retryable(e)   # out of memory / S3 errors: fail the task so Nextflow retries it
            log_file = spikesorted_raw_output_folder / recording_name / "spikeinterface_log.json"
            with open(log_file, "r") as f:
                spike_sorter_log = json.load(f)
            logging.info("\n\tSPIKE SORTING FAILED!\nError log:\n")
            pprint(spike_sorter_log)
            if RAISE_IF_FAILS:
                raise Exception(e)
            else:
                # save log to results
                (sorting_output_folder).mkdir(parents=True, exist_ok=True)
                shutil.copy(log_file, sorting_output_folder)
                sorting_outputs = dict()
                sorting_params = dict()

        t_sorting_end = time.perf_counter()
        elapsed_time_sorting = np.round(t_sorting_end - t_sorting_start, 2)

        spikesorting_process = DataProcess(
            process_type=ProcessName.SPIKE_SORTING,
            stage=ProcessStage.PROCESSING,
            name="Spike sorting",
            experimenters=["AIND Pipeline"],
            code=Code(
                url=cli_args.pipeline_url,
                parameters=sorting_params
            ),
            start_date_time=datetime_start_sorting,
            end_date_time=datetime_start_sorting + timedelta(seconds=np.floor(elapsed_time_sorting)),
            output_path=str(results_folder),
            output_parameters=sorting_outputs,
            notes=spikesorting_notes,
        )
        with open(sorting_output_process_json, "w") as f:
            f.write(spikesorting_process.model_dump_json(indent=3))

    t_sorting_end_all = time.perf_counter()
    elapsed_time_sorting_all = np.round(t_sorting_end_all - t_sorting_start_all, 2)
    logging.info(f"SPIKE SORTING time: {elapsed_time_sorting_all}s")
    logging.info("Pipeline stage completed", extra={"event_type": "stage_complete"})


if __name__ == "__main__":
    # the failure becomes the exit code that tells Nextflow whether to retry (bin/exit_codes.py, conf/base.config)
    exit_codes.run(run)
