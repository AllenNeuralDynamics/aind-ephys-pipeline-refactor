// One sample sheet row: open its stream in place, slice the interval, split it per recording segment and shank, then
// phase shift, filtering, denoising and motion correction of each part (aind-ephys-preprocessing). Every output is
// per part (named after the recording); the workflow fans them out so the following steps run per shank in parallel.
process EPHYS_PREPROCESSING {
    tag "${meta.id}"
    label 'process_cpu'

    input:
    tuple val(meta), val(format), val(zarr), val(lfp), val(session_name), val(start), val(end)   // the row (zarr / lfp: read in place)
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)

    output:
    tuple val(meta), path('job_*.json', arity: '1..*'), emit: jobs
    tuple val(meta), path('preprocessed_*', arity: '1..*'), emit: preprocessed
    tuple val(meta), path('binary_*', arity: '0..*'), emit: binary
    tuple val(meta), path('motion_*', arity: '0..*'), emit: motion
    tuple val(meta), path('motioncorrected_*', arity: '0..*'), emit: motioncorrected
    tuple val(meta), path('preprocessedviz_*', arity: '1..*'), emit: viz
    tuple val(meta), path('data_process_preprocessing_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA
    tuple val(meta), path('preprocessing_*', arity: '0..*'), emit: metadata

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running preprocessing.py..."
    preprocessing.py \\
        --session ecephys_session \\
        --id '${meta.id}' \\
        --format '${format}' \\
        --zarr '${zarr}' \\
        --lfp '${lfp}' \\
        --session-name '${session_name}' \\
        --start '${start}' \\
        --end '${end}' \\
        --split_segments '${params.preprocessing_split_segments}' \\
        --split_groups '${params.preprocessing_split_groups}' \\
        --skip_timestamps_check '${params.preprocessing_skip_timestamps_check}' \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --filter_type '${params.preprocessing_filter_type}' \\
        --remove_out_channels '${params.preprocessing_remove_out_channels}' \\
        --remove_bad_channels '${params.preprocessing_remove_bad_channels}' \\
        --min_preprocessing_duration '${params.preprocessing_min_preprocessing_duration}' \\
        --max_bad_channel_fraction '${params.preprocessing_max_bad_channel_fraction}' \\
        --denoising_strategy '${params.preprocessing_denoising_strategy}' \\
        --default_preprocessing_pipeline.phase_shift.margin_ms '${params.preprocessing_phase_shift_margin_ms}' \\
        --default_preprocessing_pipeline.highpass_filter.freq_min '${params.preprocessing_highpass_filter_freq_min}' \\
        --default_preprocessing_pipeline.bandpass_filter.freq_min '${params.preprocessing_bandpass_filter_freq_min}' \\
        --default_preprocessing_pipeline.bandpass_filter.freq_max '${params.preprocessing_bandpass_filter_freq_max}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.method '${params.preprocessing_bad_channels_method}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.dead_channel_threshold '${params.preprocessing_bad_channels_dead_channel_threshold}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.noisy_channel_threshold '${params.preprocessing_bad_channels_noisy_channel_threshold}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.outside_channel_threshold '${params.preprocessing_bad_channels_outside_channel_threshold}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.outside_channels_location '${params.preprocessing_bad_channels_outside_channels_location}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.n_neighbors '${params.preprocessing_bad_channels_n_neighbors}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.channel_filters ${params.preprocessing_bad_channels_channel_filters?.join(' ') ?: 'null'} \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.seed '${params.preprocessing_bad_channels_seed}' \\
        --default_preprocessing_pipeline.common_reference.reference '${params.preprocessing_common_reference_reference}' \\
        --default_preprocessing_pipeline.common_reference.operator '${params.preprocessing_common_reference_operator}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.n_channel_pad '${params.preprocessing_highpass_spatial_filter_n_channel_pad}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.n_channel_taper '${params.preprocessing_highpass_spatial_filter_n_channel_taper}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.direction '${params.preprocessing_highpass_spatial_filter_direction}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.apply_agc '${params.preprocessing_highpass_spatial_filter_apply_agc}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.agc_window_length_s '${params.preprocessing_highpass_spatial_filter_agc_window_length_s}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.highpass_butter_order '${params.preprocessing_highpass_spatial_filter_highpass_butter_order}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.highpass_butter_wn '${params.preprocessing_highpass_spatial_filter_highpass_butter_wn}' \\
        --motion_correction.compute '${params.preprocessing_motion_compute}' \\
        --motion_correction.apply '${params.preprocessing_motion_apply}' \\
        --motion_correction.preset '${params.preprocessing_motion_preset}' \\
        --motion_correction.estimate_motion_kwargs.win_step_norm '${params.preprocessing_motion_win_step_norm}' \\
        --motion_correction.estimate_motion_kwargs.win_scale_norm '${params.preprocessing_motion_win_scale_norm}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    # two shanks per row, so the per-shank fan-out is exercised
    for rec in ${meta.id}_recording1_group0 ${meta.id}_recording1_group1; do
        mkdir preprocessed_\$rec
        touch job_\$rec.json preprocessed_\$rec.json binary_\$rec.json preprocessedviz_\$rec.json data_process_preprocessing_\$rec.json
    done
    """
}
